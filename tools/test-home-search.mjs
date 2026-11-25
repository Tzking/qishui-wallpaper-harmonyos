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
const methods = ['catalogUrl', 'queueCollect', 'evaluateCatalog', 'navigateCatalog', 'onServiceLoaded',
  'resetCatalog', 'submitSearch', 'clearSearch', 'chooseCategory', 'collect', 'refreshCatalog',
  'loadMore', 'visibleItems', 'selectTab', 'onBackPress', 'closePortal', 'openOriginal', 'rememberOriginal', 'favorite'];
const js = stripTypeScriptTypes(`class HomeHarness { ${methods.map(method).join('\n')} }`, { mode: 'transform' });
// Service scripts have their own DOM tests. Here a bridge labels script requests and supplies page responses.
const SiteSearch = {
  normalize: value => value.trim(),
  url: value => `https://qishuibizhi.com/search?word=${encodeURIComponent(value)}`,
  prepareScript: value => `search:prepare:${value}`,
  extractionScript: value => `search:extract:${value}`
};
const SiteCatalog = {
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
  const Home = new Function('SiteSearch', 'SiteCatalog', 'PreferencesStore', 'OriginalFileDownload', 'setTimeout', 'clearTimeout', 'Date', `${js}; return HomeHarness;`)(
    SiteSearch, SiteCatalog, store, options.downloader || { save: async () => {} }, setTimer, clearTimer, { now: () => now });
  const home = new Home();
  Object.assign(home, {
    alive: true, serviceAttached: true, portalOpen: false, originalBusy: false, portalClosing: false,
    collecting: false, accountRefreshing: false, favoriteBusy: false, catalogGeneration: 0, searchEmptySince: 0, searchTerm: '', keyword: '', searchResults: [],
    tab: 0, category: '手机壁纸', filter: '全部', items: [], favorites: [],
    catalogLoading: true, catalogError: false, hasMore: true, timer: -1,
    portalUrl: 'https://qishuibizhi.com/', stopped: 0, messages: [],
    searchController: { stopEditing() { home.stopped++; } },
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
  home.favorites = [portrait, landscape, square]; home.tab = 1; home.keyword = ' blue '; home.searchTerm = 'committed';
  home.filter = '竖屏'; assert.deepEqual(home.visibleItems(), [portrait]);
  home.filter = '横屏'; assert.deepEqual(home.visibleItems(), [landscape, square]);
  home.filter = '全部'; home.keyword = '  头像 '; assert.deepEqual(home.visibleItems(), [square]);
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
  home.tab = 1; home.submitSearch('收藏完成');
  assert.equal(home.keyword, '收藏完成'); assert.equal(home.searchTerm, 'fallback');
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
  const page = source.slice(source.indexOf('  private CollectionPage()'), source.indexOf('  private CollectionFooter()'));
  assert.doesNotMatch(page, /\.enabled\(/, 'Search, clear, categories and return remain clickable for busy feedback');
  assert.match(page, /onSubmit\(\(_enterKey: EnterKeyType, event\?: SubmitEvent\) => this\.submitSearch\(event\?\.text\)\)/);
  assert.match(page, /this\.CatalogRefreshButton\(\)/);
  const refresh = source.slice(source.indexOf('  private CatalogRefreshButton()'), source.indexOf('  private SectionTitle('));
  assert.match(refresh, /if \(this\.catalogLoading\)[\s\S]*LoadingProgress\(\)/);
  assert.match(refresh, /hitTestBehavior\(HitTestMode\.None\)/);
  assert.match(refresh, /onClick\(\(\) => this\.refreshCatalog\(\)\)/);
  assert.match(source, /Button\(count === 0 \? '自适应'[\s\S]*?fontSize\(13\)\s*\.padding\(\{ left: 4, right: 4 \}\)/);
  assert.match(source, /Button\(mode === 'system' \? '跟随系统'[\s\S]*?fontSize\(13\)\.padding\(\{ left: 4, right: 4 \}\)/);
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

test('system back from favorites restores the submitted discovery query', () => {
  const { home } = harness();
  home.tab = 1; home.keyword = '本地收藏'; home.searchTerm = '风景'; home.filePreview = ''; home.detailOpen = false;
  assert.equal(home.onBackPress(), true);
  assert.equal(home.tab, 0); assert.equal(home.keyword, '风景'); assert.equal(home.filter, '全部');
});

test('switching tabs preserves the submitted search and restores it instead of the unfinished draft', () => {
  const { home } = harness();
  home.searchTerm = '已提交'; home.keyword = '未提交'; home.searchResults = [wallpaper('result')];
  home.selectTab(1); assert.equal(home.keyword, ''); home.keyword = '收藏输入'; home.filter = '竖屏';
  home.selectTab(0); assert.equal(home.keyword, '已提交'); assert.equal(home.filter, '全部');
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

test('current catalog leads a full old cache, deduplicates it and preserves favorites while persisting at most 500 entries', async () => {
  let response = payload([wallpaper('fresh'), wallpaper('old-250', { title: 'current title' }), wallpaper('fresh', { title: 'latest fresh' })]);
  const h = harness({ evaluate: async () => response });
  const favorites = [wallpaper('favorite')]; h.home.favorites = favorites;
  h.home.items = Array.from({ length: 500 }, (_, i) => wallpaper(`old-${i}`));
  h.home.items[250].originalUrl = 'https://images.example.test/legacy.png';
  // A duplicate persisted in an old cache must not consume a retained slot.
  h.home.items[499] = { ...h.home.items[0] };
  await h.home.collect(0);
  assert.equal(h.home.items.length, 500);
  assert.deepEqual(h.home.items.slice(0, 4).map(item => item.id), ['fresh', 'old-250', 'old-0', 'old-1']);
  assert.equal(h.home.items[0].title, 'latest fresh'); assert.equal(h.home.items[1].title, 'current title');
  assert.equal(h.home.items[1].originalUrl, 'https://images.example.test/legacy.png');
  assert.equal(new Set(h.home.items.map(item => item.id)).size, 500);
  assert.deepEqual(h.cached.at(-1), h.home.items); assert.equal(h.home.favorites, favorites);
  response = payload([wallpaper('next-current'), wallpaper('fresh', { title: 'refreshed' })]);
  await h.home.collect(1);
  assert.deepEqual(h.home.items.slice(0, 4).map(item => item.id), ['next-current', 'fresh', 'old-250', 'old-0']);
  assert.equal(h.home.items.length, 500); assert.equal(h.home.items[1].title, 'refreshed');
  assert.deepEqual(h.cached.at(-1), h.home.items);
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
    requestWebsiteDownload: async () => true, waitDownload: () => completion.promise,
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
