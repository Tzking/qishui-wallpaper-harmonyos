// Read public rendered content only; channel preparation clicks the public tab.
// Bridge-owned DOM attributes track a pending channel without reading site internals.
// Cards without a public detail URL retain their actual source page. The native UI
// opens the matching card in the same live Web session instead of inventing routes.
export class SiteCatalog {
  static isHomeUrl(url: string): boolean {
    return /^https:\/\/qishuibizhi\.com\/(?:[?#].*)?$/.test(url);
  }

  static extractionScript(expectedCategory?: string): string {
    return `(() => {
      const expected = ${JSON.stringify(expectedCategory || '')};
      const rejected = () => JSON.stringify({ items: [], hasMore: false, matched: false, loading: false, empty: false });
      const page = new URL(location.href);
      if (page.origin !== 'https://qishuibizhi.com' || page.username || page.password) return rejected();
      if (expected && page.pathname !== '/') return rejected();
      const clean = value => String(value || '').replace(/\\s+/g, ' ').trim();
      const visible = node => {
        if (!node || !node.isConnected || node.hidden || node.getAttribute('aria-hidden') === 'true') return false;
        const style = getComputedStyle(node);
        return style.display !== 'none' && style.visibility !== 'hidden' && node.getClientRects().length > 0;
      };
      const publicImage = value => {
        try {
          const url = new URL(value, location.href);
          if (url.protocol !== 'https:' || /(?:download|ticket|token|signature|credential)/i.test(url.pathname + url.search)) return '';
          return url.href;
        } catch (_) { return ''; }
      };
      const publicLink = anchor => {
        if (!anchor) return '';
        try {
          const url = new URL(anchor.getAttribute('href') || '', location.href);
          if (url.protocol !== 'https:' || url.hostname !== 'qishuibizhi.com') return '';
          if (/\\/(?:api|account|favorites|download|search|tools|privacy|userProtocol|disclaimer)(?:\\/|$)/i.test(url.pathname)) return '';
          if (/(?:ticket|token|signature|credential)/i.test(url.search)) return '';
          if (url.href === location.href || url.pathname === '/' && !url.search) return '';
          return url.href;
        } catch (_) { return ''; }
      };
      const hash = value => {
        let n = 2166136261;
        for (let i = 0; i < value.length; i++) n = Math.imul(n ^ value.charCodeAt(i), 16777619);
        return (n >>> 0).toString(16);
      };
      const selected = document.querySelector('.home-tabs button[role="tab"][aria-selected="true"], .gallery-tabs [aria-selected="true"], .gallery-tabs .active, .home-tabs .active, .gallery-tabs button.active');
      const defaultCategory = clean(selected && selected.textContent);
      if (expected && (!selected || !visible(selected) || defaultCategory !== expected)) return rejected();
      const loading = expected && Array.from(document.querySelectorAll('.feed-section[aria-busy="true"], .feed-grid[aria-busy="true"], .feed-initial-loading[aria-busy="true"], .load-more[aria-busy="true"]')).some(visible);
      let cards = Array.from(document.querySelectorAll('.wallpaper-card'));
      if (!cards.length) cards = Array.from(document.querySelectorAll('.wallpaper-grid img, .feed-grid img, .feed-masonry img')).map(img => img.closest('article, a[href], [role="listitem"]') || img.parentElement);
      const items = [];
      const seen = new Set();
      for (const card of cards.slice(-300)) {
        if (!visible(card)) continue;
        const image = card.matches('img') ? card : card.querySelector('img');
        if (!image || !visible(image)) continue;
        const thumbnail = publicImage(image.currentSrc || image.getAttribute('src'));
        if (!thumbnail || /(?:^|\\/)logo\\.[a-z]+(?:$|\\?)/i.test(thumbnail)) continue;
        // The rendered resolution is the wallpaper's size; naturalWidth is only
        // the CDN thumbnail size and may still be zero while an image is loading.
        const resolution = card.querySelector('.resolution');
        const dimensions = clean(resolution ? resolution.textContent : card.textContent).match(/(\\d{2,6})\\s*[×xX*]\\s*(\\d{2,6})/);
        const width = dimensions ? Number(dimensions[1]) : Number(image.naturalWidth || image.getAttribute('width') || 0);
        const height = dimensions ? Number(dimensions[2]) : Number(image.naturalHeight || image.getAttribute('height') || 0);
        if (width > 0 && height > 0 && width < 100 && height < 100) continue;
        const anchor = card.matches('a[href]') ? card : card.querySelector('a[href]') || image.closest('a[href]');
        const detailUrl = publicLink(anchor);
        const url = detailUrl || location.origin + location.pathname + location.search;
        const caption = card.querySelector('.card-caption, figcaption, h2, h3, [class*="title"]');
        const title = clean(image.getAttribute('alt') || caption && caption.textContent || card.getAttribute('aria-label') || card.getAttribute('title'));
        const key = detailUrl || thumbnail;
        if (seen.has(key)) continue;
        seen.add(key);
        items.push({ id: clean(card.getAttribute('data-id') || card.getAttribute('data-resource-id')) || 'dom-' + hash(key), title, thumbnail, url, category: defaultCategory, width: Number.isFinite(width) ? width : 0, height: Number.isFinite(height) ? height : 0 });
        if (items.length >= 300) break;
      }
      const more = Array.from(document.querySelectorAll('.load-more, button, a[rel="next"]')).find(node => visible(node) && (node.matches('.load-more, a[rel="next"]') || /加载更多|下一页|更多壁纸/.test(clean(node.textContent))) && !node.disabled && node.getAttribute('aria-disabled') !== 'true' && !/没有更多|已到底|全部加载|暂无更多/.test(clean(node.textContent)));
      if (!expected) return JSON.stringify({ items, hasMore: Boolean(more) });
      const emptyNode = Array.from(document.querySelectorAll('.feed-section .feed-empty[role="status"], .feed-section .empty-state[role="status"]')).some(node => visible(node) && /暂无|没有|未找到/.test(clean(node.textContent)));
      const root = document.documentElement;
      const fingerprint = Array.from(document.querySelectorAll('.wallpaper-card img')).map(image => image.currentSrc || image.getAttribute('src') || '').join('|');
      const pending = root && root.getAttribute('data-qishui-pending-category') === expected;
      const unchanged = pending && root.getAttribute('data-qishui-before-cards') === fingerprint;
      const waiting = Boolean(loading || (unchanged && !emptyNode));
      if (pending && !waiting && (items.length > 0 || emptyNode)) {
        root.removeAttribute('data-qishui-pending-category');
        root.removeAttribute('data-qishui-before-cards');
      }
      return JSON.stringify({ items: waiting ? [] : items, hasMore: Boolean(more), matched: true, loading: waiting, empty: !waiting && emptyNode && !cards.some(visible) && items.length === 0 });
    })()`;
  }

  // Trigger the same public tab that a visitor can click; no internal routing API.
  static categoryScript(name: string): string {
    if (name !== '手机壁纸' && name !== '电脑壁纸' && name !== '头像') {
      return 'false';
    }
    return `(() => {
      const page = new URL(location.href);
      if (page.origin !== 'https://qishuibizhi.com' || page.username || page.password || page.pathname !== '/') return false;
      const name = ${JSON.stringify(name)};
      const button = Array.from(document.querySelectorAll('.home-tabs button[role="tab"]')).find(node => node.textContent.trim() === name);
      if (!button || button.disabled || button.getAttribute('aria-disabled') === 'true' || !button.isConnected || button.hidden || button.getAttribute('aria-hidden') === 'true' || button.getClientRects().length === 0 || getComputedStyle(button).display === 'none' || getComputedStyle(button).visibility === 'hidden') return false;
      if (button.getAttribute('aria-selected') === 'true') return true;
      // Public DOM markers belong only to this bridge. Keep old cards out of the
      // new channel until their rendered image fingerprint changes or explicit empty appears.
      const root = document.documentElement;
      if (root) {
        root.setAttribute('data-qishui-pending-category', name);
        root.setAttribute('data-qishui-before-cards', Array.from(document.querySelectorAll('.wallpaper-card img')).map(image => image.currentSrc || image.getAttribute('src') || '').join('|'));
      }
      button.click();
      return true;
    })()`;
  }

  // Open a public card's normal preview in the same live session.
  static openCardScript(thumbnail: string): string {
    return `(() => {
      const page = new URL(location.href);
      if (page.origin !== 'https://qishuibizhi.com' || page.username || page.password) return false;
      const target = ${JSON.stringify(thumbnail)};
      const image = Array.from(document.querySelectorAll('.wallpaper-card img, .wallpaper-grid img, .feed-grid img, .feed-masonry img'))
        .find(node => (node.currentSrc || node.src) === target);
      if (!image) return false;
      const card = image.closest('.wallpaper-card');
      const button = image.closest('.card-image-button, button, a') || (card && card.querySelector('.card-image-button, button, a'));
      if (!button) return false;
      button.click();
      return true;
    })()`;
  }

  static closeCardScript(): string {
    return `(() => {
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

  // The site observes its public bottom sentinel through normal document scrolling.
  static loadMoreScript(): string {
    return `(() => {
      const page = new URL(location.href);
      if (page.origin !== 'https://qishuibizhi.com' || page.username || page.password) return false;
      const root = document.scrollingElement;
      if (!root) return false;
      root.scrollTop = root.scrollHeight;
      return true;
    })()`;
  }
}
