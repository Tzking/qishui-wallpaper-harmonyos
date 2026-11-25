import { SiteCatalog } from './SiteCatalog';

// Search reads only the official page's public URL and rendered DOM.
export class SiteSearch {
  static normalize(value: string): string {
    const cleaned = value.replace(/\s+/g, ' ').trim();
    let result = '';
    let count = 0;
    for (let index = 0; index < cleaned.length && count < 100; index++) {
      const code = cleaned.charCodeAt(index);
      if (code >= 0xD800 && code <= 0xDBFF) {
        const next = index + 1 < cleaned.length ? cleaned.charCodeAt(index + 1) : 0;
        if (next >= 0xDC00 && next <= 0xDFFF) {
          result += cleaned.substring(index, index + 2);
          index++;
        } else {
          result += '\uFFFD';
        }
      } else if (code >= 0xDC00 && code <= 0xDFFF) {
        result += '\uFFFD';
      } else {
        result += cleaned.charAt(index);
      }
      count++;
    }
    return result.trim();
  }

  static url(query: string): string {
    return 'https://qishuibizhi.com/search?word=' + encodeURIComponent(SiteSearch.normalize(query));
  }

  // Select the site's full image feed through its visible public search tab.
  static prepareScript(query: string): string {
    return `(() => {
      try {
        const url = new URL(location.href);
        const expected = ${JSON.stringify(SiteSearch.normalize(query))};
        if (url.origin !== 'https://qishuibizhi.com' || url.username || url.password || url.pathname !== '/search' || url.searchParams.getAll('word').length !== 1 || url.searchParams.get('word') !== expected) return false;
        const tab = Array.from(document.querySelectorAll('.source-tabs button[role="tab"]')).find(node => (node.textContent || '').trim() === '图片' && node.isConnected && !node.hidden && node.getAttribute('aria-hidden') !== 'true' && node.getClientRects().length > 0 && getComputedStyle(node).display !== 'none' && getComputedStyle(node).visibility !== 'hidden');
        if (!tab || tab.disabled || tab.getAttribute('aria-disabled') === 'true') return false;
        if (tab.getAttribute('aria-selected') !== 'true') tab.click();
        return true;
      } catch (_) { return false; }
    })()`;
  }

  static extractionScript(query: string): string {
    return `(() => {
      const rejected = () => JSON.stringify({ items: [], hasMore: false, matched: false, empty: false, loading: false });
      try {
        const url = new URL(location.href);
        const expected = ${JSON.stringify(SiteSearch.normalize(query))};
        if (url.origin !== 'https://qishuibizhi.com' || url.username || url.password || url.pathname !== '/search' || url.searchParams.getAll('word').length !== 1 || url.searchParams.get('word') !== expected) return rejected();
        const visible = node => {
          if (!node || !node.isConnected || node.hidden || node.getAttribute('aria-hidden') === 'true') return false;
          const style = getComputedStyle(node);
          return style.display !== 'none' && style.visibility !== 'hidden' && node.getClientRects().length > 0;
        };
        const imageTab = Array.from(document.querySelectorAll('.source-tabs button[role="tab"]')).find(node => visible(node) && (node.textContent || '').trim() === '图片');
        if (expected && imageTab && imageTab.getAttribute('aria-selected') !== 'true') return JSON.stringify({ items: [], hasMore: false, matched: true, empty: false, loading: true });
        const catalog = JSON.parse(${SiteCatalog.extractionScript()});
        const loading = Array.from(document.querySelectorAll('.search-all-results[aria-busy="true"], .feed-grid[aria-busy="true"], .feed-initial-loading[aria-busy="true"], .load-more[aria-busy="true"]')).some(visible);
        // The initial SSR feed-empty can precede hydration. The caller also waits
        // through a grace period before presenting a definitive empty result.
        const emptyNode = Array.from(document.querySelectorAll('.site-search .feed-empty[role="status"], .site-search .empty-state[role="status"]')).some(node => visible(node) && (expected ? /暂无搜索结果/.test(node.textContent || '') : /你想找什么样的壁纸/.test(node.textContent || '')));
        const hasCards = Array.from(document.querySelectorAll('.wallpaper-card')).some(visible);
        return JSON.stringify({ items: catalog.items, hasMore: catalog.hasMore, matched: true, empty: !loading && !hasCards && catalog.items.length === 0 && emptyNode, loading });
      } catch (_) { return rejected(); }
    })()`;
  }
}
