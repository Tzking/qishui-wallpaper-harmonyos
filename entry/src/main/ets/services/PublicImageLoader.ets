import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';
import { url } from '@kit.ArkTS';

// One ticket per consumer. Cancelling also aborts its active network request.
export class PublicImageTicket {
  cancelled: boolean = false;
  client: http.HttpRequest | undefined = undefined;
  onCancel: (() => void) | undefined = undefined;

  cancel(): void {
    this.cancelled = true;
    if (this.onCancel) { this.onCancel(); this.onCancel = undefined; }
    if (this.client) {
      this.client.destroy();
      this.client = undefined;
    }
  }

  check(): void {
    if (this.cancelled) { throw new Error('图片加载已取消'); }
  }
}

class ImageJob {
  start: () => void = () => {};
}

// Only compressed public image bytes are cached; PixelMaps belong to the caller.
export class PublicImageLoader {
  // Identify the native app explicitly. Some public image CDNs reject NetworkKit's
  // libcurl-agent/1.0 default with HTTP 567 despite serving the same image anonymously.
  private static readonly USER_AGENT: string = 'QishuiWallpaper/2.3.0 (HarmonyOS; public-thumbnail)';
  private static readonly MAX_BYTES: number = 5 * 1024 * 1024;
  private static readonly CACHE_BYTES: number = 8 * 1024 * 1024;
  private static cache: Map<string, ArrayBuffer> = new Map<string, ArrayBuffer>();
  private static cacheBytes: number = 0;
  private static active: number = 0;
  private static queue: ImageJob[] = [];

  static normalize(value: string): string {
    if (value.length === 0 || value.length > 4096 || /[\u0000-\u0020\\]/.test(value)) {
      throw new Error('图片地址无效');
    }
    let parsed: url.URL;
    try { parsed = new url.URL(value); } catch (_) { throw new Error('图片地址无效'); }
    const host = parsed.hostname.toLowerCase();
    if (parsed.protocol !== 'https:' || parsed.username || parsed.password ||
      (parsed.port !== '' && parsed.port !== '443') || !/^[a-z0-9.-]+$/.test(host) ||
      !host.includes('.') || /(?:^|\.)(?:localhost|local|internal|test|invalid)$/.test(host) ||
      /^[\d.]+$/.test(host) || /(?:^|\.)(?:127|10|192\.168|169\.254)\./.test(host) ||
      /(?:download|ticket|token|signature|credential|authorization|password|secret|x-amz-|x-oss-)/i.test(parsed.pathname + parsed.search)) {
      throw new Error('仅支持公开 HTTPS 缩略图');
    }
    parsed.hash = '';
    return parsed.toString();
  }

  private static schedule<T>(ticket: PublicImageTicket, work: () => Promise<T>): Promise<T> {
    ticket.check();
    if (PublicImageLoader.queue.length >= 24) { return Promise.reject(new Error('图片任务较多，点按重试')); }
    return new Promise<T>((resolve, reject) => {
      const job = new ImageJob();
      ticket.onCancel = () => {
        const index = PublicImageLoader.queue.indexOf(job);
        if (index >= 0) { PublicImageLoader.queue.splice(index, 1); reject(new Error('图片加载已取消')); }
      };
      job.start = () => {
        ticket.onCancel = undefined;
        if (ticket.cancelled) { reject(new Error('图片加载已取消')); return; }
        PublicImageLoader.active++;
        work().then(resolve).catch(reject).finally(() => {
          PublicImageLoader.active--;
          PublicImageLoader.pump();
        });
      };
      PublicImageLoader.queue.push(job);
      PublicImageLoader.pump();
    });
  }

  private static pump(): void {
    while (PublicImageLoader.active < 3 && PublicImageLoader.queue.length > 0) {
      const job = PublicImageLoader.queue.shift();
      if (job) { job.start(); }
    }
  }

  private static remember(key: string, bytes: ArrayBuffer): void {
    const previous = PublicImageLoader.cache.get(key);
    if (previous) { PublicImageLoader.cacheBytes -= previous.byteLength; PublicImageLoader.cache.delete(key); }
    PublicImageLoader.cache.set(key, bytes);
    PublicImageLoader.cacheBytes += bytes.byteLength;
    while (PublicImageLoader.cacheBytes > PublicImageLoader.CACHE_BYTES || PublicImageLoader.cache.size > 48) {
      const oldest: string = PublicImageLoader.cache.keys().next().value as string;
      const removed = PublicImageLoader.cache.get(oldest);
      if (removed) { PublicImageLoader.cacheBytes -= removed.byteLength; }
      PublicImageLoader.cache.delete(oldest);
    }
  }

  private static supported(bytes: ArrayBuffer): boolean {
    const b = new Uint8Array(bytes);
    // JPEG, PNG, WebP and GIF only. Reject HTML/JSON even if a server returns 200.
    return b.length >= 12 && ((b[0] === 255 && b[1] === 216 && b[2] === 255) ||
      (b[0] === 137 && b[1] === 80 && b[2] === 78 && b[3] === 71 && b[4] === 13 && b[5] === 10 && b[6] === 26 && b[7] === 10) ||
      (b[0] === 82 && b[1] === 73 && b[2] === 70 && b[3] === 70 && b[8] === 87 && b[9] === 69 && b[10] === 66 && b[11] === 80) ||
      (b[0] === 71 && b[1] === 73 && b[2] === 70 && b[3] === 56 && (b[4] === 55 || b[4] === 57) && b[5] === 97));
  }

  private static async fetchBytes(key: string, ticket: PublicImageTicket): Promise<ArrayBuffer> {
    ticket.check();
    const hit = PublicImageLoader.cache.get(key);
    if (hit) {
      PublicImageLoader.cache.delete(key);
      PublicImageLoader.cache.set(key, hit);
      return hit;
    }
    const client = http.createHttp();
    ticket.client = client;
    try {
      // Deliberately no Referer, cookies, authorization or site-session integration.
      // Public dtstatic JPEGs return 200 anonymously but 403 with the site's Referer.
      const response = await client.request(key, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        header: { 'Accept': 'image/jpeg,image/png,image/webp,image/gif', 'User-Agent': PublicImageLoader.USER_AGENT },
        usingCache: false,
        maxLimit: PublicImageLoader.MAX_BYTES,
        connectTimeout: 10000,
        readTimeout: 20000
      });
      ticket.check();
      if (response.responseCode !== 200) { throw new Error(`图片请求失败（HTTP ${response.responseCode}）`); }
      if (!(response.result instanceof ArrayBuffer) || response.result.byteLength === 0 ||
        response.result.byteLength > PublicImageLoader.MAX_BYTES) { throw new Error('图片响应为空或超过 5MB'); }
      if (!PublicImageLoader.supported(response.result)) { throw new Error('图片格式暂不支持'); }
      PublicImageLoader.remember(key, response.result);
      return response.result;
    } finally {
      if (ticket.client === client) { ticket.client = undefined; client.destroy(); }
    }
  }

  static bytes(value: string, ticket: PublicImageTicket = new PublicImageTicket()): Promise<ArrayBuffer> {
    const key = PublicImageLoader.normalize(value);
    return PublicImageLoader.schedule<ArrayBuffer>(ticket, () => PublicImageLoader.fetchBytes(key, ticket));
  }

  // Default consumer keeps the original 1024x1024 cap. The immersive detail passes
  // `highResolution` so only that one screen decodes a larger, still bounded budget.
  static readonly DETAIL_MAX_DIMENSION: number = 2048;
  static readonly DETAIL_MAX_PIXELS: number = 4000000;

  static decodeTarget(value: number, highResolution: boolean): number {
    const cap = highResolution ? PublicImageLoader.DETAIL_MAX_DIMENSION : 1024;
    return Number.isFinite(value) ? Math.max(1, Math.min(cap, value)) : 640;
  }

  static decodePixelBudget(highResolution: boolean): number {
    return highResolution ? PublicImageLoader.DETAIL_MAX_PIXELS : 1024 * 1024;
  }

  // Scales a source inside `targetW x targetH` (never upscaling) and further
  // shrinks the result so total RGBA pixels stay within `budget`.
  static planDecode(sourceWidth: number, sourceHeight: number, targetW: number, targetH: number,
    budget: number): number {
    if (sourceWidth <= 0 || sourceHeight <= 0) { return 0; }
    const fit = Math.min(1, targetW / sourceWidth, targetH / sourceHeight);
    if (!(fit > 0) || budget <= 0) { return 0; }
    const pixels = sourceWidth * fit * (sourceHeight * fit);
    if (pixels <= budget) { return fit; }
    return fit * Math.sqrt(budget / pixels);
  }

  // Preserves aspect ratio. Default cap is 1024x1024 RGBA pixels per live consumer;
  // `highResolution` raises it to a bounded detail budget.
  static load(value: string, width: number, height: number,
    ticket: PublicImageTicket = new PublicImageTicket(), highResolution: boolean = false): Promise<image.PixelMap> {
    const key = PublicImageLoader.normalize(value);
    return PublicImageLoader.schedule<image.PixelMap>(ticket, async () => {
      const bytes = await PublicImageLoader.fetchBytes(key, ticket);
      ticket.check();
      const source = image.createImageSource(bytes);
      try {
        const info = await source.getImageInfo();
        const w = info.size.width;
        const h = info.size.height;
        if (w <= 0 || h <= 0 || w > 20000 || h > 20000 || w * h > 50000000) {
          throw new Error('图片尺寸过大');
        }
        const targetW = PublicImageLoader.decodeTarget(width, highResolution);
        const targetH = Number.isFinite(height) ? Math.max(1, Math.min(PublicImageLoader.decodeTarget(height, highResolution), 4096)) : 960;
        const scale = PublicImageLoader.planDecode(w, h, targetW, targetH, PublicImageLoader.decodePixelBudget(highResolution));
        const pixels = await source.createPixelMap({ desiredSize: {
          width: Math.max(1, Math.round(w * scale)), height: Math.max(1, Math.round(h * scale))
        }, desiredPixelFormat: image.PixelMapFormat.RGBA_8888 });
        if (ticket.cancelled) { await pixels.release(); ticket.check(); }
        return pixels;
      } finally {
        await source.release();
      }
    });
  }

  static forget(value: string): void {
    const key = PublicImageLoader.normalize(value);
    const bytes = PublicImageLoader.cache.get(key);
    if (bytes) { PublicImageLoader.cacheBytes -= bytes.byteLength; PublicImageLoader.cache.delete(key); }
  }
}
