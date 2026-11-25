// Node 24: node tools/test-search.mjs. Execute actual ArkTS and generated browser JS.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
import vm from 'node:vm';

const sources = ['SiteCatalog', 'SiteSearch'].map(name => readFileSync(new URL(`../entry/src/main/ets/services/${name}.ets`, import.meta.url), 'utf8'));
const source = sources.join('\n').replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+(?=class\b)/g, '');
const js = stripTypeScriptTypes(source, { mode: 'transform', sourceUrl: 'qishui-search.ts' });
const { SiteSearch, SiteCatalog } = new Function(`${js}\nreturn { SiteSearch, SiteCatalog };`)();
const origin = 'https://qishuibizhi.com';
const emptySelector = '.site-search .feed-empty[role="status"], .site-search .empty-state[role="status"]';
const loadingSelector = '.search-all-results[aria-busy="true"], .feed-grid[aria-busy="true"], .feed-initial-loading[aria-busy="true"], .load-more[aria-busy="true"]';
function node(textContent = '', attributes = {}, shown = true) {
  return { textContent, isConnected: true, hidden: false, shown,
    getAttribute: key => attributes[key] ?? null,
    getClientRects: () => shown ? [{}] : [],
    matches: () => false, querySelector: () => null };
}
function card(id = 'one', { image = true, shown = true } = {}) {
  const c = node('1080 × 1920', { 'data-id': id }, shown);
  const img = node('', { src: `https://images.example/${id}.jpg`, alt: '风景🌄', width: '1080', height: '1920' }, shown);
  img.currentSrc = '';
  img.naturalWidth = 0;
  img.naturalHeight = 0;
  img.closest = () => null;
  c.querySelector = selector => selector === 'img' ? image ? img : null : selector === '.resolution' ? node('1080 × 1920') : null;
  return c;
}
function fixture({ href = SiteSearch.url('风景'), cards = [], empties = [], loading = [], more = [], tabs = [], fail = false } = {}) {
  const document = {
    querySelector: () => null,
    querySelectorAll: selector => {
      if (fail) throw new Error('DOM unavailable');
      if (selector === '.source-tabs button[role="tab"]') return tabs;
      if (selector === '.wallpaper-card') return cards;
      if (selector === emptySelector) return empties;
      if (selector === loadingSelector) return loading;
      if (selector === '.load-more, button, a[rel="next"]') return more;
      if (selector === '.wallpaper-grid img, .feed-grid img, .feed-masonry img') return [];
      throw new Error(`Unexpected selector ${selector}`);
    }
  };
  for (const property of ['cookie', 'localStorage', 'sessionStorage']) Object.defineProperty(document, property, { get() { throw new Error(`Sensitive read: ${property}`); } });
  const context = { document, location: new URL(href), URL, getComputedStyle: n => ({ display: n.shown ? 'block' : 'none', visibility: 'visible' }) };
  for (const property of ['localStorage', 'sessionStorage', '__react']) Object.defineProperty(context, property, { get() { throw new Error(`Sensitive read: ${property}`); } });
  return context;
}
const run = (query = '风景', options = {}) => JSON.parse(vm.runInNewContext(SiteSearch.extractionScript(query), fixture(options), { timeout: 1000 }));
const rejected = { items: [], hasMore: false, matched: false, empty: false, loading: false };

test('normalization merges Unicode whitespace, preserves CJK/emoji and counts code points', () => {
  assert.equal(SiteSearch.normalize(' \t 风景\n\u3000🌄  壁纸  '), '风景 🌄 壁纸');
  assert.equal(SiteSearch.normalize(' \n\u3000'), '');
  assert.equal(SiteSearch.normalize('景'.repeat(99) + '🌄末'), '景'.repeat(99) + '🌄');
  assert.equal(SiteSearch.normalize('🌄'.repeat(101)), '🌄'.repeat(100));
  const boundary = SiteSearch.normalize('景'.repeat(99) + ' 末');
  assert.equal(boundary, '景'.repeat(99));
  assert.equal(SiteSearch.normalize(boundary), boundary);
  assert.equal(Array.from(SiteSearch.normalize('🌄'.repeat(101))).length, 100);
  assert.equal(SiteSearch.normalize('\uD800风景\uDC00'), '\uFFFD风景\uFFFD');
  assert.doesNotThrow(() => SiteSearch.url('\uD800'));
});

test('public word route encodes punctuation without adding parameters or fragments', () => {
  const query = '风景 🌄 &word=evil#?"` ${globalThis.pwned=1}';
  const url = new URL(SiteSearch.url(query));
  assert.equal(url.origin, origin);
  assert.equal(url.pathname, '/search');
  assert.equal(url.searchParams.get('word'), SiteSearch.normalize(query));
  assert.equal(url.searchParams.size, 1);
  assert.equal(url.hash, '');
  assert.equal(run(query, { href: url.href }).matched, true);
  assert.equal(SiteSearch.url(''), `${origin}/search?word=`);
});

test('official URL must have exact search route, no credentials, one matching word', () => {
  for (const href of [
    `http://qishuibizhi.com/search?word=风景`, 'https://evil.example/search?word=风景',
    'https://qishuibizhi.com.evil.example/search?word=风景', `${origin}:8443/search?word=风景`,
    'https://name@qishuibizhi.com/search?word=风景', 'https://name:secret@qishuibizhi.com/search?word=风景',
    `${origin}/?word=风景`, `${origin}/search/image?word=风景`, `${origin}/search/?word=风景`,
    `${origin}/search?word=其他`, `${origin}/search`, `${origin}/search?word=风景&word=风景`,
    `${origin}/search?word=%20风景%20`
  ]) assert.deepEqual(run('风景', { href, cards: [card()] }), rejected, href);
  assert.equal(run(' 风景 ', { href: SiteSearch.url('风景') }).matched, true);
  assert.equal(run('风景', { href: 'https://qishuibizhi.com:443/search?word=风景' }).matched, true);
});

test('quoted and line-separated queries execute as inert data', () => {
  for (const query of ['";globalThis.pwned=1;//', '` ${globalThis.pwned=1}', '</script>风景🌄', 'a\u2028b\u2029c', "'\\\n风景"]) {
    const context = fixture({ href: SiteSearch.url(query) });
    const result = JSON.parse(vm.runInNewContext(SiteSearch.extractionScript(query), context));
    assert.equal(result.matched, true);
    assert.equal(context.pwned, undefined);
  }
});

test('empty requires exact public empty DOM and no visible loading or cards', () => {
  assert.deepEqual(run(), { items: [], hasMore: false, matched: true, empty: false, loading: false });
  assert.equal(run('风景', { empties: [node('暂无搜索结果')] }).empty, true);
  assert.equal(run('风景', { empties: [node('暂无搜索结果', {}, false)] }).empty, false);
  assert.equal(run('风景', { empties: [node('来源暂时无法提供结果')] }).empty, false);
  assert.equal(run('', { href: SiteSearch.url(''), empties: [node('你想找什么样的壁纸？')] }).empty, true);
  assert.equal(run('风景', { empties: [node('你想找什么样的壁纸？')] }).empty, false);
  assert.equal(run('风景', { empties: [node('暂无搜索结果')], cards: [card('placeholder', { image: false })] }).empty, false);
});

test('public busy loading suppresses empty while hidden busy nodes do not', () => {
  const options = { empties: [node('暂无搜索结果')], loading: [node('正在加载内容')] };
  assert.equal(run('风景', options).loading, true);
  assert.equal(run('风景', options).empty, false);
  assert.equal(run('风景', { ...options, loading: [node('正在加载内容', {}, false)] }).empty, true);
});

test('results retain actual SiteCatalog payload, empty categories, dedup and pagination', () => {
  const more = node('继续向下浏览');
  more.matches = selector => selector === '.load-more, a[rel="next"]';
  const options = { cards: [card(), card(), card('two')], more: [more], empties: [node('暂无搜索结果')] };
  const result = run('风景', options);
  const catalog = JSON.parse(vm.runInNewContext(SiteCatalog.extractionScript(), fixture(options)));
  assert.deepEqual(result.items, catalog.items);
  assert.equal(result.items.length, 2);
  assert.equal(result.items[0].category, '');
  assert.equal(result.items[0].url, SiteSearch.url('风景'));
  assert.equal(result.items[0].title, '风景🌄');
  assert.equal(result.hasMore, true);
  assert.equal(result.empty, false);
  more.textContent = '没有更多';
  assert.equal(run('风景', options).hasMore, false);
  more.textContent = '继续向下浏览'; more.disabled = true;
  assert.equal(run('风景', options).hasMore, false);
  assert.equal(run('风景', { cards: [card()] }).hasMore, false);
});

test('public image preparation clicks once and pending tab never exposes aggregate preview', () => {
  const attributes = { 'aria-selected': 'false' };
  const tab = node('图片', attributes);
  let clicks = 0;
  tab.click = () => { clicks++; };
  const options = { tabs: [tab], cards: [card()] };
  assert.deepEqual(run('风景', options), { items: [], hasMore: false, matched: true, empty: false, loading: true });
  const prepare = (opts = options) => vm.runInNewContext(SiteSearch.prepareScript('风景'), fixture(opts));
  assert.equal(prepare(), true);
  assert.equal(clicks, 1);
  // React has not yet updated selection: still no aggregate cards.
  assert.equal(run('风景', options).loading, true);
  attributes['aria-selected'] = 'true';
  assert.equal(prepare(), true);
  assert.equal(clicks, 1);
  assert.equal(run('风景', options).items.length, 1);
  assert.equal(prepare({ ...options, href: SiteSearch.url('其他') }), false);
  assert.equal(prepare({ tabs: [] }), false);
  tab.hidden = true;
  assert.equal(prepare(), false);
  assert.equal(clicks, 1);
});

test('DOM failures stay unmatched and generated extraction has no internal or credential reads', () => {
  assert.deepEqual(run('风景', { fail: true }), rejected);
  assert.doesNotMatch(SiteSearch.extractionScript('风景'), /document\.cookie|localStorage|sessionStorage|__react|fiber|\bfetch\s*\(|XMLHttpRequest|\.click\(/i);
});
