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
  // ArkWeb identifies each delegate task by GUID. It is the only evidence that
  // binds a completion to the authorization this flow actually submitted.
  guid: string = '';
}

// Result of the single authorization action: which delegate task it started and
// whether the primary or secondary control was committed. Callers must only
// report completion for this GUID.
export class DownloadBinding {
  started: boolean = false;
  serial: number = 0;
  attempt: number = 0;
  guid: string = '';
}

// One ArkWeb download task registered by the delegate after a known baseline.
// The GUID is the only value that can bind a completion to a click.
export class DownloadTaskRef {
  guid: string = '';
  attempt: number = 0;
}

// Read-only state of the official detail right before an authorized click. It
// carries no side effect: no clicks, no navigation.
export class OriginalDialogState {
  matched: boolean = false;
  url: string = '';
  secondary: boolean = false;
  primary: boolean = false;
}

// Outcome of the bounded background preparation started when a detail opens.
// It never authorizes anything; `done` is false when a newer detail replaced it.
export class OriginalPreparation {
  itemKey: string = '';
  matched: boolean = false;
  url: string = '';
  reason: string = '';
  done: boolean = false;
  // Page-side guard of the document this preparation belongs to. A later
  // authorization must carry the same values, so a script still queued for an
  // earlier detail cannot click anything in the document now on screen.
  seq: number = 0;
  doc: string = '';
}

// Stable identity for binding preparation and download to one selected item.
export class OriginalTarget {
  static key(item: Wallpaper): string {
    return `${item.id}\u0000${item.thumbnail}`;
  }
}

// One opened detail generation. The sequence is armed inside the page so a
// script queued for an older detail cannot act on the document now on screen.
export class OriginalTicket {
  itemKey: string = '';
  seq: number = 0;
}

export interface OriginalBridge {
  evaluate(script: string): Promise<string>;
  navigate(url: string): void;
  readonly downloadSerial?: () => number;
  readonly downloadSnapshot?: () => OriginalDownloadSnapshot;
  // ArkWeb delegate GUID of the task this flow authorized. Used to prove that a
  // completion belongs to our click rather than to any concurrent download.
  readonly downloadGuid?: () => string;
  // Read-only: task registered after a known baseline, carrying its GUID. Used
  // to bind authorization to exactly one delegate task.
  readonly downloadTask?: (baselineAttempt: number) => DownloadTaskRef;
}

export class OriginalSourceResult {
  url: string = '';
  matched: boolean = false;
  // 'missing' means an already prepared public feed was paged through without
  // any matching card. 'preparing' means the feed/card never became usable, so
  // absence must not be reported as a definitive miss.
  reason: string = '';
}

// Read-only snapshot of the current public feed, used only to classify the
// outcome of a failed lookup. It never clicks anything.
export class OriginalFeedState {
  ready: boolean = false;
  cards: number = 0;
  matched: boolean = false;
  hasMore: boolean = false;
  empty: boolean = false;
}

// Uses the same rendered public cards and detail viewer a visitor can operate.
// It never derives a full image by removing CDN resize parameters.
export class OriginalSource {
  private generation: number = 0;

  // Upper bound for the read-only background preparation that runs right after a
  // detail opens. Bounded so an unusable detail surfaces its hint well inside the
  // 8 s failure-path budget; the native preview never waits for any of it.
  static readonly PREPARE_BUDGET_MS: number = 6000;

  cancel(): void { this.generation++; }

  // A wallpaper without a public HTTPS image identity or an official source page
  // cannot be verified. Such an item must exit or move to the visible website;
  // a similarly titled card must never stand in for it.
  static hasPublicIdentity(item: Wallpaper): boolean {
    if (!/^https:\/\//i.test(item.thumbnail)) { return false; }
    if (/(?:[?&])(?:token|ticket|signature|credential|authorization|x-amz-[^=]*)=/i.test(item.thumbnail)) { return false; }
    return /^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(item.url);
  }

  // One public image identity for card lookup, detail matching and feed checks.
  // Only recognized render transforms are ignored; the media URL that is later
  // returned is always the untouched public URL. A catalog item cached at one
  // column width re-renders with different numeric resize values, and Huaban
  // encodes the same render as a pathname suffix, so both must not split identity.
  static identityScript(): string {
    return `const identity = value => {
      try {
        const u = new URL(value, location.href);
        if (u.protocol !== 'https:') return '';
        // Compare only known image transforms; retain query image identities.
        for (const [key, val] of Array.from(u.searchParams.entries())) {
          if ((/^(?:w|h|width|height|q|quality|dpr|resize)$/i.test(key) && /^\\d+(?:[.x]\\d+)?$/.test(val)) ||
            (/^(?:format|fm)$/i.test(key) && /^(?:jpe?g|png|webp|avif|heic)$/i.test(val)) ||
            (/^(?:x-oss-process|x-image-process|imageView2|imageMogr2)$/i.test(key) &&
              /^(?:image|imageView2|imageMogr2)\\/[a-z0-9_,.\\/=-]+$/i.test(val))) u.searchParams.delete(key);
        }
        // Parameter order is not part of the image identity.
        u.searchParams.sort();
        u.hash = '';
        const host = u.hostname;
        // The official viewer publicly falls back between these two Huaban CDN
        // hosts; only that observed pair is combined.
        const huaban = /(?:^|\\.)huaban(?:img)?\\.com$/i.test(host);
        if (host === 'gd-hbimg.huaban.com') u.hostname = 'hbimg.huabanimg.com';
        // Huaban render variants append width/format to the media path.
        if (huaban) u.pathname = u.pathname.replace(/_(?:fw|sq)\\d+(?:webp|jpg|jpeg|png)?$/i, '');
        // Build without href so an empty query cannot leave a trailing '?'.
        return u.origin + u.pathname + u.search;
      }
      catch (_) { return ''; }
    };`;
  }

  static inspectScript(thumbnail: string): string {
    return `(() => {
      // qishui-original: inspect
      const result = { url: '', matched: false };
      const done = () => JSON.stringify(result);
      if (location.protocol !== 'https:' || !/^(www\\.)?qishuibizhi\\.com$/.test(location.hostname)) return done();
      const dialog = document.querySelector('dialog.detail-modal[open]');
      if (!dialog) return done();
      const target = ${JSON.stringify(thumbnail)};
      ${OriginalSource.identityScript()}
      ${OriginalSource.imageSourceScript()}
      const full = dialog.querySelector('.detail-image img.detail-progressive-full');
      const thumb = dialog.querySelector('.detail-image img.detail-progressive-thumb');
      const expected = identity(target);
      const matches = image => Boolean(image) && imageSources(image).some(value => identity(value) === expected);
      const positionNode = dialog.querySelector('.detail-position');
      const position = String(positionNode && positionNode.textContent || '').trim().match(/^(\\d+)\\s*\\/\\s*(\\d+)$/);
      const strip = Array.from(dialog.querySelectorAll('.detail-thumbnail img'));
      const indexed = position && Number(position[2]) === strip.length && Number(position[1]) > 0 &&
        Number(position[1]) <= strip.length ? strip[Number(position[1]) - 1] : null;
      const selected = dialog.querySelector('.detail-thumbnail[aria-current="true"] img');
      const current = selected || indexed;
      result.matched = Boolean(expected && (current ? matches(current) : [full, thumb].some(matches)));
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

  // All public render attributes an <img> may carry for the same upload. A
  // cached catalog URL is compared through identity(), never used as a download.
  static imageSourceScript(): string {
    return `const attr = (node, name) => {
      if (!node || typeof node.getAttribute !== 'function') return '';
      try { return node.getAttribute(name) || ''; } catch (_) { return ''; }
    };
    const imageSources = image => {
      const values = [];
      const add = value => {
        const text = String(value || '').trim();
        if (text && !/^(?:data|blob|about):/i.test(text)) values.push(text);
      };
      if (!image) return values;
      // A newly assigned src wins while the image is still loading; afterwards
      // currentSrc is the slide actually on screen. A previous slide's
      // currentSrc is never included, so it cannot authorize another original.
      const pending = image.complete === false && image.src;
      if (!pending && image.currentSrc) { add(image.currentSrc); return values; }
      add(image.src);
      add(attr(image, 'src')); add(attr(image, 'data-src'));
      add(attr(image, 'data-original')); add(attr(image, 'data-lazy-src'));
      const srcset = attr(image, 'srcset') || attr(image, 'data-srcset');
      if (srcset) String(srcset).split(',').forEach(part => add(String(part).trim().split(/\\s+/)[0]));
      let lazy = null;
      if (typeof image.closest === 'function') {
        try { lazy = image.closest('[data-background-image], [style*="background-image"]'); } catch (_) {}
      }
      if (lazy) {
        const style = attr(lazy, 'style');
        const match = style.match(/background-image\\s*:\\s*url\\(['"]?([^'")]+)['"]?\\)/i);
        if (match) add(match[1]);
        add(attr(lazy, 'data-background-image'));
      }
      return values.filter((value, index) => values.indexOf(value) === index);
    };
    const cardNodes = () => {
      const cards = Array.from(document.querySelectorAll('.wallpaper-card'));
      if (cards.length) return cards;
      return Array.from(document.querySelectorAll('.wallpaper-grid img, .feed-grid img, .feed-masonry img'))
        .map(image => {
          if (typeof image.closest !== 'function') return null;
          try { return image.closest('article, a[href], [role="listitem"]') || image.parentElement || null; } catch (_) { return null; }
        })
        .filter(node => Boolean(node));
    };
    const cardImages = node => {
      if (!node) return [];
      if (typeof node.matches === 'function') {
        try { if (node.matches('img')) return [node]; } catch (_) {}
      }
      let list = [];
      if (typeof node.querySelectorAll === 'function') {
        try { list = Array.from(node.querySelectorAll('img')); } catch (_) { list = []; }
      }
      if (list.length) return list;
      if (typeof node.querySelector === 'function') {
        try { const one = node.querySelector('img'); return one ? [one] : []; } catch (_) { return []; }
      }
      return [];
    };
    const cardMatches = (node, expected) => cardImages(node)
      .some(image => imageSources(image).some(value => identity(value) === expected));`;
  }

  static openScript(thumbnail: string): string {
    return `(() => {
      // qishui-original: open
      if (location.protocol !== 'https:' || !/^(www\\.)?qishuibizhi\\.com$/.test(location.hostname)) return false;
      const target = ${JSON.stringify(thumbnail)};
      ${OriginalSource.identityScript()}
      ${OriginalSource.imageSourceScript()}
      const expected = identity(target);
      if (!expected) return false;
      const card = cardNodes().find(node => cardMatches(node, expected));
      if (!card) return false;
      // Only the public preview control may be activated; save/select/batch
      // controls must never be clicked as a substitute.
      const button = card.querySelector('.card-image-button') || card.querySelector('.card-image') || card.querySelector('a[href]');
      if (!button || button.disabled || attr(button, 'role') === 'checkbox' ||
        !button.getClientRects().length) return false;
      button.click();
      return true;
    })()`;
  }

  // Every guarded script re-reads the page-side ticket synchronously at the
  // moment ArkWeb actually executes it. A script still queued when the detail
  // changed therefore refuses to click or close the document now on screen.
  static guardScript(itemKey: string, seq: number): string {
    return `const ticketOk = () => {
      try {
        const t = window.__qishuiOriginalTicket;
        return Boolean(t) && t.key === ${JSON.stringify(itemKey)} && t.seq === ${seq} && t.href === location.href;
      } catch (_) { return false; }
    };`;
  }

  static armScript(itemKey: string, seq: number): string {
    return `(() => {
      // qishui-original: arm
      try {
        window.__qishuiOriginalTicket = { key: ${JSON.stringify(itemKey)}, seq: ${seq}, href: location.href };
        return true;
      } catch (_) { return false; }
    })()`;
  }

  // Clears the guard when the detail is closed or another item is selected, so
  // a still-queued script can never act on a page the visitor already left.
  static disarmScript(): string {
    return `(() => {
      // qishui-original: disarm
      try { delete window.__qishuiOriginalTicket; return true; } catch (_) { return false; }
    })()`;
  }

  static openGuardedScript(thumbnail: string, itemKey: string, seq: number): string {
    return `(() => {
      // qishui-original: open-guarded
      ${OriginalSource.guardScript(itemKey, seq)}
      if (!ticketOk()) return false;
      if (location.protocol !== 'https:' || !/^(www\\.)?qishuibizhi\\.com$/.test(location.hostname)) return false;
      const target = ${JSON.stringify(thumbnail)};
      ${OriginalSource.identityScript()}
      ${OriginalSource.imageSourceScript()}
      const expected = identity(target);
      if (!expected) return false;
      const card = cardNodes().find(node => cardMatches(node, expected));
      if (!card) return false;
      const button = card.querySelector('.card-image-button') || card.querySelector('.card-image') || card.querySelector('a[href]');
      if (!button || button.disabled || attr(button, 'role') === 'checkbox' ||
        !button.getClientRects().length) return false;
      button.click();
      return true;
    })()`;
  }

  // Closes the card viewer only if it still belongs to the armed detail.
  static closeCardGuardedScript(itemKey: string, seq: number): string {
    return `(() => {
      // qishui-original: close-guarded
      ${OriginalSource.guardScript(itemKey, seq)}
      if (!ticketOk()) return false;
      const page = new URL(location.href);
      if (page.origin !== 'https://qishuibizhi.com' || page.username || page.password) return false;
      const dialog = document.querySelector('dialog.detail-modal[open]');
      if (!dialog) return false;
      const button = dialog.querySelector('button[aria-label*="关闭"], button[title*="关闭"], .modal-close, .close-button');
      if (button) button.click();
      else dialog.close();
      return true;
    })()`;
  }

  static loadMoreGuardedScript(itemKey: string, seq: number): string {
    return `(() => {
      // qishui-original: load-more-guarded
      ${OriginalSource.guardScript(itemKey, seq)}
      if (!ticketOk()) return false;
      const page = new URL(location.href);
      if (page.origin !== 'https://qishuibizhi.com' || page.username || page.password) return false;
      const root = document.scrollingElement;
      if (!root) return false;
      root.scrollTop = root.scrollHeight;
      return true;
    })()`;
  }

  // Read-only preflight of the dialog before one authorization click. It never
  // clicks; it only reports which single control is currently available.
  static dialogStateScript(thumbnail: string, itemKey: string, seq: number): string {
    return `(() => {
      // qishui-original: dialog-state
      const state = { matched: false, url: '', secondary: false, primary: false };
      ${OriginalSource.guardScript(itemKey, seq)}
      if (!ticketOk()) return JSON.stringify(state);
      try {
        const inspection = JSON.parse(${OriginalSource.inspectScript(thumbnail)});
        state.matched = inspection.matched === true;
        state.url = typeof inspection.url === 'string' ? inspection.url : '';
        const dialog = document.querySelector('dialog.detail-modal[open]');
        if (!dialog) return JSON.stringify(state);
        state.secondary = Array.from(dialog.querySelectorAll('.detail-save-options button')).some(node =>
          node.textContent.trim() === '下载文件' && !node.disabled && node.getClientRects().length) ||
          Array.from(dialog.querySelectorAll('.detail-actions button')).some(node =>
            node.textContent.trim() === '下载图片' && !node.disabled && node.getClientRects().length);
        state.primary = Array.from(dialog.querySelectorAll('.detail-actions button')).some(node =>
          node.textContent.trim() === '下载壁纸' && !node.disabled && node.getClientRects().length);
      } catch (_) {}
      return JSON.stringify(state);
    })()`;
  }

  static actionGuardedScript(thumbnail: string, itemKey: string, seq: number, allowPrepare: boolean): string {
    return `(() => {
      // qishui-original: download-guarded
      ${OriginalSource.guardScript(itemKey, seq)}
      if (!ticketOk()) return 'changed';
      const inspection = JSON.parse(${OriginalSource.inspectScript(thumbnail)});
      if (!inspection.matched) return 'unmatched';
      const dialog = document.querySelector('dialog.detail-modal[open]');
      if (!dialog) return 'changed';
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

  // Read-only classification of the public feed: it distinguishes "this feed was
  // fully read and the object is absent" from "the feed never became usable".
  static feedStateScript(thumbnail: string): string {
    return `(() => {
      // qishui-original: feed-state
      const state = { ready: false, cards: 0, matched: false, hasMore: false, empty: false };
      try {
        const page = new URL(location.href);
        if (page.origin !== 'https://qishuibizhi.com' || page.username || page.password) return JSON.stringify(state);
        const target = ${JSON.stringify(thumbnail)};
        ${OriginalSource.identityScript()}
        ${OriginalSource.imageSourceScript()}
        const expected = identity(target);
        const visible = node => {
          if (!node || !node.isConnected || node.hidden || node.getAttribute('aria-hidden') === 'true') return false;
          const style = getComputedStyle(node);
          return style.display !== 'none' && style.visibility !== 'hidden' && node.getClientRects().length > 0;
        };
        const cards = cardNodes();
        state.cards = cards.filter(visible).length;
        state.matched = Boolean(expected) && cards.some(node => cardMatches(node, expected));
        state.hasMore = Array.from(document.querySelectorAll('.load-more, a[rel="next"]')).some(node =>
          visible(node) && !node.disabled && !/没有更多|已到底|全部加载|暂无更多/.test(String(node.textContent || '')));
        state.empty = Array.from(document.querySelectorAll('.feed-section .feed-empty[role="status"], .feed-section .empty-state[role="status"], .site-search .feed-empty[role="status"], .site-search .empty-state[role="status"]'))
          .some(node => visible(node) && /暂无|没有|未找到|无结果/.test(String(node.textContent || '')));
        const loading = Array.from(document.querySelectorAll('[aria-busy="true"], .loading-state, .feed-loading, .feed-initial-loading, .loading-spinner')).some(visible) ||
          Array.from(document.querySelectorAll('.load-more')).some(node => visible(node) && /加载中/.test(String(node.textContent || '')));
        state.ready = !loading && (state.cards > 0 || state.empty);
        return JSON.stringify(state);
      } catch (_) { return JSON.stringify(state); }
    })()`;
  }

  static actionScript(thumbnail: string, allowPrepare: boolean = true, allowSecondary: boolean = true): string {
    return `(() => {
      // qishui-original: download
      const inspection = JSON.parse(${OriginalSource.inspectScript(thumbnail)});
      if (!inspection.matched) return 'unmatched';
      const dialog = document.querySelector('dialog.detail-modal[open]');
      const ready = Array.from(dialog.querySelectorAll('.detail-save-options button')).find(node =>
        node.textContent.trim() === '下载文件' && !node.disabled && node.getClientRects().length) ||
        Array.from(dialog.querySelectorAll('.detail-actions button')).find(node =>
          node.textContent.trim() === '下载图片' && !node.disabled && node.getClientRects().length);
      if (ready) {
        // An already submitted (or possibly submitted) secondary action is never
        // repeated, even when its acknowledgement was lost.
        if (!${allowSecondary}) return 'waiting';
        ready.click(); return 'started';
      }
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

  private async evaluateWithin(control: OriginalBridge, script: string, timeoutMs: number): Promise<string> {
    let timer: number = -1;
    try {
      return await Promise.race<string>([control.evaluate(script), new Promise<string>((_resolve, reject) => {
        timer = setTimeout(() => reject(new Error('网页响应超时，请重试')), Math.max(1, timeoutMs));
      })]);
    } finally { if (timer !== -1) { clearTimeout(timer); } }
  }

  private decode(text: string): OriginalSourceResult {
    try {
      let value: string = text;
      if (value.startsWith('"')) { value = JSON.parse(value) as string; }
      const result = JSON.parse(value) as OriginalSourceResult;
      if (typeof result.matched !== 'boolean' || typeof result.url !== 'string') { return new OriginalSourceResult(); }
      if (typeof result.reason !== 'string') { result.reason = ''; }
      return result;
    } catch (_) { return new OriginalSourceResult(); }
  }

  // Read-only; never clicks. Used only to classify a failed lookup.
  private async readFeed(control: OriginalBridge, thumbnail: string): Promise<OriginalFeedState> {
    try {
      let text: string = await this.evaluate(control, OriginalSource.feedStateScript(thumbnail));
      if (text.startsWith('"')) { text = JSON.parse(text) as string; }
      const state = JSON.parse(text) as OriginalFeedState;
      if (typeof state.ready !== 'boolean' || typeof state.cards !== 'number') { return new OriginalFeedState(); }
      return state;
    } catch (_) { return new OriginalFeedState(); }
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
    if (result.url || result.matched) { return result; }
    // No match yet. A definitive miss requires the public feed to be fully
    // readable, to actually contain this card, and to have no further pages.
    // A card that exists but whose viewer is not ready stays 'preparing'.
    const feed = await this.readFeed(control, item.thumbnail);
    if (generation !== this.generation) { throw new Error('已取消原图查找'); }
    result.reason = feed.ready && !feed.matched && !feed.hasMore ? 'missing' : 'preparing';
    return result;
  }

  // Read-only background preparation started the moment a detail opens. It
  // never submits authorization and never pages the feed; it only re-reads the
  // already rendered public document for this one image and, if the card is
  // visible, opens its public preview. Bounded so an unusable item surfaces a
  // hint inside the 8 s failure budget while the native preview renders first.
  async prepare(control: OriginalBridge, item: Wallpaper, ticket: OriginalTicket): Promise<OriginalPreparation> {
    const result = new OriginalPreparation();
    result.itemKey = ticket.itemKey;
    result.seq = ticket.seq;
    result.doc = '';
    const generation = ++this.generation;
    const active = (): boolean => generation === this.generation;
    const finish = (reason: string): OriginalPreparation => {
      result.reason = reason;
      result.done = active();
      return result;
    };
    if (!OriginalSource.hasPublicIdentity(item)) {
      // No public image identity or no official page: exit without any website
      // action and never let a similarly titled card stand in for it.
      return finish('invalid');
    }
    // One hard deadline for the whole preparation. Every evaluation below is
    // bounded by the remaining time, so the failure hint surfaces well inside
    // the 8 s budget even when the bridge never answers.
    const deadline = Date.now() + OriginalSource.PREPARE_BUDGET_MS;
    const remaining = (): number => Math.max(1, deadline - Date.now());
    const guarded = async (script: string): Promise<string> => {
      return await this.evaluateWithin(control, script, Math.min(1500, remaining()));
    };
    try {
      const armed = await guarded(OriginalSource.armScript(ticket.itemKey, ticket.seq)).catch(() => '');
      if (!active()) { return finish('preparing'); }
      if (armed !== 'true') { return finish('preparing'); }
      let inspected = this.decode(await guarded(OriginalSource.inspectScript(item.thumbnail)));
      if (!active()) { return finish('preparing'); }
      if (inspected.matched) {
        result.matched = true;
        result.url = inspected.url;
        return finish(inspected.url ? '' : 'preparing');
      }
      if (Date.now() >= deadline) { return finish('preparing'); }
      await guarded(OriginalSource.closeCardGuardedScript(ticket.itemKey, ticket.seq)).catch(() => '');
      if (!active() || Date.now() >= deadline) { return finish('preparing'); }
      const opened = await guarded(
        OriginalSource.openGuardedScript(item.thumbnail, ticket.itemKey, ticket.seq)).catch(() => '') === 'true';
      if (!active()) { return finish('preparing'); }
      if (!opened) { return finish('preparing'); }
      while (active() && Date.now() < deadline) {
        inspected = this.decode(await guarded(OriginalSource.inspectScript(item.thumbnail)));
        if (!active()) { return finish('preparing'); }
        if (inspected.matched) {
          result.matched = true;
          result.url = inspected.url;
          return finish(inspected.url ? '' : 'preparing');
        }
        await this.pause();
      }
      return finish('preparing');
    } catch (_) {
      return finish('preparing');
    }
  }

  // One authorized download bound to the detail that was prepared. A read-only
  // preflight runs first; then at most one primary and one secondary control are
  // ever clicked on the same document. Any ambiguous evaluation result ends this
  // attempt and is never retried. Completion must later match the returned GUID.
  async authorizeDownload(control: OriginalBridge, item: Wallpaper,
    ticket: OriginalTicket, startWindowMs: number = 20000): Promise<DownloadBinding> {
    const binding = new DownloadBinding();
    const generation = ++this.generation;
    const before = control.downloadSnapshot ? control.downloadSnapshot() : new OriginalDownloadSnapshot();
    binding.serial = control.downloadSerial ? control.downloadSerial() : 0;
    binding.attempt = before.attempt;
    // Only a task registered *after* this baseline can be ours. An existing
    // delegate (even one with a GUID) belongs to somebody else's download.
    const knownTask = (): DownloadTaskRef | undefined => {
      if (!control.downloadTask) { return undefined; }
      const task = control.downloadTask(binding.attempt);
      return task && task.attempt > binding.attempt && task.guid.length > 0 ? task : undefined;
    };
    // Re-arm immediately before authorizing: the same item may have been prepared
    // on an earlier document (e.g. a fallback lookup navigated), and the guard
    // must bind to the document that is actually on screen now.
    await this.evaluate(control, OriginalSource.armScript(ticket.itemKey, ticket.seq)).catch(() => '');
    const deadline = Date.now() + startWindowMs;
    let primaryCommitted: boolean = false;
    let secondaryCommitted: boolean = false;
    while (generation === this.generation && Date.now() < deadline) {
      const task = knownTask();
      if (task) { binding.guid = task.guid; break; }
      const raw = await this.evaluate(control,
        OriginalSource.dialogStateScript(item.thumbnail, ticket.itemKey, ticket.seq)).catch(() => '');
      if (generation !== this.generation || Date.now() >= deadline) { break; }
      const state = this.decodeDialogState(raw);
      if (state.matched === false) {
        // The armed detail is gone or shows another image: stale detail, never reuse.
        break;
      }
      if ((state.secondary && !secondaryCommitted) || (state.primary && !primaryCommitted)) {
        const allowPrepare = state.primary && !state.secondary;
        // Commit before evaluating: a timeout may already have clicked.
        if (allowPrepare) { primaryCommitted = true; } else { secondaryCommitted = true; }
        let value: string = '';
        try {
          value = (await this.evaluate(control, OriginalSource.actionGuardedScript(item.thumbnail,
            ticket.itemKey, ticket.seq, allowPrepare))).replace(/^"|"$/g, '');
        } catch (_) {
          // Ambiguous result: the click may have happened. Do not retry anything.
          break;
        }
        if (generation !== this.generation) { break; }
        if (value === 'changed' || value === 'unmatched') { break; }
        if (value === 'started') { secondaryCommitted = true; }
        // 'preparing' / 'action' / 'waiting' are definitive no-click states; the
        // next read-only preflight decides whether another control is present.
      } else if (!state.secondary && !state.primary) {
        await this.pause();
      } else {
        // Both controls were already submitted once; never repeat them.
        if (!knownTask()) { await this.pause(); continue; }
        break;
      }
    }
    if (generation !== this.generation) { return binding; }
    // A short bounded observation learns the delegate GUID of this click.
    const observeUntil = Date.now() + 4000;
    while (Date.now() < observeUntil) {
      const task = knownTask();
      if (task) { binding.guid = task.guid; break; }
      if (control.downloadSerial && control.downloadSerial() > binding.serial) {
        binding.serial = control.downloadSerial();
        break;
      }
      await this.pause();
    }
    binding.started = binding.guid.length > 0 ||
      (control.downloadSerial ? control.downloadSerial() > binding.serial : false);
    return binding;
  }

  // Observe only the delegate task this flow authorized. A completion whose GUID
  // does not match is someone else's download and is never reported as ours.
  async waitBoundDownload(control: OriginalBridge, binding: DownloadBinding,
    cancel: () => boolean = () => false,
    onProgress: (snapshot: OriginalDownloadSnapshot) => void = () => {}): Promise<OriginalDownloadSnapshot> {
    const generation = this.generation;
    const deadline = Date.now() + 180000;
    const startDeadline = Date.now() + 15000;
    let observed = new OriginalDownloadSnapshot();
    let seen = false;
    const failed = (message: string): OriginalDownloadSnapshot => {
      const result = new OriginalDownloadSnapshot();
      result.state = 'failed';
      result.attempt = observed.attempt;
      result.serial = binding.serial;
      result.guid = binding.guid;
      result.failure = message;
      return result;
    };
    if (!control.downloadSnapshot) { return failed('下载状态不可用，请打开官网处理'); }
    if (binding.guid.length === 0) {
      // Without a GUID the ArkWeb delegate cannot prove ownership. Stay
      // conservative instead of reporting a same-file completion.
      return failed('无法确认下载归属，请打开官网查看下载列表');
    }
    while (Date.now() < deadline) {
      if (generation !== this.generation || cancel()) { return failed('已取消下载等待'); }
      const snapshot = control.downloadSnapshot();
      if (snapshot.guid !== binding.guid) {
        // Never adopt a concurrent or older task, even with the same file name.
        if (!seen && Date.now() > startDeadline) { return failed('下载超时：尚未开始，请打开官网检查登录、额度或授权提示'); }
        await this.pause();
        continue;
      }
      seen = true;
      observed = snapshot;
      onProgress(observed);
      if (observed.state === 'completed' || observed.state === 'failed') {
        if (observed.state === 'completed' && !(observed.path.length > 0)) {
          return failed('下载文件不完整，请打开官网查看');
        }
        return observed;
      }
      await this.pause();
    }
    return failed('下载等待超时，请在下载页查看或打开官网处理');
  }

  private decodeDialogState(text: string): OriginalDialogState {
    try {
      let value: string = text;
      if (value.startsWith('"')) { value = JSON.parse(value) as string; }
      const state = JSON.parse(value) as OriginalDialogState;
      if (typeof state.matched !== 'boolean') { return new OriginalDialogState(); }
      if (typeof state.url !== 'string') { state.url = ''; }
      if (typeof state.secondary !== 'boolean') { state.secondary = false; }
      if (typeof state.primary !== 'boolean') { state.primary = false; }
      return state;
    } catch (_) { return new OriginalDialogState(); }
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

  // Legacy observer kept for compatibility only. Neither Home nor the video
// preview call it anymore: they bind completion with waitBoundDownload so a
// same-name task can never be adopted. It never clicks or retries the website.
  async waitDownload(control: OriginalBridge, baselineSerial: number,
    cancel: () => boolean = () => false,
    onProgress: (snapshot: OriginalDownloadSnapshot) => void = () => {},
    baselineAttempt: number = -1): Promise<OriginalDownloadSnapshot> {
    const generation = this.generation;
    // Bounded overall wait plus an earlier "never started" window so a stuck
    // discover-page download exits instead of appearing to hang forever. The
    // total stays at 3 minutes for legitimate long single-file downloads.
    const deadline = Date.now() + 180000;
    const startDeadline = Date.now() + 15000;
    let observed = new OriginalDownloadSnapshot();
    let attempt: number = 0;
    let started: boolean = false;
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
        started = true;
        if (attempt > 0 && observed.attempt !== attempt) { return failed('下载任务已变化，请在下载页查看'); }
        attempt = observed.attempt;
        onProgress(observed);
        if (observed.state === 'completed' || observed.state === 'failed') { return observed; }
      } else if (!started && Date.now() > startDeadline) {
        // Nothing registered within the start window: bound the "一直等待" state.
        return failed('下载超时：尚未开始，请打开官网检查登录、额度或授权提示');
      }
      await this.pause();
    }
    return failed('下载等待超时，请在下载页查看或打开官网处理');
  }

  async requestWebsiteDownload(control: OriginalBridge, item: Wallpaper,
    startDeadlineMs: number = 90000): Promise<boolean> {
    const generation = this.generation;
    // One authorization action; the caller then bounds the completion wait.
    // The start window is caller-selectable so the discover path can give up
    // early instead of leaving "正在准备下载文件" on screen indefinitely.
    const deadline = Date.now() + startDeadlineMs;
    const initialSerial = control.downloadSerial ? control.downloadSerial() : 0;
    const initialAttempt = control.downloadSnapshot ? control.downloadSnapshot().attempt : -1;
    // Tracks whether a quota-bearing primary click has happened, or may have
    // happened on an ambiguous evaluation. Once committed the primary is never
    // submitted again; only a definitive no-click result can clear it.
    let primaryCommitted: boolean = false;
    let secondaryCommitted: boolean = false;
    while (generation === this.generation && Date.now() < deadline) {
      if (control.downloadSnapshot) {
        const snapshot = control.downloadSnapshot();
        if (snapshot.attempt > initialAttempt && snapshot.state === 'failed') { return false; }
      }
      if (control.downloadSerial && control.downloadSerial() > initialSerial) { return true; }
      const allowPrepare = !primaryCommitted;
      const allowSecondary = !secondaryCommitted;
      // Evaluation may time out after the page already clicked a control. Commit
      // the attempt before evaluating so nothing is ever clicked twice.
      if (allowPrepare) { primaryCommitted = true; }
      if (allowSecondary) { secondaryCommitted = true; }
      let value: string = '';
      let ambiguous: boolean = false;
      try {
        value = (await this.evaluate(control,
          OriginalSource.actionScript(item.thumbnail, allowPrepare, allowSecondary))).replace(/^"|"$/g, '');
      } catch (_) {
        // An unknown result is not proof of a download, and it may already have
        // clicked. Keep both guards committed: observe the delegate only.
        ambiguous = true;
      }
      if (generation !== this.generation || Date.now() >= deadline) { return false; }
      if (ambiguous) { await this.pause(); continue; }
      if (value === 'unmatched') { return false; }
      if (value === 'started' || (control.downloadSerial && control.downloadSerial() > initialSerial)) { return true; }
      // These are definitive no-click results, so a control that was not clicked
      // may still be used once a later preflight shows it ready.
      if (value === 'action' || value === 'waiting' || value === 'preparing') {
        secondaryCommitted = false;
        if (value === 'action') { primaryCommitted = false; }
      }
      await this.pause();
    }
    // Preparing alone does not confirm a download. Completion remains the
    // delegate's responsibility after an observed start or secondary action.
    return false;
  }
}
