// Execute actual Home ArkTS methods; WebView scripts, ArkUI, storage and timers are explicit boundaries.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/components/Home.ets', import.meta.url), 'utf8');
function method(name) {
  const match = new RegExp(`^  (?:private )?(?:async )?${name}\\(`, 'm').exec(source);
  assert.ok(match, `Actual Home method ${name} exists`);
  const opening = source.indexOf('{', match.index);
  let end = opening + 1, depth = 1;
  for (; depth && end < source.length; end++) {
    if (source[end] === '{') depth++;
    if (source[end] === '}') depth--;
  }
  assert.equal(depth, 0);
  return source.slice(match.index, end);
}
const methods = ['catalogUrl', 'isCatalogRoute', 'handleNavTap', 'setDiscoveryExpanded', 'observeDiscoveryScroll', 'queueCollect', 'evaluateCatalog', 'navigateCatalog', 'onServiceLoaded',
  'resetCatalog', 'submitSearch', 'clearSearch', 'chooseCategory', 'collect', 'refreshCatalog',
  'loadMore', 'isFavorites', 'catalogKey', 'discoveryItems', 'favoriteItems', 'resumeDataset', 'visibleItems', 'selectTab', 'onBackPress', 'closePortal', 'openOriginal', 'openDetail', 'closeDetail', 'reusablePreparation', 'startDetailPreflight', 'rememberOriginal', 'favorite', 'updateVisibleData', 'updateFavoritesData', 'refreshAccount', 'receiveAccount', 'onForegroundChanged', 'previewDownload'];
const sessionSource = readFileSync(new URL('../entry/src/main/ets/models/CatalogSession.ets', import.meta.url), 'utf8').replace(/^import .*;$/gm, '').replace(/export class/g, 'class');
const CatalogSession = new Function(`${stripTypeScriptTypes(`class Wallpaper {} ${sessionSource}`, {mode:'transform'})}; return CatalogSession;`)();
const browseSource = readFileSync(new URL('../entry/src/main/ets/models/BrowseHeader.ets', import.meta.url), 'utf8').replace(/export /g, '');
const originalSource = stripTypeScriptTypes(readFileSync(new URL('../entry/src/main/ets/services/OriginalSource.ets', import.meta.url), 'utf8')
  .replace(/^import .*;\r?\n/gm, '').replace(/export (class|interface)/g, '$1'), { mode: 'transform' });
const originalTypes = new Function('SiteCatalog', 'SiteSearch', `${originalSource}; return {OriginalSource, OriginalTarget, OriginalTicket, OriginalPreparation, DownloadBinding, OriginalDownloadSnapshot};`)({}, {});
const js = stripTypeScriptTypes(`${browseSource}\nclass HomeHarness {
  discoveryScroll = new BrowseHeaderScroll(); discoveryExpanded = true;
  getUIContext() { return { animateTo: (_options, update) => update() }; }
  ${methods.map(method).join('\n')} }`, { mode: 'transform' });
// Service scripts have their own DOM tests. Here a bridge labels script requests and supplies page responses.
const SiteSearch = {
  normalize: value => value.trim(),
  url: value => `https://qishuibizhi.com/search?word=${encodeURIComponent(value)}`,
  prepareScript: value => `search:prepare:${value}`,
  extractionScript: value => `search:extract:${value}`
};
const SiteCatalog = {
  isHomeUrl: value => /^https:\/\/qishuibizhi\.com\/(?:[?#].*)?$/.test(value),
  categoryScript: value => `catalog:category:${value}`,
  extractionScript: () => 'catalog:extract',
  loadMoreScript: () => 'catalog:more',
  closeCardScript: () => 'catalog:close-card'
};
const flush = async () => { for (let i = 0; i < 30; i++) await Promise.resolve(); };
function deferred() { let resolve, reject; const promise = new Promise((yes, no) => { resolve = yes; reject = no; }); return { promise, resolve, reject }; }
function wallpaper(id, values = {}) {
  return { id, title: `Wallpaper ${id}`, category: '手机壁纸', width: 1080, height: 1920,
    thumbnail: `https://images.example.test/${id}.jpg`, url: 'https://qishuibizhi.com/', ...values };
}
const payload = (items = [], values = {}) => JSON.stringify({ items, matched: true, loading: false, empty: false, hasMore: true, ...values });
function harness(options = {}) {
  let now = 1000, next = 0;
  const timers = new Map(), cleared = [], scripts = [], routes = [], cached = [];
  const setTimer = (fn, delay) => { const id = ++next; timers.set(id, { fn, delay, at: now + delay }); return id; };
  const clearTimer = id => { cleared.push(id); timers.delete(id); };
  const store = { saveCachedWallpapers: async (_context, items) => { cached.push(items.map(item => ({ ...item }))); },
    saveFavorites: async () => {} };
const Home = new Function('SiteSearch', 'SiteCatalog', 'PreferencesStore', 'OriginalFileDownload', 'setTimeout', 'clearTimeout', 'Date', 'Edge', 'ScrollSource', 'Curve', 'OriginalSource', 'OriginalTarget', 'OriginalTicket', 'OriginalPreparation', 'DownloadBinding', `${js}; return HomeHarness;`)(
    SiteSearch, SiteCatalog, store, options.downloader || { save: async () => {} }, setTimer, clearTimer, { now: () => now }, { Top: 'top' }, { DRAG: 0, FLING: 1, OTHER_USER_INPUT: 3 }, { EaseOut: 0 },
    originalTypes.OriginalSource, originalTypes.OriginalTarget, originalTypes.OriginalTicket, originalTypes.OriginalPreparation, originalTypes.DownloadBinding);
  const home = new Home();
  Object.assign(home, {
    alive: true, serviceAttached: true, portalOpen: false, originalBusy: false, portalClosing: false,
    collecting: false, accountRefreshing: false, favoriteBusy: false, catalogGeneration: 0, searchEmptySince: 0, searchTerm: '', keyword: '', searchResults: [],
    catalogSession: new CatalogSession(), categoryResumeKey: 0, favoritesOpen: false, localFavoritesKeyword: '', localFavoritesFilter: '全部', tab: 0, category: '手机壁纸', filter: '全部', items: [], favorites: [],
    catalogLoading: true, catalogError: false, hasMore: true, timer: -1,
    portalUrl: 'https://qishuibizhi.com/', stopped: 0, messages: [],
    detailTicket: new originalTypes.OriginalTicket(), detailTicketSeq: 0,
    detailPreparation: new originalTypes.OriginalPreparation(), detailOpen: false,
    searchController: { stopEditing() { home.stopped++; } },
    syncNavigationOptions() {},
    toast(message) { this.messages.push(message); }, context() { return {}; }, reloadDownloads() {},
    portalControl: {
      downloadSnapshot: () => ({ state: 'idle', attempt: 0, serial: 0, received: 0, total: 0, percent: -1, failure: '', path: '' }),
      currentUrl: () => home.portalUrl,
      navigate: value => routes.push(value), refresh: () => routes.push('refresh'),
      evaluate(script) {
        scripts.push(script);
        if (script.startsWith('catalog:category:') || script.startsWith('search:prepare:')) return Promise.resolve('true');
        return options.evaluate ? options.evaluate(script) : Promise.resolve(payload());
      }
    }
  });
  return { home, timers, scripts, routes, cached, cleared,
    tick(ms) { now += ms; },
    async fire(id) {
      const timer = timers.get(id); assert.ok(timer, `Timer ${id} is pending`);
      timers.delete(id); now = Math.max(now, timer.at); timer.fn(); await flush();
    }
  };
}

test('discovery typing leaves recommendations intact; submitted results include desktop and avatar across channels', () => {
  const { home } = harness();
  const phone = wallpaper('phone'), desktop = wallpaper('desktop', { category: '电脑壁纸', width: 1920, height: 1080 });
  const avatar = wallpaper('avatar', { category: '头像', width: 512, height: 512 });
  home.items = [phone, desktop]; home.keyword = 'not a local title'; home.filter = '横屏';
  assert.deepEqual(home.visibleItems(), [phone], 'Draft text does not locally filter recommendations');
  home.searchTerm = '已提交'; home.searchResults = [phone, desktop, avatar];
  assert.deepEqual(home.visibleItems(), [phone, desktop, avatar], 'Global results ignore current channel and shape filter');
  home.keyword = 'new unsubmitted query';
  assert.deepEqual(home.visibleItems(), [phone, desktop, avatar], 'A second draft does not filter committed results');
});

test('favorites use local case-insensitive text plus landscape/portrait filtering without changing committed search', () => {
  const { home, scripts } = harness();
  const portrait = wallpaper('p', { title: 'Blue 山水' });
  const landscape = wallpaper('l', { title: 'BLUE 湖水', width: 1920, height: 1080 });
  const square = wallpaper('s', { title: 'Blue 方图', category: '头像', width: 512, height: 512 });
  home.favorites = [portrait, landscape, square]; home.favoritesOpen = true; home.localFavoritesKeyword = ' blue '; home.searchTerm = 'committed';
  home.localFavoritesFilter = '竖屏'; assert.deepEqual(home.visibleItems(), [portrait]);
  home.localFavoritesFilter = '横屏'; assert.deepEqual(home.visibleItems(), [landscape, square]);
  home.localFavoritesFilter = '全部'; home.localFavoritesKeyword = '  头像 '; assert.deepEqual(home.visibleItems(), [square]);
  home.submitSearch(); assert.equal(home.searchTerm, 'committed'); assert.equal(home.stopped, 1); assert.equal(scripts.length, 0);
});

test('submit trims and resets a query, dismisses keyboard, clears old result state and schedules collection', () => {
  const { home, timers } = harness();
  home.keyword = '  风景 & 海  '; home.searchResults = [wallpaper('old')]; home.searchEmptySince = 12;
  home.catalogError = true; home.catalogLoading = false; home.hasMore = false;
  home.submitSearch();
  assert.equal(home.keyword, '风景 & 海'); assert.equal(home.searchTerm, '风景 & 海');
  assert.equal(home.portalUrl, 'https://qishuibizhi.com/search?word=%E9%A3%8E%E6%99%AF%20%26%20%E6%B5%B7');
  assert.equal(home.stopped, 1); assert.equal(home.catalogGeneration, 1); assert.deepEqual(home.searchResults, []);
  assert.equal(home.searchEmptySince, 0); assert.equal(home.catalogLoading, true); assert.equal(home.catalogError, false); assert.equal(home.hasMore, true);
  assert.equal(timers.size, 1); assert.equal(timers.get(home.timer).delay, 1200);
});

test('IME committed text takes priority over a lagging draft and missing events fall back to the draft', () => {
  const { home } = harness();
  home.keyword = 'lagging'; home.submitSearch('  中文完成  ');
  assert.equal(home.searchTerm, '中文完成'); assert.equal(home.keyword, '中文完成');
  home.keyword = 'fallback'; home.submitSearch(undefined);
  assert.equal(home.searchTerm, 'fallback');
  home.favoritesOpen = true; home.submitSearch('收藏完成');
  assert.equal(home.localFavoritesKeyword, '收藏完成'); assert.equal(home.searchTerm, 'fallback');
});

test('empty search gives feedback while preserving committed results and draft', () => {
  for (const eventText of [undefined, '', '   ']) {
    const { home, timers, routes } = harness();
    home.keyword = eventText === undefined ? '   ' : 'lagging'; home.searchTerm = 'committed';
    const draft = home.keyword, results = [wallpaper('retained')]; home.searchResults = results;
    home.catalogLoading = false; home.catalogError = true;
    home.submitSearch(eventText);
    assert.equal(home.messages.at(-1), '请输入关键词'); assert.equal(home.keyword, draft);
    assert.equal(home.searchTerm, 'committed'); assert.equal(home.searchResults, results);
    assert.equal(home.catalogGeneration, 0); assert.equal(home.catalogLoading, false);
    assert.equal(home.catalogError, true); assert.equal(home.stopped, 0);
    assert.equal(timers.size, 0); assert.equal(routes.length, 0);
  }
});

test('refresh immediately signals progress and retains the query while scheduling a new collection', () => {
  const { home, timers, routes } = harness();
  home.keyword = 'draft'; home.searchTerm = 'committed'; home.portalUrl = SiteSearch.url('committed');
  home.catalogLoading = false; home.catalogError = true;
  home.refreshCatalog();
  assert.equal(home.messages.at(-1), '正在刷新壁纸…'); assert.equal(home.catalogLoading, true);
  assert.equal(home.catalogError, false); assert.equal(home.catalogGeneration, 1);
  assert.equal(home.keyword, 'draft'); assert.equal(home.searchTerm, 'committed');
  assert.deepEqual(routes, ['refresh']); assert.equal(timers.get(home.timer).delay, 1800);
  home.refreshCatalog(); assert.equal(home.messages.length, 2, 'Repeated refresh still gives immediate feedback');
  assert.equal(timers.size, 1, 'Repeated refresh replaces the pending collection');
});

test('search controls expose busy feedback, refresh progress, IME text and compact setting labels', () => {
  const page = source.slice(source.indexOf('  private CollectionHeader()'), source.indexOf('  private CollectionFooter()'));
  assert.deepEqual([...page.matchAll(/\.enabled\(([^)]*)\)/g)].map(match => match[1]),
    ['this.discoveryExpanded', '!this.discoveryExpanded'],
    'Only the inactive header layer is disabled, not individual actions for busy feedback');
  assert.match(page, /onSubmit\(\(_enterKey: EnterKeyType, event\?: SubmitEvent\) => this\.submitSearch\(event\?\.text\)\)/);
  assert.match(page, /this\.CatalogRefreshButton\(\)/);
  const refresh = source.slice(source.indexOf('  private CatalogRefreshButton()'), source.indexOf('  private EmptyState('));
  assert.match(refresh, /if \(this\.catalogLoading\)[\s\S]*LoadingProgress\(\)/);
  assert.match(refresh, /hitTestBehavior\(HitTestMode\.None\)/);
  assert.match(refresh, /onClick\(\(\) => this\.refreshCatalog\(\)\)/);
  assert.match(source, /Button\(count === 0 \? '自适应'[\s\S]*?fontSize\(13\)\s*\.padding\(\{ left: 4, right: 4 \}\)/);
  assert.match(source, /Button\(mode === 'system' \? '跟随系统'[\s\S]*?fontSize\(13\)\.padding\(\{ left: 4, right: 4 \}\)/);
});

test('expanded discovery matches the v2.3.1 row geometry and keeps the reopen control in the collapsed layer', () => {
  const header = method('CollectionHeader');
  const page = method('CollectionPage');
  assert.match(header, /Column\(\{ space: 10 \}\) \{\s*Row\(\{ space: 10 \}\) \{\s*Row\(\{ space: 4 \}\)/);
  assert.match(header, /\.height\(46\)\.fontSize\(14\)/);
  assert.match(header, /\.padding\(\{ left: 16, right: 4 \}\)\.backgroundColor\(this\.surface\(\)\)\.borderRadius\(23\)/);
  assert.match(header, /Button\('搜索'\)\.height\(44\)\.fontSize\(14\)\.padding\(\{ left: 16, right: 16 \}\)[\s\S]*?this\.CatalogRefreshButton\(\)/);
  assert.match(method('CatalogRefreshButton'), /\.width\(44\)\.height\(44\)/);
  assert.match(header, /Row\(\{ space: 8 \}\) \{\s*ForEach\(!this\.isFavorites\(\) \? \['手机壁纸', '电脑壁纸', '头像'\][\s\S]*?Button\(label\)\.height\(40\)\.fontSize\(14\)\.layoutWeight\(1\)[\s\S]*?\n        \}\)\s*Text\(`\$\{this\.visibleItems\(\)\.length\} 张`\)\.fontSize\(12\)/);
  assert.match(page, /Column\(\{ space: 10 \}\)/);
  assert.match(page, /\.padding\(\{ top: 12, left: 16, right: 16 \}\)/);
  assert.match(page, /Stack\(\{ alignContent: Alignment\.TopStart \}\) \{\s*Column\(\) \{\s*this\.CollectionHeader\(\)\s*\}\.width\('100%'\)\.opacity\(this\.discoveryExpanded \? 1 : 0\)/);
  assert.doesNotMatch(page, /收起筛选/);
  assert.match(page, /Button\('展开筛选'\)[\s\S]*?\.onClick\(\(\) => this\.setDiscoveryExpanded\(true\)\)[\s\S]*?\.opacity\(this\.discoveryExpanded \? 0 : 1\)\s*\.enabled\(!this\.discoveryExpanded\)[\s\S]*?\.height\(this\.discoveryExpanded \? 96 : 44\)\.clip\(true\)/);
});

test('clear returns to recommendations and selecting even the same category cancels global search', () => {
  const { home } = harness(); const recommended = wallpaper('recommended'); home.items = [recommended];
  home.keyword = '风景'; home.submitSearch(); home.searchResults = [wallpaper('result')];
  home.clearSearch();
  assert.equal(home.searchTerm, ''); assert.equal(home.keyword, ''); assert.equal(home.portalUrl, 'https://qishuibizhi.com/');
  assert.deepEqual(home.visibleItems(), [recommended]); assert.deepEqual(home.searchResults, []);
  home.keyword = '头像'; home.submitSearch(); const generation = home.catalogGeneration;
  home.chooseCategory('手机壁纸');
  assert.equal(home.searchTerm, ''); assert.equal(home.keyword, ''); assert.equal(home.catalogGeneration, generation + 1);
  assert.equal(home.category, '手机壁纸'); assert.equal(home.stopped, 3);
});

test('changing the current homepage channel clicks it before the delayed extraction without requiring navigation', async () => {
  const { home, scripts, timers } = harness();
  home.chooseCategory('电脑壁纸');
  assert.equal(scripts[0], 'catalog:category:电脑壁纸', 'Click happens before extraction, even with no page-end event');
  assert.equal(scripts.includes('catalog:extract'), false);
  await flush();
  assert.equal(timers.get(home.timer).delay, 800);
  assert.equal(timers.size, 1);
});

test('system back from local favorites returns to 我的 and preserves the discovery draft', () => {
  const { home } = harness();
  home.tab = 3; home.favoritesOpen = true; home.keyword = '未提交草稿'; home.searchTerm = '风景'; home.filePreview = ''; home.detailOpen = false;
  assert.equal(home.onBackPress(), true);
  assert.equal(home.tab, 3); assert.equal(home.favoritesOpen, false); assert.equal(home.keyword, '未提交草稿');
});

test('switching tabs preserves both submitted search and unfinished discovery draft', () => {
  const { home } = harness();
  home.searchTerm = '已提交'; home.keyword = '未提交'; home.searchResults = [wallpaper('result')];
  home.selectTab(1); assert.equal(home.keyword, '未提交'); home.localFavoritesKeyword = '收藏输入'; home.localFavoritesFilter = '竖屏';
  home.selectTab(0); assert.equal(home.keyword, '未提交'); assert.equal(home.localFavoritesFilter, '竖屏');
  assert.equal(home.searchTerm, '已提交'); assert.equal(home.searchResults[0].id, 'result');
});

test('late old-generation resolve cannot write results, cache, loading state, or clear the new query timer', async () => {
  const old = deferred(); const h = harness({ evaluate: () => old.promise }); const { home } = h;
  home.searchTerm = 'old'; const pending = home.collect(0); await flush();
  assert.equal(home.collecting, true);
  home.keyword = 'new'; home.submitSearch(); const newTimer = home.timer;
  old.resolve(payload([wallpaper('stale')], { hasMore: false })); await pending;
  assert.equal(home.collecting, false, 'Finally releases the old worker');
  assert.equal(home.searchTerm, 'new'); assert.deepEqual(home.searchResults, []); assert.equal(home.catalogLoading, true);
  assert.equal(home.hasMore, true); assert.equal(home.catalogError, false); assert.equal(h.cached.length, 0);
  assert.equal(home.timer, newTimer); assert.ok(h.timers.has(newTimer)); assert.ok(!h.cleared.includes(newTimer));
});

test('unmatched old route and loading skeletons never become results or stable empty', async () => {
  for (const state of [{ matched: false }, { loading: true }]) {
    const h = harness({ evaluate: async () => payload([wallpaper('wrong')], { empty: true, ...state }) });
    h.home.searchTerm = 'new'; h.home.searchEmptySince = 100;
    await h.home.collect(0);
    assert.deepEqual(h.home.searchResults, []); assert.equal(h.home.searchEmptySince, 0);
    assert.equal(h.home.catalogLoading, true); assert.equal(h.home.catalogError, false); assert.equal(h.cached.length, 0);
    assert.ok(h.timers.has(h.home.timer), 'Wait for the actual rendered search page');
  }
});

test('only a matched stable explicit empty for at least six seconds settles without error', async () => {
  const h = harness({ evaluate: async () => payload([], { empty: true, hasMore: false }) }); const { home } = h;
  home.searchTerm = 'no-results'; await home.collect(0);
  assert.equal(home.catalogLoading, true); assert.equal(home.searchEmptySince, 1000);
  h.tick(5999); await home.collect(1); assert.equal(home.catalogLoading, true); assert.equal(home.catalogError, false);
  h.tick(1); await home.collect(2);
  assert.equal(home.catalogLoading, false); assert.equal(home.catalogError, false); assert.equal(home.hasMore, false);
});

test('loading interruptions restart the empty clock; exhausted failures show error rather than empty', async () => {
  let response = payload([], { empty: true });
  const h = harness({ evaluate: async () => response }); h.home.searchTerm = 'missing';
  await h.home.collect(0); h.tick(7000); response = payload([], { empty: true, loading: true });
  await h.home.collect(1); assert.equal(h.home.searchEmptySince, 0); assert.equal(h.home.catalogLoading, true);
  response = payload([], { empty: true }); await h.home.collect(2);
  assert.equal(h.home.searchEmptySince, 8000); assert.equal(h.home.catalogLoading, true);
  response = 'broken-json'; await h.home.collect(12);
  assert.equal(h.home.catalogError, true); assert.equal(h.home.catalogLoading, false);
});

test('network and malformed-response failures restart the six-second stable empty interval', async () => {
  for (const failure of ['broken-json', new Error('network disconnected')]) {
    let response = payload([], { empty: true });
    const h = harness({ evaluate: async () => { if (response instanceof Error) throw response; return response; } });
    h.home.searchTerm = 'missing'; await h.home.collect(0); assert.equal(h.home.searchEmptySince, 1000);
    h.tick(4000); response = failure; await h.home.collect(1);
    assert.equal(h.home.searchEmptySince, 0, 'Failures interrupt a stable empty observation');
    h.tick(2000); response = payload([], { empty: true }); await h.home.collect(2);
    assert.equal(h.home.searchEmptySince, 7000); assert.equal(h.home.catalogLoading, true); assert.equal(h.home.catalogError, false);
    h.tick(6000); await h.home.collect(3); assert.equal(h.home.catalogLoading, false); assert.equal(h.home.catalogError, false);
  }
});

test('an old-generation rejection cannot reset the new query empty interval or cancel its timer', async () => {
  const old = deferred(); const h = harness({ evaluate: () => old.promise });
  h.home.searchTerm = 'old'; const pending = h.home.collect(0); await flush();
  h.home.keyword = 'new'; h.home.submitSearch(); h.home.searchEmptySince = 9876;
  const newTimer = h.home.timer;
  old.reject(new Error('old document detached')); await pending;
  assert.equal(h.home.searchEmptySince, 9876); assert.equal(h.home.collecting, false);
  assert.equal(h.home.timer, newTimer); assert.ok(h.timers.has(newTimer)); assert.ok(!h.cleared.includes(newTimer));
});

test('global search accepts cross-category pages, deduplicates IDs and preserves downloaded original URLs without caching', async () => {
  const first = wallpaper('same', { originalUrl: 'https://images.example.test/original.png', title: 'old title' });
  let response = payload([wallpaper('same', { category: '电脑壁纸', title: 'updated title' }), wallpaper('new', { category: '头像' })]);
  const h = harness({ evaluate: async () => response }); h.home.searchTerm = 'landscape'; h.home.searchResults = [first];
  h.home.items = [wallpaper('cached')];
  await h.home.collect(0);
  assert.deepEqual(h.home.searchResults.map(item => item.id), ['same', 'new']);
  assert.equal(h.home.searchResults[0].originalUrl, first.originalUrl); assert.equal(h.home.searchResults[0].title, 'updated title');
  response = JSON.stringify(payload([wallpaper('new', { title: 'next page refresh' }), wallpaper('third')], { hasMore: false }));
  await h.home.collect(1);
  assert.deepEqual(h.home.searchResults.map(item => item.id), ['same', 'new', 'third']);
  assert.equal(h.home.searchResults[1].title, 'next page refresh'); assert.equal(h.home.hasMore, false);
  assert.deepEqual(h.home.items.map(item => item.id), ['cached']); assert.equal(h.cached.length, 0);
  assert.ok(!h.scripts.some(script => script.startsWith('catalog:category:')), 'Global search must not select the phone channel');
});

test('recommendation collection caches only its channel and retains a known original during merge', async () => {
  const h = harness({ evaluate: async () => payload([wallpaper('same'), wallpaper('other', { category: '电脑壁纸' })]) });
  h.home.items = [wallpaper('same', { originalUrl: 'https://images.example.test/full.png' })];
  await h.home.collect(0);
  assert.deepEqual(h.home.items.map(item => item.id), ['same']); assert.equal(h.home.items[0].originalUrl, 'https://images.example.test/full.png');
  assert.equal(h.cached.length, 1); assert.equal(h.cached[0][0].id, 'same');
});

test('first live replaces seed once; later windows preserve live order and originals', async () => {
  let response = payload([wallpaper('fresh'), wallpaper('old-250', { title: 'current title' }), wallpaper('fresh', { title: 'latest fresh' })]);
  const h = harness({ evaluate: async () => response });
  const favorites = [wallpaper('favorite')]; h.home.favorites = favorites;
  h.home.items = Array.from({ length: 500 }, (_, i) => wallpaper(`old-${i}`));
  h.home.items[250].originalUrl = 'https://images.example.test/legacy.png';
  // A duplicate persisted in an old cache must not consume a retained slot.
  h.home.items[499] = { ...h.home.items[0] };
  await h.home.collect(0);
  assert.equal(h.home.items.length, 2);
  assert.deepEqual(h.home.items.map(item => item.id), ['fresh', 'old-250']);
  assert.equal(h.home.items[0].title, 'latest fresh'); assert.equal(h.home.items[1].title, 'current title');
  assert.equal(h.home.items[1].originalUrl, 'https://images.example.test/legacy.png');
  assert.equal(new Set(h.home.items.map(item => item.id)).size, 2);
  assert.deepEqual(h.cached.at(-1), h.home.items.map(item => ({ ...item }))); assert.equal(h.home.favorites, favorites);
  response = payload([wallpaper('next-current'), wallpaper('fresh', { title: 'refreshed' })]);
  await h.home.collect(1);
  assert.deepEqual(h.home.items.map(item => item.id), ['fresh', 'old-250', 'next-current']);
  assert.equal(h.home.items.length, 3); assert.equal(h.home.items[0].title, 'refreshed');
  assert.deepEqual(h.cached.at(-1), h.home.items.map(item => ({ ...item })));
});

test('a new query queued behind a stuck old evaluation retries after its bounded timeout', async () => {
  let first = true;
  const h = harness({ evaluate: () => {
    if (first) { first = false; return new Promise(() => {}); }
    return Promise.resolve(payload([wallpaper('new-result')]));
  } }); const { home } = h;
  home.searchTerm = 'old'; const old = home.collect(0); await flush();
  const oldDeadline = [...h.timers].find(([, timer]) => timer.delay === 1800)?.[0]; assert.ok(oldDeadline);
  home.keyword = 'new'; home.submitSearch(); await h.fire(home.timer);
  assert.equal(h.timers.get(home.timer).delay, 200, 'Busy old worker reschedules instead of dropping the new search');
  await h.fire(oldDeadline); await old; assert.equal(home.collecting, false);
  await h.fire(home.timer);
  assert.deepEqual(home.searchResults.map(item => item.id), ['new-result']); assert.equal(home.catalogLoading, false);
  assert.equal(home.catalogError, false);
});

test('load more schedules the current query and ignores late old-query completion or rejection', async () => {
  for (const reject of [false, true]) {
    const loading = deferred(); const h = harness({ evaluate: () => loading.promise }); const { home } = h;
    home.searchTerm = 'old'; home.catalogLoading = false;
    home.loadMore(); await flush();
    assert.ok(h.scripts.includes('catalog:more')); assert.equal(home.catalogLoading, true);
    home.keyword = 'new'; home.submitSearch(); const timer = home.timer;
    if (reject) loading.reject(new Error('old page gone')); else loading.resolve('true');
    await flush();
    assert.equal(home.searchTerm, 'new'); assert.equal(home.catalogLoading, true); assert.equal(home.catalogError, false);
    assert.equal(home.timer, timer); assert.ok(h.timers.has(timer)); assert.ok(!h.cleared.includes(timer));
  }
  const h = harness({ evaluate: async () => 'true' }); h.home.catalogLoading = false;
  h.home.searchTerm = 'current'; h.home.loadMore(); await flush();
  assert.equal(h.timers.get(h.home.timer).delay, 1200);
});

test('original download and closing website give feedback without losing draft or navigating', async () => {
  for (const busy of ['originalBusy', 'portalClosing']) {
    const h = harness(); const { home } = h;
    home.searchTerm = 'preserved'; home.keyword = 'new draft'; home[busy] = true; home.catalogLoading = false;
    const results = [wallpaper('preserved')]; home.searchResults = results;
    const generation = home.catalogGeneration;
    const actions = [() => home.submitSearch('new IME text'), () => home.clearSearch(),
      () => home.chooseCategory('电脑壁纸'), () => home.refreshCatalog(), () => home.loadMore()];
    for (const action of actions) {
      const messages = home.messages.length; action();
      assert.equal(home.messages.length, messages + 1, 'Every blocked action gives immediate feedback');
      assert.match(home.messages.at(-1), /正在处理中/);
      assert.equal(home.searchTerm, 'preserved'); assert.equal(home.keyword, 'new draft');
      assert.equal(home.category, '手机壁纸'); assert.equal(home.searchResults, results);
      assert.equal(home.catalogGeneration, generation); assert.equal(home.catalogLoading, false);
      assert.equal(h.scripts.length, 0); assert.equal(h.routes.length, 0); assert.equal(h.timers.size, 0);
    }
    if (busy === 'originalBusy') { await home.collect(); assert.equal(h.scripts.length, 0); }
    home[busy] = false; home.submitSearch();
    assert.equal(home.searchTerm, 'new draft'); assert.equal(home.catalogGeneration, generation + 1);
    assert.equal(h.timers.size, 1, 'The preserved draft can be submitted after busy ends');
  }
});

test('closing website services returns to the committed query after login synchronization', async () => {
  const h = harness({ evaluate: async () => 'true' }); const { home } = h; const dismissed = deferred();
  home.searchTerm = '风景'; home.keyword = 'unsubmitted draft'; home.portalOpen = true;
  home.portalUrl = SiteSearch.url(home.searchTerm);
  home.portalControl.currentUrl = () => 'https://qishuibizhi.com/account';
  home.portalControl.dismiss = () => dismissed.promise;
  let collected = 0; home.collect = () => { collected++; };
  const pending = home.closePortal();
  assert.equal(h.routes.length, 0); assert.equal(home.portalOpen, true); assert.equal(home.portalClosing, true);
  dismissed.resolve(); await pending;
  assert.deepEqual(h.routes, [SiteSearch.url('风景')]); assert.equal(home.portalUrl, SiteSearch.url('风景'));
  assert.equal(home.searchTerm, '风景'); assert.equal(home.keyword, 'unsubmitted draft');
  assert.equal(home.portalOpen, false); assert.equal(home.portalClosing, false); assert.equal(collected, 1);
  assert.ok(h.scripts.includes('catalog:close-card')); assert.equal(h.timers.size, 0);
});

test('failed original lookup preserves current DOM and committed search even with an old original URL', async () => {
  for (const oldUrl of ['', 'https://images.example.test/full.png']) {
    let restoredCategory = false;
    const h = harness({ evaluate: async () => 'true', downloader: { save: async () => assert.fail('Old URLs cannot bypass the website') } });
    const { home } = h;
    const selected = wallpaper('search-selection', { originalUrl: oldUrl });
    home.selected = selected; home.searchResults = [{ ...selected }]; home.favorites = [{ ...selected }];
    const results = home.searchResults, favorites = home.favorites;
    home.searchTerm = 'desktop landscape'; home.keyword = 'unfinished draft';
    home.portalControl.currentUrl = () => 'https://qishuibizhi.com/wallpaper/selected';
    home.originalSource = {
      resolve: async () => { throw new Error('Original temporarily unavailable'); },
      restoreCatalog: async () => { restoredCategory = true; },
      requestWebsiteDownload: async () => assert.fail('Failed source lookup must not start a website download')
    };
    await home.openOriginal();
    assert.deepEqual(h.routes, []); assert.equal(restoredCategory, false);
    assert.ok(!h.scripts.includes('catalog:close-card')); assert.equal(home.originalBusy, false); assert.equal(home.portalOpen, false);
    assert.equal(home.originalNeedsAction, true);
    assert.equal(home.searchTerm, 'desktop landscape'); assert.equal(home.keyword, 'unfinished draft');
    assert.equal(h.timers.size, 0);
    assert.equal(home.searchResults, results); assert.equal(home.favorites, favorites);
    assert.equal(home.messages.at(-1), 'Original temporarily unavailable');
  }
});

test('completed background download restores committed search without opening portal or moving selected search result', async () => {
  const h = harness({ evaluate: async () => 'true' }); const { home } = h;
  const selected = wallpaper('search-selection', { originalUrl: 'https://images.example.test/stale.png' });
  const results = [wallpaper('before'), selected, wallpaper('after')];
  home.selected = selected; home.searchResults = results; home.searchTerm = '风景'; home.keyword = 'unfinished draft';
  home.portalControl.currentUrl = () => 'https://qishuibizhi.com/wallpaper/selected';
  const completion = deferred(); let reloads = 0;
  home.reloadDownloads = () => { reloads++; };
  home.originalSource = { resolve: async () => ({ matched: true, url: '' }),
    authorizeDownload: async () => ({ started: true, guid: 'guid-search', attempt: 8, serial: 4 }),
    waitBoundDownload: () => completion.promise,
    restoreCatalog: async () => assert.fail('Search must retain its route') };
  const pending = home.openOriginal(); await flush();
  assert.equal(home.portalOpen, false); assert.equal(home.originalBusy, true);
  assert.equal(home.searchResults, results); assert.equal(h.routes.length, 0); assert.equal(reloads, 0);
  assert.equal(home.messages.length, 0);
  completion.resolve({ state: 'completed', path: '/files/original.png' }); await pending;
  assert.deepEqual(h.routes, [SiteSearch.url('风景')]); assert.ok(h.scripts.includes('catalog:close-card'));
  assert.equal(home.messages.at(-1), '原图已下载'); assert.equal(home.originalSavedPath, '/files/original.png');
  assert.equal(home.originalBusy, false); assert.equal(reloads, 1); assert.equal(home.originalNeedsAction, false);
  assert.equal(h.timers.get(home.timer).delay, 1000);
  assert.equal(home.portalOpen, false); assert.equal(home.searchResults, results);
  assert.equal(home.searchTerm, '风景'); assert.equal(home.keyword, 'unfinished draft');
  assert.deepEqual(home.visibleItems().map(item => item.id), ['before', 'search-selection', 'after']);
});

test('a request becoming original-busy in flight cannot publish an extraction result', async () => {
  const extraction = deferred(); const h = harness({ evaluate: () => extraction.promise });
  h.home.searchTerm = 'pending'; const pending = h.home.collect(0); await flush();
  h.home.originalBusy = true; extraction.resolve(payload([wallpaper('too-late')])); await pending;
  assert.deepEqual(h.home.searchResults, []); assert.equal(h.home.collecting, false); assert.equal(h.timers.size, 0);
});

test('discover download uses a bounded start window while the category path keeps its wider window', async () => {
  for (const tab of [0, 1]) {
    const h = harness({ evaluate: async () => 'true' }); const { home } = h;
    home.tab = tab; home.portalOpen = false;
    home.portalControl.currentUrl = () => 'https://qishuibizhi.com/';
    home.selected = wallpaper('start-window');
    const windows = [];
    home.originalSource = {
      resolve: async () => ({ matched: true, url: '' }),
      authorizeDownload: async (_control, _item, _ticket, windowMs) => {
        windows.push(windowMs);
        return { started: false, guid: '', attempt: 0, serial: 0 };
      },
      waitBoundDownload: async () => { throw new Error('bounded-wait-stub'); },
      restoreCatalog: async () => {}
    };
    await home.openOriginal();
    assert.equal(windows.length, 1);
    assert.equal(windows[0], tab === 0 ? 20000 : 90000,
      tab === 0 ? 'discover gives up waiting early' : 'category keeps the previously successful wait window');
    assert.equal(home.originalBusy, false);
  }
});

const dataSourceText = readFileSync(new URL('../entry/src/main/ets/models/WallpaperDataSource.ets', import.meta.url), 'utf8').replace(/^import .*;$/gm, '').replace(/export class/g, 'class');
const WallpaperDataSource = new Function(`${stripTypeScriptTypes(dataSourceText, {mode:'transform'})}; return WallpaperDataSource;`)();

test('real Home collection and DataSource preserve live viewport order across overlapping last-300 DOM windows', async () => {
  let response = payload(Array.from({length:300}, (_,i) => wallpaper(`live-${i}`)));
  const h = harness({evaluate:async()=>response});
  const source = new WallpaperDataSource(), events = [];
  source.registerDataChangeListener({onDataReloaded(){events.push('reload');},onDataChange(i){events.push(`change:${i}`);},onDataAdd(i){events.push(`add:${i}`);},onDataDelete(i){events.push(`delete:${i}`);}});
  await h.home.collect(0); source.update(h.home.visibleItems()); events.length=0;
  for (let page=1; page<=3; page++) {
    response=payload(Array.from({length:300},(_,i)=>wallpaper(`live-${page*100+i}`)));
    await h.home.collect(0); source.update(h.home.visibleItems());
  }
  assert.equal(source.totalCount(),600);
  assert.equal(source.getData(0).id,'live-0'); assert.equal(source.getData(250).id,'live-250');
  assert.equal(source.getData(599).id,'live-599');
  assert.equal(events.filter(e=>e==='reload').length,0);
  assert.equal(events.filter(e=>e.startsWith('add:')).length,300);
  assert.equal(h.cached.at(-1).length,500,'Only persistence is capped to 500');
});

test('category preparation false and unmatched or loading channel snapshots cannot contaminate the channel', async () => {
  for (const phase of ['prepare','unmatched','loading']) {
    const h=harness();
    h.home.portalControl.evaluate=async script=>{
      h.scripts.push(script);
      if(script.startsWith('catalog:category:'))return phase==='prepare'?'false':'true';
      return payload([wallpaper('wrong')],{matched:phase!=='unmatched',loading:phase==='loading'});
    };
    await h.home.collect(0);
    assert.deepEqual(h.home.items,[]); assert.equal(h.cached.length,0);
    if(phase==='prepare')assert.ok(!h.scripts.includes('catalog:extract'));
  }
});

test('channel caches restore immediately and returning discovery pauses classification ownership before preparing its channel', async () => {
  const h=harness({evaluate:async()=>payload([wallpaper('phone')])});
  await h.home.collect(0);
  h.home.chooseCategory('电脑壁纸');
  assert.deepEqual(h.home.items,[],'Phone cards cannot masquerade as computer cards');
  h.home.portalControl.evaluate=async script=>script.startsWith('catalog:category:')?'true':payload([wallpaper('computer',{category:'电脑壁纸'})]);
  await h.home.collect(0);
  h.home.chooseCategory('手机壁纸');
  assert.deepEqual(h.home.items.map(item=>item.id),['phone']);
  h.home.selectTab(1); const count=h.scripts.length; await h.home.collect(0);
  assert.equal(h.scripts.length,count,'Home collector yields the shared bridge to 分类');
  h.home.keyword='unfinished'; h.home.selectTab(0);
  assert.equal(h.home.keyword,'unfinished'); assert.equal(h.home.categoryActive,false);
});

test('favorites overlay has an independent source, local query/filter and ordered back stack', () => {
  const {home}=harness(); home.tab=3;
  home.items=[wallpaper('discover')]; home.favorites=[wallpaper('saved')]; home.keyword='unfinished discovery';
  const main=new WallpaperDataSource(), local=new WallpaperDataSource(); home.cardSource=main; home.favoritesSource=local;
  home.updateVisibleData();
  let discoveryUpdates=0; const update=main.update.bind(main); main.update=items=>{discoveryUpdates++;update(items);};
  home.favoritesOpen=true; home.localFavoritesKeyword='saved'; home.updateFavoritesData();
  assert.equal(main.getData(0).id,'discover'); assert.equal(local.getData(0).id,'saved');
  home.localFavoritesFilter='横屏';home.updateFavoritesData();assert.equal(local.totalCount(),0);assert.equal(main.getData(0).id,'discover');
  assert.equal(discoveryUpdates,0,'Favorites observers never notify the discovery data source');
  home.filePreview='/original.jpg';home.videoOpen=true;home.detailOpen=true;
  home.onBackPress();assert.equal(home.filePreview,'');assert.equal(home.videoOpen,true);
  home.onBackPress();assert.equal(home.videoOpen,false);assert.equal(home.detailOpen,true);
  home.onBackPress();assert.equal(home.detailOpen,false);assert.equal(home.favoritesOpen,true);
  home.onBackPress();assert.equal(home.favoritesOpen,false);assert.equal(home.tab,3);
  assert.equal(home.keyword,'unfinished discovery');assert.equal(home.localFavoritesKeyword,'saved');
});

test('ordinary foreground account read never reloads the shared website or invalidates the active dataset', async () => {
  const {home}=harness();const calls=[];
  home.account={status:'guest',avatar:''};home.portalControl.refreshAccount=async reload=>{calls.push(reload);return {status:'guest',avatar:''};};
  home.onForegroundChanged();await flush();
  assert.deepEqual(calls,[false]);assert.equal(home.catalogGeneration,0);
  assert.match(source,/control\.onShow = \(\) => \{ this\.refreshAccount\(false, false\); \}/);
});

test('explicit account refresh invalidates old collectors and lets active classification restore its own route', async () => {
  const h=harness();const {home}=h;home.tab=1;home.account={status:'guest',avatar:''};home.categoryActive=true;
  let reloaded=false;home.portalControl.refreshAccount=async reload=>{reloaded=reload;assert.equal(home.categoryActive,false);return {status:'guest',avatar:''};};
  await home.refreshAccount(true);
  assert.equal(reloaded,true);assert.equal(home.catalogGeneration,1);assert.equal(home.categoryActive,true);assert.equal(home.categoryResumeKey,1);
  assert.equal(h.routes.length,0,'Home must not overwrite the category route');
});

test('category portal dismissal and completed original downloads request route resume without Home navigation', async () => {
  const h=harness({evaluate:async()=> 'true'}); const {home}=h;
  home.tab=1; home.portalOpen=true;home.portalControl.dismiss=async()=>{};
  await home.closePortal();assert.equal(home.categoryResumeKey,1);assert.equal(h.routes.length,0);
  home.selected=wallpaper('category-result');
  home.originalSource={resolve:async()=>({matched:true}),authorizeDownload:async()=>({started:true,guid:'guid-category',attempt:1,serial:1}),
    waitBoundDownload:async()=>({state:'completed',path:'/files/category.png'}),
    restoreCatalog:async()=>assert.fail('分类 owns its route')};
  await home.openOriginal();
  assert.equal(home.categoryResumeKey,2);assert.equal(h.routes.length,0);assert.equal(h.timers.size,0);
});

test('local MP4 download records open native video directly without HD image preview or official navigation', () => {
  for (const record of [
    {name:'壁纸视频.mp4',path:'/data/storage/el2/base/files/video.mp4',size:321},
    {name:'壁纸视频.MP4',path:'/data/storage/el2/base/files/VIDEO.MP4',size:654}
  ]) {
    const h=harness(); const {home}=h; home.filePreview='';home.tab=2;home.videoOpen=false;
    home.selectedVideoPoster='previous network poster';home.selectedVideoPageUrl='https://qishuibizhi.com/category?kind=video&channel=phone&sort=recommend';home.previewDownload(record);
    assert.equal(home.videoOpen,true);assert.equal(home.selectedVideoSource,`file://${record.path}`);
    assert.equal(home.selectedVideoTitle,record.name);assert.equal(home.selectedVideoPoster,'');assert.equal(home.selectedVideoPageUrl,'');
    assert.equal(home.filePreview,'');assert.equal(home.portalOpen,false);
    assert.equal(h.scripts.length,0);assert.equal(h.routes.length,0);
    assert.equal(home.onBackPress(),true);assert.equal(home.videoOpen,false);assert.equal(home.tab,2);
  }
  const {home}=harness();home.videoOpen=false;
  home.previewDownload({name:'原图.png',path:'/files/image.png',size:123});
  assert.equal(home.filePreview,'/files/image.png');assert.equal(home.filePreviewName,'原图.png');
  assert.equal(home.filePreviewSize,123);assert.equal(home.videoOpen,false);
});

test('both navigation implementations expose 分类 while 我的 owns the counted local favorites entry', () => {
  const immersive=readFileSync(new URL('../entry/src/main/ets/components/ImmersiveNavigation.ets',import.meta.url),'utf8');
  for (const text of [source, immersive]) {
    assert.match(text, /NavigationItem\(0, '发现', \$r\('app\.media\.nav_compass'\)\)/);
    assert.match(text, /NavigationItem\(1, '分类', \$r\('app\.media\.nav_grid'\)\)/);
  }
  assert.match(source,/Text\('本地收藏'\)[\s\S]*?favorites\.length[\s\S]*?favoritesOpen = true/);
  assert.match(source,/WaterFlow\(\{ scroller: this\.isFavorites\(\) \? this\.favoritesScroller : this\.catalogScroller\(\)/);
});

test('homepage channel query stays on the live SPA route and accepts matching results', async () => {
  const desktop = wallpaper('desktop', { category: '电脑壁纸' });
  const h = harness({ evaluate: () => Promise.resolve(payload([desktop])) });
  h.home.portalControl.currentUrl = () => 'https://qishuibizhi.com/?sort=recommend&kind=wide&channel=desktop';
  h.home.chooseCategory('电脑壁纸');
  await h.home.collect();
  assert.deepEqual(h.routes, []);
  assert.equal(h.home.items[0].id, desktop.id);
  assert.equal(h.home.catalogError, false);
});

test('discovery header responds to directional thresholds without replacing or scrolling the dataset', () => {
  const h = harness(); const { home } = h;
  const items = [wallpaper('first'), wallpaper('later')]; home.items = items;
  let offset = 0;
  home.catalogScroller = () => ({ currentOffset: () => ({ yOffset: offset }), scrollEdge: () => { offset = 0; } });
  home.observeDiscoveryScroll(40, 0);
  assert.equal(home.discoveryExpanded, true, 'do not collapse while still at the top');
  home.discoveryScroll.reset();
  offset = 50;
  home.observeDiscoveryScroll(20, 0);
  home.observeDiscoveryScroll(100, 1);
  assert.equal(home.discoveryExpanded, true);
  home.observeDiscoveryScroll(20, 0);
  assert.equal(home.discoveryExpanded, false);
  home.observeDiscoveryScroll(-24, 0);
  assert.equal(home.discoveryExpanded, true);
  assert.equal(home.items, items);
  assert.equal(offset, 50);
  home.setDiscoveryExpanded(false);
  home.handleNavTap(0); h.tick(100); home.handleNavTap(0);
  assert.equal(home.discoveryExpanded, true);
  assert.equal(offset, 0);
});

test('double tapping the active tab scrolls only the active list', () => {
  const h = harness(); const { home } = h;
  const events = [];
  home.categoryScrollTopKey = 0;
  home.catalogScroller = () => ({ scrollEdge: edge => events.push(['catalog', edge]) });
  home.downloadsScroller = { scrollEdge: edge => events.push(['downloads', edge]) };
  home.favoritesScroller = { scrollEdge: edge => events.push(['favorites', edge]) };
  home.handleNavTap(0); h.tick(400); home.handleNavTap(0);
  assert.deepEqual(events, []);
  h.tick(100); home.handleNavTap(0);
  home.tab = 1; home.handleNavTap(1); h.tick(100); home.handleNavTap(1);
  home.tab = 2; home.handleNavTap(2); h.tick(100); home.handleNavTap(2);
  home.tab = 3; home.favoritesOpen = true; home.handleNavTap(3); h.tick(100); home.handleNavTap(3);
  assert.equal(home.categoryScrollTopKey, 1);
  assert.deepEqual(events, [['catalog', 'top'], ['downloads', 'top'], ['favorites', 'top']]);
});
