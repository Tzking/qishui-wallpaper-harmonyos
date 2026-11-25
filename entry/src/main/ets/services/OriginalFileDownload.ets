import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { url } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DownloadStore } from './DownloadStore';

// Saves the exact original image URL observed in the official visible detail.
// Never derives a CDN original from a thumbnail or borrows browser credentials.
export class OriginalFileDownload {
  private static readonly MAX_BYTES: number = 64 * 1024 * 1024;
  private static readonly USER_AGENT: string = 'QishuiWallpaper/2.2.2 (HarmonyOS; original-download)';
  private static busy: boolean = false;

  private static validateUrl(value: string): string {
    if (!value || value.length > 8192 || /[\u0000-\u0020\\]/.test(value)) { throw new Error('原图地址无效'); }
    let parsed: url.URL;
    try { parsed = new url.URL(value); } catch (_) { throw new Error('原图地址无效'); }
    const host = parsed.hostname.toLowerCase();
    if (parsed.protocol !== 'https:' || parsed.username || parsed.password ||
      (parsed.port !== '' && parsed.port !== '443') || !/^[a-z0-9.-]+$/.test(host) ||
      !host.includes('.') || /^[\d.]+$/.test(host) ||
      /(?:^|\.)(?:localhost|local|internal|test|invalid)$/.test(host)) {
      throw new Error('仅支持公开 HTTPS 原图');
    }
    // Preserve the site's URL including query verbatim; do not infer credentials.
    return value;
  }

  private static brand(prefix: Uint8Array, offset: number): string {
    return String.fromCharCode(prefix[offset], prefix[offset + 1], prefix[offset + 2], prefix[offset + 3]);
  }

  private static extension(prefix: Uint8Array, fileSize: number): string {
    if (prefix.length < 12) { return ''; }
    if (prefix[0] === 255 && prefix[1] === 216 && prefix[2] === 255) { return 'jpg'; }
    if (prefix[0] === 137 && prefix[1] === 80 && prefix[2] === 78 && prefix[3] === 71 &&
      prefix[4] === 13 && prefix[5] === 10 && prefix[6] === 26 && prefix[7] === 10) { return 'png'; }
    if (prefix[0] === 82 && prefix[1] === 73 && prefix[2] === 70 && prefix[3] === 70 &&
      prefix[8] === 87 && prefix[9] === 69 && prefix[10] === 66 && prefix[11] === 80) { return 'webp'; }
    if (prefix[0] === 71 && prefix[1] === 73 && prefix[2] === 70 && prefix[3] === 56 &&
      (prefix[4] === 55 || prefix[4] === 57) && prefix[5] === 97) { return 'gif'; }
    // ISO-BMFF still images: require a valid leading ftyp box and a known
    // image brand. Generic mp4/isom brands and sequence brands are not accepted.
    if (prefix.length >= 20 && OriginalFileDownload.brand(prefix, 4) === 'ftyp') {
      const boxSize = prefix[0] * 16777216 + prefix[1] * 65536 + prefix[2] * 256 + prefix[3];
      if (boxSize < 20 || boxSize > fileSize || boxSize % 4 !== 0) { return ''; }
      const major = OriginalFileDownload.brand(prefix, 8);
      if (major === 'avif') { return 'avif'; }
      if (major === 'heic' || major === 'heix') { return 'heic'; }
      if (major === 'mif1') {
        for (let offset = 16; offset + 4 <= Math.min(boxSize, prefix.length); offset += 4) {
          const compatible = OriginalFileDownload.brand(prefix, offset);
          if (compatible === 'avif') { return 'avif'; }
          if (compatible === 'heic' || compatible === 'heix') { return 'heif'; }
        }
      }
    }
    return '';
  }

  private static mimeMatches(mime: string, extension: string): boolean {
    // The official CDN sometimes labels a PNG body as image/jpeg. For these
    // four raster formats require a supported raster MIME and supported magic,
    // then retain original bytes and name by magic. Containers remain strict.
    const rasterMime = mime === 'image/jpeg' || mime === 'image/jpg' || mime === 'image/png' ||
      mime === 'image/webp' || mime === 'image/gif';
    const rasterMagic = extension === 'jpg' || extension === 'png' || extension === 'webp' || extension === 'gif';
    return (rasterMime && rasterMagic) || (extension === 'avif' && mime === 'image/avif') ||
      (extension === 'heic' && (mime === 'image/heic' || mime === 'image/heif')) ||
      (extension === 'heif' && (mime === 'image/heif' || mime === 'image/heic'));
  }

  static async save(context: common.UIAbilityContext, sourceUrl: string, title: string): Promise<string> {
    const address = OriginalFileDownload.validateUrl(sourceUrl);
    if (OriginalFileDownload.busy) { throw new Error('原图正在下载，请稍候'); }
    OriginalFileDownload.busy = true;
    let partial: string = '';
    let file: fs.File | undefined = undefined;
    let client: http.HttpRequest | undefined = undefined;
    let timer: number = -1;
    try {
      const basePath = DownloadStore.createPath(context, `${title || '汽水壁纸'}_原图`);
      partial = `${basePath}.part`;
      file = fs.openSync(partial, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
      const openedFile = file;
      const request = http.createHttp();
      client = request;
      let received: number = 0;
      let declaredSize: number = -1;
      let mime: string = '';
      const prefix = new Uint8Array(64);
      let prefixSize: number = 0;
      let completed: boolean = false;
      let ended: boolean = false;
      let responseCode: number = -1;
      await new Promise<void>((resolve, reject) => {
        const fail = (error: Error): void => {
          if (completed) { return; }
          completed = true;
          reject(error);
          try { request.destroy(); } catch (_) {}
        };
        const finish = (): void => {
          if (completed || !ended || responseCode < 0) { return; }
          if (responseCode !== 200) { fail(new Error(`原图下载失败（HTTP ${responseCode}）`)); return; }
          if (received === 0 || (declaredSize >= 0 && declaredSize !== received)) {
            fail(new Error('原图响应为空或下载不完整')); return;
          }
          const extension = OriginalFileDownload.extension(prefix.subarray(0, prefixSize), received);
          if (!extension || !OriginalFileDownload.mimeMatches(mime, extension)) {
            fail(new Error('服务器未返回支持的原图文件')); return;
          }
          completed = true;
          resolve();
        };
        request.on('headersReceive', (headers: Object) => {
          if (completed) { return; }
          // Each redirect may emit new headers; only the last response is validated.
          mime = '';
          declaredSize = -1;
          const fields = headers as Record<string, string>;
          Object.keys(fields).forEach((name: string) => {
            const value = fields[name];
            if (typeof value !== 'string') { return; }
            if (name.toLowerCase() === 'content-type') { mime = value.split(';')[0].trim().toLowerCase(); }
            if (name.toLowerCase() === 'content-length' && /^\d+$/.test(value.trim())) {
              declaredSize = Number(value);
            }
          });
          if (declaredSize > OriginalFileDownload.MAX_BYTES) { fail(new Error('原图超过 64MB 限制')); }
        });
        request.on('dataReceive', (chunk: ArrayBuffer) => {
          if (completed) { return; }
          try {
            if (chunk.byteLength > OriginalFileDownload.MAX_BYTES - received) { throw new Error('原图超过 64MB 限制'); }
            const bytes = new Uint8Array(chunk);
            const take = Math.min(prefix.length - prefixSize, bytes.length);
            prefix.set(bytes.subarray(0, take), prefixSize);
            prefixSize += take;
            let offset: number = 0;
            while (offset < chunk.byteLength) {
              const written = fs.writeSync(openedFile.fd, chunk.slice(offset));
              if (written <= 0 || written > chunk.byteLength - offset) { throw new Error('原图文件写入失败'); }
              offset += written;
            }
            received += chunk.byteLength;
          } catch (error) { fail(error as Error); }
        });
        request.on('dataEnd', () => { ended = true; finish(); });
        timer = setTimeout(() => { fail(new Error('原图下载超时，请重试')); }, 90000);
        request.requestInStream(address, {
          method: http.RequestMethod.GET,
          header: { 'Accept': 'image/jpeg,image/png,image/webp,image/gif,image/avif,image/heic,image/heif', 'User-Agent': OriginalFileDownload.USER_AGENT },
          usingCache: false,
          connectTimeout: 10000,
          readTimeout: 20000
        }).then((code: number) => {
          responseCode = code;
          if (code !== 200) { fail(new Error(`原图下载失败（HTTP ${code}）`)); return; }
          finish();
        }).catch((error: Error) => { fail(error); });
      });
      clearTimeout(timer);
      timer = -1;
      fs.closeSync(openedFile);
      file = undefined;
      const extension = OriginalFileDownload.extension(prefix.subarray(0, prefixSize), received);
      const destination = `${basePath}.${extension}`;
      fs.renameSync(partial, destination);
      partial = '';
      return destination;
    } finally {
      if (timer !== -1) { clearTimeout(timer); }
      if (client) { try { client.destroy(); } catch (_) {} }
      if (file) { try { fs.closeSync(file); } catch (_) {} }
      if (partial) { try { if (fs.accessSync(partial)) { fs.unlinkSync(partial); } } catch (_) {} }
      OriginalFileDownload.busy = false;
    }
  }
}
