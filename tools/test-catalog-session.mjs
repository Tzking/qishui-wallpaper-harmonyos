import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
import vm from 'node:vm';

const base = '../entry/src/main/ets/';
const sources = ['models/Wallpaper', 'models/CatalogSession', 'models/WallpaperDataSource', 'services/SiteCatalog']
  .map(name => readFileSync(new URL(`${base}${name}.ets`, import.meta.url), 'utf8'))
  .join('\n').replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+(?=class\b)/g, '');
const js = stripTypeScriptTypes(sources, { mode: 'transform' });
const { CatalogSession, WallpaperDataSource, SiteCatalog } = new Function(`${js}; return { CatalogSession, WallpaperDataSource, SiteCatalog };`)();
const item = (id, values = {}) => ({ id: String(id), title: String(id), thumbnail: `https://images.example/${id}.jpg`, url: 'https://qishuibizhi.com/', category: '手机壁纸', width: 1000, height: 2000, ...values });

function sourceEvents() {
  const source = new WallpaperDataSource(), events = [];
  source.registerDataChangeListener({ onDataReloaded: () => events.push(['reload']), onDataAdd: i => events.push(['add', i]), onDataChange: i => events.push(['change', i]), onDataDelete: i => events.push(['delete', i]) });
  return { source, events };
}

test('sliding last-300 DOM windows append without moving the anchor or reloading the source', () => {
  const session = new CatalogSession(), { source, events } = sourceEvents();
  source.update(session.merge('手机壁纸', Array.from({ length: 300 }, (_, i) => item(i))).items);
  events.length = 0;
  source.update(session.merge('手机壁纸', Array.from({ length: 300 }, (_, i) => item(i + 1))).items);
  assert.equal(source.getData(0).id, '0');
  assert.equal(source.totalCount(), 301);
  assert.deepEqual(events, [['add', 300]]);
  source.update(session.merge('手机壁纸', [item(12, { title: 'updated' })]).items);
  assert.deepEqual(events.at(-1), ['change', 12]);
});

test('first live data replaces a persisted seed once and preserves a known original URL', () => {
  const session = new CatalogSession();
  session.get('手机壁纸', [item('cached'), item('same', { originalUrl: 'https://images.example/original.jpg' }), item('desktop', { category: '电脑壁纸' })]);
  assert.equal(session.get('手机壁纸').items.length, 2);
  let state = session.merge('手机壁纸', [item('same'), item('fresh')]);
  assert.deepEqual(state.items.map(i => i.id), ['same', 'fresh']);
  assert.equal(state.items[0].originalUrl, 'https://images.example/original.jpg');
  state = session.merge('手机壁纸', [item('new'), item('same', { title: 'new title' })]);
  assert.deepEqual(state.items.map(i => i.id), ['same', 'fresh', 'new']);
});

test('active lists cross 500 without eviction and the explicit session cap stops pagination', () => {
  const session = new CatalogSession();
  let state = session.merge('手机壁纸', Array.from({ length: 501 }, (_, i) => item(i)));
  assert.equal(state.items[0].id, '0'); assert.equal(state.items.length, 501);
  assert.equal(session.cached().length, 500); assert.equal(state.items[0].id, '0');
  state = session.merge('手机壁纸', Array.from({ length: 2100 }, (_, i) => item(i)));
  assert.equal(state.items.length, 2000); assert.equal(state.hasMore, false); assert.equal(state.items[0].id, '0');
  assert.deepEqual(session.cached(0), []);
});

test('channels and searches retain independent order and reset is an explicit boundary', () => {
  const session = new CatalogSession();
  session.switch('手机壁纸', [item('seed')]);
  session.merge('手机壁纸', [item('phone')]);
  session.merge('电脑壁纸', [item('desktop', { category: '电脑壁纸' })], false);
  session.get('search:x', [item('known', { originalUrl: 'https://images.example/o.jpg' })]);
  session.merge('search:x', [item('known')]);
  assert.equal(session.get('search:x').items[0].originalUrl, 'https://images.example/o.jpg');
  assert.equal(session.switch('手机壁纸').items[0].id, 'phone');
  assert.equal(session.get('电脑壁纸').hasMore, false);
  session.reset('手机壁纸'); session.merge('手机壁纸', [], false);
  assert.equal(session.get('手机壁纸').empty, true);
  assert.equal(session.get('电脑壁纸').items[0].id, 'desktop');
});

function node(text = '', attrs = {}) {
  return { textContent: text, isConnected: true, hidden: false, disabled: false,
    getAttribute: key => attrs[key] ?? null, setAttribute: (key, value) => { attrs[key] = value; }, removeAttribute: key => { delete attrs[key]; },
    getClientRects: () => [{}], matches: () => false, querySelector: () => null };
}
function fixture() {
  const attributes = { 'aria-selected': 'false' }, tab = node('电脑壁纸', attributes), root = node();
  const image = node('', { src: 'https://images.example/old.jpg', alt: 'old', width: '1920', height: '1080' });
  image.closest = () => null; image.currentSrc = '';
  const card = node('1920 × 1080', { 'data-id': 'old' });
  card.querySelector = selector => selector === 'img' ? image : selector === '.resolution' ? node('1920 × 1080') : null;
  let cards = [card], busy = [], empties = [], selected = node('手机壁纸'), clicks = 0;
  tab.click = () => { clicks++; attributes['aria-selected'] = 'true'; selected = tab; };
  const document = { documentElement: root,
    querySelector: () => selected,
    querySelectorAll: selector => {
      if (selector === '.home-tabs button[role="tab"]') return [tab];
      if (selector === '.wallpaper-card') return cards;
      if (selector === '.wallpaper-card img') return cards.length ? [image] : [];
      if (selector.includes('[aria-busy="true"]')) return busy;
      if (selector.includes('.feed-empty')) return empties;
      return [];
    } };
  const context = { document, location: new URL('https://qishuibizhi.com/'), URL, getComputedStyle: () => ({ display: 'block', visibility: 'visible' }) };
  return { context, tab, attributes, image, root, get clicks() { return clicks; }, busy: value => { busy = value; }, empty: () => { cards = []; empties = [node('暂无壁纸')]; } };
}
const extract = f => JSON.parse(vm.runInNewContext(SiteCatalog.extractionScript('电脑壁纸'), f.context));
const prepare = f => vm.runInNewContext(SiteCatalog.categoryScript('电脑壁纸'), f.context);

test('homepage identity accepts public channel URLs and rejects other routes and origins', () => {
  for (const href of [
    'https://qishuibizhi.com/',
    'https://qishuibizhi.com/?sort=recommend&channel=phone',
    'https://qishuibizhi.com/?sort=recommend&kind=wide&channel=desktop',
    'https://qishuibizhi.com/?sort=recommend&kind=avatar&channel=phone#top'
  ]) assert.equal(SiteCatalog.isHomeUrl(href), true, href);
  for (const href of [
    'https://qishuibizhi.com/search?keyword=cat',
    'https://qishuibizhi.com/category',
    'https://qishuibizhi.com:8443/',
    'https://visitor@qishuibizhi.com/',
    'https://qishuibizhi.com.example/',
    'http://qishuibizhi.com/'
  ]) assert.equal(SiteCatalog.isHomeUrl(href), false, href);
});

test('category preparation rejects missing readiness, disabled controls and noncanonical origins', () => {
  for (const href of ['https://name@qishuibizhi.com/', 'https://qishuibizhi.com:8443/', 'https://qishuibizhi.com/search', 'http://qishuibizhi.com/']) {
    const f = fixture(); f.context.location = new URL(href);
    assert.equal(prepare(f), false); assert.equal(extract(f).matched, false);
  }
  const f = fixture(); assert.equal(extract(f).matched, false);
  f.tab.disabled = true; assert.equal(prepare(f), false); assert.equal(f.clicks, 0);
  f.tab.disabled = false; f.attributes['aria-disabled'] = 'true'; assert.equal(prepare(f), false);
});

test('selected tab with unchanged old cards stays loading until new rendered content arrives', () => {
  const f = fixture(); assert.equal(prepare(f), true); assert.equal(f.clicks, 1);
  assert.equal(extract(f).loading, true); assert.equal(extract(f).items.length, 0);
  assert.equal(prepare(f), true); assert.equal(f.clicks, 1);
  f.image.getAttribute = key => ({ src: 'https://images.example/new.jpg', alt: 'new' }[key] ?? null);
  f.busy([node('加载中')]); assert.equal(extract(f).loading, true);
  f.busy([]); const result = extract(f);
  assert.equal(result.loading, false); assert.equal(result.matched, true); assert.equal(result.items.length, 1);
  assert.equal(result.items[0].category, '电脑壁纸');
});

test('a matched explicit empty settles without inventing items; skeleton loading suppresses empty', () => {
  const f = fixture(); prepare(f); f.empty(); f.busy([node('加载中')]);
  assert.equal(extract(f).empty, false);
  f.busy([]); const result = extract(f);
  assert.equal(result.empty, true); assert.equal(result.loading, false); assert.equal(result.matched, true);
});
