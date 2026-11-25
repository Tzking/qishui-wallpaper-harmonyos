import { Wallpaper } from '../models/Wallpaper';
import { SiteCatalog } from './SiteCatalog';
import { SiteSearch } from './SiteSearch';

export class OriginalDownloadSnapshot {
  state: 'idle' | 'downloading' | 'completed' | 'failed' = 'idle';
  attempt: number = 0;
  serial: number = 0;
  received: number = 0;
  total: number = 0;
  percent: number = 0;
  failure: string = '';
  path: string = '';
}

export interface OriginalBridge {
  evaluate(script: string): Promise<string>;
  navigate(url: string): void;
  readonly downloadSerial?: () => number;
  readonly downloadSnapshot?: () => OriginalDownloadSnapshot;
}

export class OriginalSourceResult {
  url: string = '';
  matched: boolean = false;
}

// Uses the same rendered public cards and detail viewer a visitor can operate.
// It never derives a full image by removing CDN resize parameters.
export class OriginalSource {
  private generation: number = 0;

  cancel(): void { this.generation++; }

  static inspectScript(thumbnail: string): string {
    return `(() => {
      // qishui-original: inspect
      const result = { url: '', matched: false };
      const done = () => JSON.stringify(result);
      if (location.protocol !== 'https:' || !/^(www\\.)?qishuibizhi\\.com$/.test(location.hostname)) return done();
      const dialog = document.querySelector('dialog.detail-modal[open]');
      if (!dialog) return done();
      const target = ${JSON.stringify(thumbnail)};
      const identity = value => {
        try {
          const u = new URL(value, location.href);
          if (u.protocol !== 'https:') return '';
          // Compare only known image transforms; retain query image identities.
          for (const [key, val] of Array.from(u.searchParams.entries())) {
            if ((/^(?:w|h|width|height|q|quality|dpr|resize)$/i.test(key) && /^\\d+(?:[.x]\\d+)?$/.test(val)) ||
              (/^(?:format|fm)$/i.test(key) && /^(?:jpe?g|png|webp|avif|heic)$/i.test(val)) ||
              (key === 'x-oss-process' && val.startsWith('image/'))) u.searchParams.delete(key);
          }
          // The official viewer publicly falls back between these two Huaban CDN hosts.
          if (u.hostname === 'gd-hbimg.huaban.com') u.hostname = 'hbimg.huabanimg.com';
          u.hash = '';
          return u.href;
        }
        catch (_) { return ''; }
      };
      const full = dialog.querySelector('.detail-image img.detail-progressive-full');
      const thumb = dialog.querySelector('.detail-image img.detail-progressive-thumb');
      const expected = identity(target);
      const positionNode = dialog.querySelector('.detail-position');
      const position = String(positionNode && positionNode.textContent || '').trim().match(/^(\\d+)\\s*\\/\\s*(\\d+)$/);
      const strip = Array.from(dialog.querySelectorAll('.detail-thumbnail img'));
      const indexed = position && Number(position[2]) === strip.length && Number(position[1]) > 0 &&
        Number(position[1]) <= strip.length ? strip[Number(position[1]) - 1] : null;
      const selected = dialog.querySelector('.detail-thumbnail[aria-current="true"] img');
      const current = selected || indexed;
      result.matched = Boolean(expected && (current ? identity(current.currentSrc || current.src) === expected :
        [full, thumb].some(image => image && identity(image.currentSrc || image.src) === expected)));
      // The explicit full-image element supplies the URL even while ArkWeb is
      // still loading/decoding it. Native HTTP validates the received file;
      // browser decoding must not be a prerequisite for starting that request.
      if (!result.matched || !full || !(full.currentSrc || full.src)) return done();
      const style = getComputedStyle(full);
      if (style.display === 'none' || style.visibility === 'hidden' || full.hidden || !full.getClientRects().length) return done();
      const meta = dialog.querySelector('.detail-meta');
      const size = String(meta && meta.textContent || '').match(/(\\d{2,6})\\s*[×xX*]\\s*(\\d{2,6})/);
      if (!size || Number(size[1]) <= 0 || Number(size[2]) <= 0) return done();
      if (full.naturalWidth && full.naturalHeight &&
        (Number(size[1]) !== full.naturalWidth || Number(size[2]) !== full.naturalHeight)) return done();
      try {
        // currentSrc can still refer to the previous slide while a new src is loading.
        const source = !full.complete && full.src ? full.src : full.currentSrc || full.src;
        const u = new URL(source, location.href);
        if (u.protocol !== 'https:' || u.username || u.password || u.port && u.port !== '443') return done();
        if (/(?:[?&])(?:token|ticket|signature|credential|authorization|x-amz-[^=]*|x-oss-signature)=/i.test(u.search)) return done();
        result.url = u.href;
      } catch (_) {}
      return done();
    })()`;
  }

  static openScript(thumbnail: string): string {
    return `(() => {
      // qishui-original: open
      if (location.protocol !== 'https:' || !/^(www\\.)?qishuibizhi\\.com$/.test(location.hostname)) return false;
      const target = ${JSON.stringify(thumbnail)};
      const identity = value => {
        try {
          const u = new URL(value, location.href);
          if (u.protocol !== 'https:') return '';
          // Compare only known image transforms; retain query image identities.
          for (const [key, val] of Array.from(u.searchParams.entries())) {
            if ((/^(?:w|h|width|height|q|quality|dpr|resize)$/i.test(key) && /^\\d+(?:[.x]\\d+)?$/.test(val)) ||
              (/^(?:format|fm)$/i.test(key) && /^(?:jpe?g|png|webp|avif|heic)$/i.test(val)) ||
              (key === 'x-oss-process' && val.startsWith('image/'))) u.searchParams.delete(key);
          }
          // The official viewer publicly falls back between these two Huaban CDN hosts.
          if (u.hostname === 'gd-hbimg.huaban.com') u.hostname = 'hbimg.huabanimg.com';
          u.hash = '';
          return u.href;
        }
        catch (_) { return ''; }
      };
      const expected = identity(target);
      if (!expected) return false;
      const cards = Array.from(document.querySelectorAll('.wallpaper-card'));
      const card = cards.find(node => {
        const image = node.querySelector('img');
        return image && identity(image.currentSrc || image.src) === expected;
      });
      const button = card && card.querySelector('.card-image-button');
      if (!button || button.disabled || !button.getClientRects().length) return false;
      button.click();
      return true;
    })()`;
  }

  static actionScript(thumbnail: string, allowPrepare: boolean = true): string {
    return `(() => {
      // qishui-original: download
      const inspection = JSON.parse(${OriginalSource.inspectScript(thumbnail)});
      if (!inspection.matched) return 'unmatched';
      const dialog = document.querySelector('dialog.detail-modal[open]');
      const ready = Array.from(dialog.querySelectorAll('.detail-save-options button')).find(node =>
        node.textContent.trim() === '下载文件' && !node.disabled && node.getClientRects().length) ||
        Array.from(dialog.querySelectorAll('.detail-actions button')).find(node =>
          node.textContent.trim() === '下载图片' && !node.disabled && node.getClientRects().length);
      if (ready) { ready.click(); return 'started'; }
      const button = Array.from(dialog.querySelectorAll('.detail-actions button')).find(node =>
        node.textContent.trim() === '下载壁纸' && !node.disabled && node.getClientRects().length);
      if (button) {
        if (!${allowPrepare}) return 'waiting';
        button.click(); return 'preparing';
      }
      return 'action';
    })()`;
  }

  static categoryRouteReadyScript(expectedUrl: string): string {
    return `(() => {
      // qishui-original: category-route-ready
      try {
        const expected = new URL(${JSON.stringify(expectedUrl)});
        const current = new URL(location.href);
        if (expected.origin !== 'https://qishuibizhi.com' || expected.username || expected.password || expected.hash || expected.pathname !== '/category' || current.href !== expected.href) return false;
        const allowed = ['kind', 'channel', 'sort', 'tag'];
        if (Array.from(expected.searchParams.keys()).some(key => !allowed.includes(key) || expected.searchParams.getAll(key).length !== 1)) return false;
        if (!['image', 'wide', 'brand', 'video'].includes(expected.searchParams.get('kind'))) return false;
        if (expected.searchParams.has('channel') && !['phone', 'desktop'].includes(expected.searchParams.get('channel'))) return false;
        if (expected.searchParams.has('sort') && !['recommend', 'latest', 'popular'].includes(expected.searchParams.get('sort'))) return false;
        const visible = node => {
          if (!node || !node.isConnected || node.hidden || node.getAttribute('aria-hidden') === 'true' || !node.getClientRects().length) return false;
          const style = getComputedStyle(node);
          return style.display !== 'none' && style.visibility !== 'hidden';
        };
        const selected = document.querySelector('.gallery-tabs [role="tab"][aria-selected="true"]');
        if (!visible(selected) || selected.disabled || selected.getAttribute('aria-disabled') === 'true') return false;
        const feed = document.querySelector('.feed-section');
        if (!visible(feed)) return false;
        if (Array.from(document.querySelectorAll('.feed-section[aria-busy="true"], .feed-section [aria-busy="true"], .feed-section .loading-state, .feed-section .feed-loading, .feed-section .loading-spinner')).some(visible)) return false;
        if (Array.from(document.querySelectorAll('.load-more')).some(node => visible(node) && /加载中/.test(node.textContent || ''))) return false;
        const cards = Array.from(document.querySelectorAll('.feed-section .wallpaper-card')).some(visible);
        const empty = Array.from(document.querySelectorAll('.feed-section .feed-empty[role="status"], .feed-section .empty-state[role="status"]')).some(node => visible(node) && /暂无|没有|未找到/.test(node.textContent || ''));
        return cards || empty;
      } catch (_) { return false; }
    })()`;
  }

  private async evaluate(control: OriginalBridge, script: string): Promise<string> {
    let timer: number = -1;
    try {
      return await Promise.race<string>([control.evaluate(script), new Promise<string>((_resolve, reject) => {
        timer = setTimeout(() => reject(new Error('网页响应超时，请重试')), 1800);
      })]);
    } finally { if (timer !== -1) { clearTimeout(timer); } }
  }

  private decode(text: string): OriginalSourceResult {
    try {
      let value: string = text;
      if (value.startsWith('"')) { value = JSON.parse(value) as string; }
      const result = JSON.parse(value) as OriginalSourceResult;
      if (typeof result.matched !== 'boolean' || typeof result.url !== 'string') { return new OriginalSourceResult(); }
      return result;
    } catch (_) { return new OriginalSourceResult(); }
  }

  private async pause(): Promise<void> {
    return new Promise<void>((resolve) => { setTimeout(resolve, 200); });
  }

  async resolve(control: OriginalBridge, item: Wallpaper,
    onProgress: (message: string) => void): Promise<OriginalSourceResult> {
    const generation = ++this.generation;
    const deadline = Date.now() + 24000;
    const active = (): boolean => generation === this.generation && Date.now() < deadline;
    onProgress('正在定位原图…');
    let result = this.decode(await this.evaluate(control, OriginalSource.inspectScript(item.thumbnail)));
    if (generation !== this.generation) { throw new Error('已取消原图查找'); }
    if (result.url) { return result; }
    await this.evaluate(control, SiteCatalog.closeCardScript());
    if (generation !== this.generation) { throw new Error('已取消原图查找'); }
    let opened = await this.evaluate(control, OriginalSource.openScript(item.thumbnail)) === 'true';
    if (generation !== this.generation) { throw new Error('已取消原图查找'); }
    let openedAt: number = opened ? Date.now() : 0;
    let searched: boolean = false;
    let categoryReady = opened;
    let searchQuery: string = '';
    const categoryRoute = /^https:\/\/(?:www\.)?qishuibizhi\.com\/category(?:[?#]|$)/i.test(item.url);
    if (!opened) {
      const search = item.url.match(/^https:\/\/(?:www\.)?qishuibizhi\.com\/search\?(?:[^#]*&)?word=([^&#]*)/i);
      if (search) {
        try { searchQuery = SiteSearch.normalize(decodeURIComponent(search[1].replace(/\+/g, ' '))); } catch (_) {}
      }
      if (!/^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(item.url)) { throw new Error('壁纸来源地址无效'); }
      control.navigate(item.url);
    }
    let pages: number = 0;
    let nextPageAt: number = Date.now() + 1600;
    while (active()) {
      if (!opened) {
        if (searchQuery) {
          categoryReady = await this.evaluate(control, SiteSearch.prepareScript(searchQuery)) === 'true';
          if (generation !== this.generation) { throw new Error('已取消原图查找'); }
        } else if (categoryRoute) {
          // Navigation is asynchronous: do not page or open cards in the old document.
          categoryReady = await this.evaluate(control, OriginalSource.categoryRouteReadyScript(item.url)) === 'true';
          if (generation !== this.generation) { throw new Error('已取消原图查找'); }
        } else if (!categoryReady) {
          const category = ['手机壁纸', '电脑壁纸', '头像'].includes(item.category) ? item.category : '手机壁纸';
          categoryReady = await this.evaluate(control, SiteCatalog.categoryScript(category)) === 'true';
          if (generation !== this.generation) { throw new Error('已取消原图查找'); }
        }
        opened = (!categoryRoute || categoryReady) && await this.evaluate(control, OriginalSource.openScript(item.thumbnail)) === 'true';
        if (generation !== this.generation) { throw new Error('已取消原图查找'); }
        if (opened) { openedAt = Date.now(); }
        if (!opened && !searched && pages >= 3 && item.title.trim().length > 1) {
          // This route is emitted by the site's public search form (word, max 100).
          searchQuery = SiteSearch.normalize(item.title);
          control.navigate(SiteSearch.url(searchQuery));
          searched = true;
          categoryReady = true;
          pages = 0;
          nextPageAt = Date.now() + 1800;
        }
        if (!opened && categoryReady && Date.now() >= nextPageAt && pages < 10) {
          onProgress('正在找回收藏的原图…');
          await this.evaluate(control, SiteCatalog.loadMoreScript());
          pages++;
          nextPageAt = Date.now() + 1600;
        }
      } else {
        result = this.decode(await this.evaluate(control, OriginalSource.inspectScript(item.thumbnail)));
        if (generation !== this.generation) { throw new Error('已取消原图查找'); }
        if (result.url) { return result; }
        if (result.matched) {
          onProgress('正在确认原图分辨率…');
          if (Date.now() - openedAt >= 6000) { return result; }
        }
      }
      await this.pause();
    }
    if (generation !== this.generation) { throw new Error('已取消原图查找'); }
    return result;
  }

  async restoreCatalog(control: OriginalBridge, category: string): Promise<void> {
    // Restore the requested category after a favorite search before collection resumes.
    await this.evaluate(control, SiteCatalog.closeCardScript()).catch(() => '');
    const deadline = Date.now() + 4000;
    while (Date.now() < deadline) {
      const ready = await this.evaluate(control, SiteCatalog.categoryScript(category)).catch(() => '');
      if (ready === 'true') { return; }
      await this.pause();
    }
  }

  // Observe the delegate only: this method never clicks or retries the website.
  async waitDownload(control: OriginalBridge, baselineSerial: number,
    cancel: () => boolean = () => false,
    onProgress: (snapshot: OriginalDownloadSnapshot) => void = () => {},
    baselineAttempt: number = -1): Promise<OriginalDownloadSnapshot> {
    const generation = this.generation;
    const deadline = Date.now() + 180000;
    let observed = new OriginalDownloadSnapshot();
    let attempt: number = 0;
    const failed = (message: string): OriginalDownloadSnapshot => {
      const result = new OriginalDownloadSnapshot();
      result.state = 'failed';
      result.attempt = observed.attempt;
      result.serial = observed.serial;
      result.failure = message;
      return result;
    };
    if (!control.downloadSnapshot) { return failed('下载状态不可用，请打开官网处理'); }
    while (Date.now() < deadline) {
      if (generation !== this.generation || cancel()) { return failed('已取消下载等待'); }
      observed = control.downloadSnapshot();
      if (observed.serial > baselineSerial || (baselineAttempt >= 0 && observed.attempt > baselineAttempt)) {
        if (attempt > 0 && observed.attempt !== attempt) { return failed('下载任务已变化，请在下载页查看'); }
        attempt = observed.attempt;
        onProgress(observed);
        if (observed.state === 'completed' || observed.state === 'failed') { return observed; }
      }
      await this.pause();
    }
    return failed('下载等待超时，请在下载页查看或打开官网处理');
  }

  async requestWebsiteDownload(control: OriginalBridge, item: Wallpaper): Promise<boolean> {
    const generation = this.generation;
    const deadline = Date.now() + 90000;
    const initialSerial = control.downloadSerial ? control.downloadSerial() : 0;
    const initialAttempt = control.downloadSnapshot ? control.downloadSnapshot().attempt : -1;
    let primaryAttempted: boolean = false;
    while (generation === this.generation && Date.now() < deadline) {
      if (control.downloadSnapshot) {
        const snapshot = control.downloadSnapshot();
        if (snapshot.attempt > initialAttempt && snapshot.state === 'failed') { return false; }
      }
      if (control.downloadSerial && control.downloadSerial() > initialSerial) { return true; }
      const allowPrepare = !primaryAttempted;
      // Evaluation may time out after the page already clicked the quota-bearing
      // primary. Consume this attempt before evaluating so it is never retried.
      primaryAttempted = true;
      let value: string = '';
      try {
        value = (await this.evaluate(control,
          OriginalSource.actionScript(item.thumbnail, allowPrepare))).replace(/^"|"$/g, '');
      } catch (_) {
        // An unknown result is not proof of a download. Keep observing the
        // delegate and secondary action without submitting the primary again.
      }
      if (generation !== this.generation || Date.now() >= deadline) { return false; }
      if (value === 'unmatched') { return false; }
      if (value === 'started' || (control.downloadSerial && control.downloadSerial() > initialSerial)) { return true; }
      if (value === 'action' && allowPrepare) { return false; }
      await this.pause();
    }
    // Preparing alone does not confirm a download. Completion remains the
    // delegate's responsibility after an observed start or secondary action.
    return false;
  }
}
