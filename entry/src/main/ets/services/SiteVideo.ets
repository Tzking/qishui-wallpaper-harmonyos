import { OriginalBridge } from './OriginalSource';
import { SiteCatalog } from './SiteCatalog';

export class SiteVideoSource {
  matched: boolean = false;
  url: string = '';
}

// Public playback and the website's normal download are deliberately separate.
export class SiteVideo {
  private generation: number = 0;

  cancel(): void { this.generation++; }

  static isPublicSource(source: string): boolean {
    // Only CDN hosts observed in the rendered official video viewer.
    if (!/^https:\/\/(?:a-ho-img|c-ssl)\.dtstatic\.com\/uploads\/[A-Za-z0-9_./-]+\.mp4(?:\?[^#\s]*)?$/.test(source)) { return false; }
    const query = source.indexOf('?') >= 0 ? source.substring(source.indexOf('?') + 1) : '';
    return !/(?:^|&)(?:[^=&]*%[^=&]*|token|ticket|signature|credential|authorization|auth|key|policy|expires|x-amz-[^=]*|x-oss-[^=]*)=/i.test(query);
  }

  static isCategorySource(pageUrl: string): boolean {
    if (!/^https:\/\/qishuibizhi\.com\/category\?[^#\s]+$/.test(pageUrl)) { return false; }
    const entries = pageUrl.substring(pageUrl.indexOf('?') + 1).split('&');
    const keys: string[] = [];
    let kind: string = '';
    let channel: string = '';
    let sort: string = '';
    for (const entry of entries) {
      const pair = entry.split('=');
      if (pair.length !== 2 || !['kind', 'channel', 'sort', 'tag'].includes(pair[0]) || keys.includes(pair[0])) { return false; }
      keys.push(pair[0]);
      if (pair[0] === 'kind') { kind = pair[1]; }
      if (pair[0] === 'channel') { channel = pair[1]; }
      if (pair[0] === 'sort') { sort = pair[1]; }
      if (pair[0] === 'tag') {
        try { if (!decodeURIComponent(pair[1]).trim() || pair[1].length > 900) { return false; } }
        catch (_) { return false; }
      }
    }
    return kind === 'video' && channel === 'phone' && ['recommend', 'latest', 'popular'].includes(sort);
  }

  static categoryScript(pageUrl: string, loadMore: boolean = false): string {
    if (!SiteVideo.isCategorySource(pageUrl)) { return "'invalid'"; }
    return `(() => {
      // qishui-video: category; exact source page and public video tab only.
      if (location.href !== ${JSON.stringify(pageUrl)}) return 'elsewhere';
      const tab = document.querySelector('.gallery-tabs button[role="tab"][aria-selected="true"]');
      if (!tab || tab.textContent.trim() !== '视频') return 'waiting';
      const visible = node => node && !node.hidden && node.getClientRects().length &&
        getComputedStyle(node).display !== 'none' && getComputedStyle(node).visibility !== 'hidden';
      if (Array.from(document.querySelectorAll('.feed-section [aria-busy="true"], .feed-section .loading-state, .feed-section .feed-loading, .feed-section .loading-spinner')).some(visible) ||
        /加载中/.test(String(document.querySelector('.load-more')?.textContent || ''))) return 'waiting';
      if (!Array.from(document.querySelectorAll('.wallpaper-card[data-kind="video"]')).some(visible)) return 'waiting';
      if (${loadMore}) {
        const root = document.scrollingElement;
        if (!root) return 'waiting';
        root.scrollTop = root.scrollHeight;
      }
      return 'ready';
    })()`;
  }

  static openScript(thumbnail: string, pageUrl: string = ''): string {
    return `(() => {
      // qishui-video: open; never substitute a similar title or another media kind.
      const page = new URL(location.href);
      if (page.origin !== 'https://qishuibizhi.com' || page.username || page.password ||
        (${JSON.stringify(pageUrl)} && location.href !== ${JSON.stringify(pageUrl)})) return false;
      const target = ${JSON.stringify(thumbnail)};
      const card = Array.from(document.querySelectorAll('.wallpaper-card[data-kind="video"]')).find(node =>
        Array.from(node.querySelectorAll('img')).some(image => (image.currentSrc || image.src) === target));
      const button = card && card.querySelector('.card-image-button');
      if (!button || button.disabled || button.getAttribute('role') === 'checkbox' || button.hidden ||
        !button.getClientRects().length || getComputedStyle(button).display === 'none' || getComputedStyle(button).visibility === 'hidden') return false;
      button.click(); return true;
    })()`;
  }

  static inspectScript(thumbnail: string): string {
    return `(() => {
      // qishui-video: inspect; read only public rendered media.
      const result = { matched: false, url: '' };
      const done = () => JSON.stringify(result);
      const page = new URL(location.href);
      if (page.origin !== 'https://qishuibizhi.com' || page.username || page.password) return done();
      const dialog = document.querySelector('dialog.detail-modal[open]');
      const video = dialog && dialog.querySelector('video.detail-video');
      if (!video) return done();
      const identity = value => {
        try {
          const u = new URL(value, location.href);
          if (u.protocol !== 'https:' || u.username || u.password) return '';
          for (const [key, val] of Array.from(u.searchParams.entries())) {
            if (/^(?:w|h|width|height|q|quality|dpr|resize)$/i.test(key) && /^\\d+(?:[.x]\\d+)?$/.test(val) ||
              /^(?:format|fm)$/i.test(key) && /^(?:jpe?g|png|webp|avif|heic)$/i.test(val) ||
              key === 'x-oss-process' && val.startsWith('image/')) u.searchParams.delete(key);
          }
          u.hash = '';
          return u.href;
        } catch (_) { return ''; }
      };
      const target = identity(${JSON.stringify(thumbnail)});
      // Video poster is the current video's public identity, never its download source.
      result.matched = Boolean(target && identity(video.poster) === target);
      if (!result.matched || video.hidden || !video.getClientRects().length) return done();
      const style = getComputedStyle(video);
      if (style.display === 'none' || style.visibility === 'hidden') return done();
      try {
        const u = new URL(video.getAttribute('src') || '', location.href);
        if (u.protocol !== 'https:' || !['a-ho-img.dtstatic.com', 'c-ssl.dtstatic.com'].includes(u.hostname) ||
          u.username || u.password || u.port || u.hash || !/^\\/uploads\\/[A-Za-z0-9_./-]+\\.mp4$/.test(u.pathname)) return done();
        for (const key of u.searchParams.keys()) {
          if (/^(?:token|ticket|signature|credential|authorization|auth|key|policy|expires|x-amz-.*|x-oss-.*)$/i.test(key)) return done();
        }
        result.url = u.href;
        // The hidden official viewer must not keep playing behind native Video.
        video.pause();
      } catch (_) {}
      return done();
    })()`;
  }

  static actionScript(thumbnail: string): string {
    return `(() => {
      // qishui-video: download; exactly one normal public primary click.
      const inspection = JSON.parse(${SiteVideo.inspectScript(thumbnail)});
      if (!inspection.matched || !inspection.url) return 'unmatched';
      const dialog = document.querySelector('dialog.detail-modal[open]');
      const button = Array.from(dialog.querySelectorAll('.detail-actions button')).find(node =>
        node.textContent.trim() === '下载视频' && !node.disabled && node.getAttribute('aria-disabled') !== 'true' &&
        !node.hidden && node.getClientRects().length && getComputedStyle(node).visibility !== 'hidden' &&
        getComputedStyle(node).display !== 'none');
      if (!button) return 'action';
      button.click();
      return 'submitted';
    })()`;
  }

  private async evaluate(control: OriginalBridge, script: string, timeoutMs: number = 1800): Promise<string> {
    let timer: number = -1;
    try {
      return await Promise.race<string>([control.evaluate(script), new Promise<string>((_resolve, reject) => {
        timer = setTimeout(() => reject(new Error('官网响应超时，请手动打开官网查看')), timeoutMs);
      })]);
    } finally { if (timer !== -1) { clearTimeout(timer); } }
  }

  private decode(text: string): SiteVideoSource {
    try {
      const value: string = text.startsWith('"') ? JSON.parse(text) as string : text;
      const result = JSON.parse(value) as SiteVideoSource;
      if (typeof result.matched === 'boolean' && typeof result.url === 'string' &&
        (!result.url || SiteVideo.isPublicSource(result.url))) { return result; }
    } catch (_) {}
    return new SiteVideoSource();
  }

  private async pause(): Promise<void> {
    await new Promise<void>((resolve) => { setTimeout(resolve, 200); });
  }

  async resolve(control: OriginalBridge, thumbnail: string, pageUrl: string = ''): Promise<SiteVideoSource> {
    const generation = ++this.generation;
    const deadline = Date.now() + 24000;
    const active = (): boolean => generation === this.generation;
    const check = (): void => {
      if (!active()) { throw new Error('已取消视频加载'); }
      if (Date.now() >= deadline) { throw new Error('视频查找超时，请返回分类重新打开'); }
    };
    const evaluate = async (script: string): Promise<string> => {
      check();
      const value = await this.evaluate(control, script, Math.min(1800, deadline - Date.now()));
      check();
      return value;
    };
    let result = this.decode(await evaluate(SiteVideo.inspectScript(thumbnail)));
    if (result.url) { return result; }
    await evaluate(SiteCatalog.closeCardScript());
    let opened = await evaluate(SiteVideo.openScript(thumbnail)) === 'true';
    let restoring: boolean = false;
    let sawSource: boolean = false;
    let pages: number = 0;
    let nextPageAt: number = Date.now() + 1200;
    if (!opened) {
      if (!SiteVideo.isCategorySource(pageUrl)) { throw new Error('未找到当前视频，请返回分类重新打开'); }
      const state = (await evaluate(SiteVideo.categoryScript(pageUrl))).replace(/^"|"$/g, '');
      restoring = true;
      sawSource = state !== 'elsewhere';
      if (!sawSource) { check(); control.navigate(pageUrl); }
    }
    while (active() && Date.now() < deadline) {
      if (opened) {
        result = this.decode(await evaluate(SiteVideo.inspectScript(thumbnail)));
        if (result.url) { return result; }
      } else if (restoring) {
        const state = (await evaluate(SiteVideo.categoryScript(pageUrl))).replace(/^"|"$/g, '');
        if (state === 'elsewhere' && sawSource) { throw new Error('官网分类已变化，请返回分类重新打开'); }
        if (state !== 'elsewhere') { sawSource = true; }
        if (state === 'ready') {
          opened = await evaluate(SiteVideo.openScript(thumbnail, pageUrl)) === 'true';
          if (!opened && pages < 10 && Date.now() >= nextPageAt) {
            const more = (await evaluate(SiteVideo.categoryScript(pageUrl, true))).replace(/^"|"$/g, '');
            if (more === 'elsewhere') { throw new Error('官网分类已变化，请返回分类重新打开'); }
            if (more === 'ready') { pages++; nextPageAt = Date.now() + 1200; }
          }
        }
      }
      await this.pause();
    }
    check();
    throw new Error('视频地址暂不可用，请打开官网查看');
  }

  // Call only after an explicit user tap. Never retry an uncertain quota-bearing click.
  async requestDownload(control: OriginalBridge, thumbnail: string): Promise<boolean> {
    const generation = this.generation;
    if (!control.downloadSnapshot) { throw new Error('下载状态不可用，请打开官网处理'); }
    try {
      const result = (await this.evaluate(control, SiteVideo.actionScript(thumbnail))).replace(/^"|"$/g, '');
      if (generation !== this.generation) { return false; }
      if (result === 'unmatched') { throw new Error('官网当前视频已变化，请重新打开视频'); }
      if (result === 'action') { throw new Error('官网暂未提供下载视频按钮，请打开官网处理'); }
      return result === 'submitted';
    } catch (error) {
      // A timeout may occur after the click: callers observe the delegate once, never resubmit.
      throw new Error((error as Error).message || '官网下载视频响应异常，请打开官网查看');
    }
  }
}
