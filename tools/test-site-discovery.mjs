import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
import vm from 'node:vm';

// Load the shipping ArkTS classes, including the nested SiteCatalog extractor.
// No browser, installed packages, generated copy of the service, or network is used.
const sources = ['models/Wallpaper', 'models/SiteDiscoveryData', 'services/SiteCatalog', 'services/SiteDiscovery']
  .map(name => readFileSync(new URL(`../entry/src/main/ets/${name}.ets`, import.meta.url), 'utf8'))
  .join('\n').replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+(?=class\b)/g, '');
const serviceContext = vm.createContext({});
vm.runInContext(`${stripTypeScriptTypes(sources, { mode: 'transform' })}\nthis.service = SiteDiscovery;`, serviceContext);
const service = serviceContext.service;
const origin = 'https://qishuibizhi.com';
const overviewUrl = `${origin}/discover?discover=category`;
const resultsUrl = new URL(`${origin}/category?kind=image&channel=phone&sort=latest&tag=大海`).href;

// A deliberately small DOM fixture: selectors map to fixture nodes. Unknown
// selectors fail loudly so a production selector change cannot silently pass.
function node(text = '', attrs = {}, queries = {}) {
  return {
    textContent: text, attrs, queries, disabled: false, hidden: false, isConnected: true,
    style: { display: 'block', visibility: 'visible' }, clicks: 0,
    getAttribute(key) { return this.attrs[key] ?? null; },
    setAttribute(key, value) { this.attrs[key] = String(value); },
    removeAttribute(key) { delete this.attrs[key]; },
    classList: { contains: name => (attrs.class || '').split(/\s+/).includes(name) },
    getClientRects() { return this.hidden || this.style.display === 'none' ? [] : [{}]; },
    querySelectorAll(selector) {
      assert.ok(Object.hasOwn(this.queries, selector), `unmapped fixture selector: ${selector}`);
      const value = this.queries[selector]; return typeof value === 'function' ? value() : value;
    },
    querySelector(selector) { return this.querySelectorAll(selector)[0] || null; },
    matches() { return false; }, closest() { return null; },
    click() { this.clicks++; this.onClick?.(); }
  };
}
function environment(url, document) {
  const window = { popupCalls: 0, open() { window.popupCalls++; return {}; } };
  const context = vm.createContext({ document, window, URL, location: new URL(url), getComputedStyle: n => n.style });
  return { context, document, window, run: script => vm.runInContext(script, context) };
}
const extract = f => JSON.parse(f.run(service.extractionScript()));
const action = (f, control, url = f.context.location.href) => JSON.parse(f.run(service.actionScript(control.key, control.label, url)));
const cardAction = (f, thumbnail, name, url = f.context.location.href) => f.run(service.cardActionScript(thumbnail, name, url));
function overview() {
  const groups = Array.from({ length: 4 }, (_, i) => {
    const title = `动态组 ${i}`;
    const cards = Array.from({ length: i + 1 }, (_, j) => {
      const label = `动态子类 ${i}/${j}`;
      const card = node('', {}, { '.discover-category-title': [node(label)], img: j ? [node('', { src: `https://images.example/group-${i}-${j}.jpg` })] : [] });
      card.onClick = () => f.window.open(`/category?kind=${['image', 'video', 'wide', 'brand'][i]}&channel=phone&sort=recommend&tag=${encodeURIComponent(label)}`);
      return card;
    });
    const all = node('查看全部', {}, { '.discover-category-title': [] });
    all.onClick = () => f.window.open(`/category?kind=${['image', 'video', 'wide', 'brand'][i]}&channel=phone&sort=recommend`);
    return node('', { 'aria-label': title }, { 'h2,h3': [node(title)], 'button.text-link': [all], 'button.discover-category-card': cards });
  });
  const document = node('', {}, { '.discovery-tabs [aria-selected="true"]': [node('分类')], 'section.discover-section': groups });
  const f = environment(overviewUrl, document);
  return Object.assign(f, { groups });
}
function results() {
  const channels = [node('图片', { 'aria-selected': 'true' }, { '.discover-category-title': [] }), node('电脑壁纸', {}, { '.discover-category-title': [] }), node('视频', {}, { '.discover-category-title': [] })];
  channels.forEach(tab => { tab.onClick = () => channels.forEach(n => n.setAttribute('aria-selected', String(n === tab))); });
  const rows = ['分类', '细分', '排序'].map((label, i) => {
    const options = [node(['风景', '大海', '最新'][i], { class: 'selected' }, { '.discover-category-title': [] }), node(`备选${i}`, {}, { '.discover-category-title': [] })];
    options.forEach(option => { option.onClick = () => options.forEach(n => n.attrs.class = n === option ? 'selected' : ''); });
    return node('', {}, { '.filter-label': [node(label)], '.filter-options button': options });
  });
  const cards = ['video', 'image', 'wide', 'brand'].map((kind, i) => {
    const image = node('', { src: `https://images.example/poster-${i}.jpg`, alt: `实际图片${i}` });
    image.src = image.attrs.src; image.currentSrc = image.src;
    const select = node('', { role: 'checkbox', 'aria-checked': 'false' });
    select.onClick = () => select.setAttribute('aria-checked', String(select.getAttribute('aria-checked') !== 'true'));
    const save = node('', { 'aria-pressed': 'false' });
    save.onClick = () => save.setAttribute('aria-pressed', String(save.getAttribute('aria-pressed') !== 'true'));
    const card = node('', { 'data-kind': kind, 'data-id': `card-${i}` }, {
      img: [image], '.resolution': [node('1920 × 1080')], 'a[href]': [],
      '.card-caption, figcaption, h2, h3, [class*="title"]': [],
      '.card-image-button': [select], '.card-image-button[role="checkbox"]': () => select.getAttribute('role') === 'checkbox' ? [select] : [], '.save-button': [save]
    });
    return card;
  });
  const entry = node('下载', { 'aria-pressed': 'false' }, { '.discover-category-title': [] });
  entry.onClick = () => { const enabled = entry.getAttribute('aria-pressed') !== 'true'; entry.setAttribute('aria-pressed', String(enabled)); entry.textContent = enabled ? '取消' : '下载'; };
  const all = node('全选', {}, { '.discover-category-title': [] });
  all.onClick = () => cards.forEach(c => c.querySelector('.card-image-button').setAttribute('aria-checked', 'true'));
  const bar = node('', {}, { button: [all, node('清空选择', {}, { '.discover-category-title': [] })] });
  bar.parentElement = node('已选 0 项');
  const more = node('继续向下浏览'); more.matches = selector => selector === '.load-more, a[rel="next"]';
  const loading = node('加载中'), empty = node('暂无壁纸'), notice = node('');
  loading.style.display = empty.style.display = 'none';
  const document = node('', {}, {
    '.gallery-tabs button[role="tab"]': channels, '.filter-row': rows, '.wallpaper-card': cards,
    '.home-tabs button[role="tab"][aria-selected="true"], .gallery-tabs [aria-selected="true"], .gallery-tabs .active, .home-tabs .active, .gallery-tabs button.active': () => channels.filter(n => n.getAttribute('aria-selected') === 'true'),
    '.batch-selection-entry': [entry], '.batch-download-actions': [bar],
    '.load-more, button, a[rel="next"]': [more], '.load-more': [more],
    '.feed-section [aria-busy="true"], .feed-section .loading-state, .feed-section .feed-loading, .feed-section .loading-spinner': [loading],
    '.feed-section .empty-state, .feed-section .empty-message, .feed-section .feed-empty[role="status"]': [empty], '[role="alert"], .toast, .batch-download-status': [notice]
  });
  return Object.assign(environment(resultsUrl, document), { channels, rows, cards, entry, all, bar, more, loading, empty, notice });
}

test('overview reads four dynamic groups, omits remote covers and preserves every destination', () => {
  const f = overview(), snapshot = extract(f);
  assert.equal(snapshot.ready, true); assert.equal(snapshot.mode, 'overview'); assert.equal(snapshot.groups.length, 4);
  snapshot.groups.forEach((group, i) => {
    assert.equal(group.label, `动态组 ${i}`); assert.equal(group.cards.length, i + 1);
    assert.equal(group.all.key, `all:${i}`); assert.equal(group.cards[0].thumbnail, '');
    for (const [j, control] of group.cards.entries()) {
      assert.equal(control.key, `category:${i}:${j}`); assert.equal(control.label, `动态子类 ${i}/${j}`);
      assert.equal(control.thumbnail, '');
      const captured = action(f, control); assert.equal(captured.ok, true); assert.equal(new URL(captured.url).searchParams.get('tag'), control.label);
    }
    assert.equal(action(f, group.all).ok, true);
  });
  assert.equal(f.window.popupCalls, 0);
});

test('overview requires the actual selected category tab and nonempty groups', () => {
  const f = overview(); f.document.queries['.discovery-tabs [aria-selected="true"]'][0].textContent = '推荐';
  assert.equal(extract(f).ready, false);
  f.document.queries['.discovery-tabs [aria-selected="true"]'][0].textContent = '分类';
  f.document.queries['section.discover-section'] = []; assert.equal(extract(f).ready, false);
});

for (const href of ['http://qishuibizhi.com/category', 'https://qishuibizhi.com:444/category', 'https://user:pass@qishuibizhi.com/category', 'https://qishuibizhi.com.evil.example/category', 'https://qishuibizhi.com@evil.example/category', 'https://evil.example@qishuibizhi.com/category']) {
  test(`all generated entry points reject untrusted source ${href}`, () => {
    const f = results(); f.context.location = new URL(href);
    assert.equal(extract(f).ready, false);
    assert.equal(action(f, { key: 'channel:0', label: '图片' }).ok, false);
    assert.equal(cardAction(f, f.cards[0].querySelector('img').src, 'save'), false);
    assert.equal(f.run(service.clearScript(href)), '');
    assert.equal(f.channels[0].clicks, 0); assert.equal(f.cards[0].querySelector('.save-button').clicks, 0);
  });
}

test('capture rejects forbidden destination routes, origins, credentials, fragments and unknown params', () => {
  const f = overview(), control = extract(f).groups[0].cards[0], card = f.groups[0].querySelectorAll('button.discover-category-card')[0], original = f.window.open;
  const valid = '/category?kind=image&channel=phone&sort=recommend';
  for (const destination of [valid + '&token=secret', valid + '&redirect=elsewhere', valid + '#fragment', valid.replace('image', 'audio'), valid.replace('phone', 'other'), valid.replace('recommend', 'invalid'), valid.replace('/category', '/download'), `https://user:pass@qishuibizhi.com${valid}`, `https://qishuibizhi.com:444${valid}`, `https://qishuibizhi.com.evil.example${valid}`, `https://qishuibizhi.com@evil.example${valid}`]) {
    card.onClick = () => f.window.open(destination);
    assert.equal(action(f, control).ok, false, destination); assert.equal(f.window.open, original);
  }
  assert.equal(f.window.popupCalls, 0);
});

test('window.open is restored after success, no capture, and a throwing site click', () => {
  const f = overview(), control = extract(f).groups[0].all, button = f.groups[0].querySelector('button.text-link'), original = f.window.open;
  assert.equal(action(f, control).ok, true); assert.equal(f.window.open, original);
  button.onClick = () => {}; assert.equal(action(f, control).ok, false); assert.equal(f.window.open, original);
  button.onClick = () => { f.window.open('/category?kind=image&channel=phone&sort=latest'); throw Error('site handler failed'); };
  assert.throws(() => action(f, control), /site handler failed/); assert.equal(f.window.open, original); assert.equal(f.window.popupCalls, 0);
});

test('stale URL, replaced label, missing index and disabled controls do not click', () => {
  for (const f of [overview(), results()]) {
    const control = f.groups ? extract(f).groups[0].all : extract(f).channels[0];
    const target = f.groups ? f.groups[0].querySelector('button.text-link') : f.channels[0];
    assert.equal(action(f, control, f.context.location.href + '&stale=1').ok, false);
    assert.equal(action(f, { ...control, label: '换位标签' }).ok, false);
    assert.equal(action(f, { key: 'category:99:99', label: 'missing' }).ok, false);
    target.disabled = true; assert.equal(action(f, control).ok, false); assert.equal(target.clicks, 0);
  }
});

test('category channels and filter rows retain DOM ordering, selection and indexed actions', () => {
  const f = results(), snapshot = extract(f);
  assert.equal(snapshot.ready, true); assert.equal(snapshot.mode, 'results');
  assert.deepEqual(snapshot.channels.map(c => [c.key, c.label, c.selected]), [['channel:0', '图片', true], ['channel:1', '电脑壁纸', false], ['channel:2', '视频', false]]);
  assert.deepEqual(snapshot.filters.map(r => r.label), ['分类', '细分', '排序']);
  for (const [i, row] of snapshot.filters.entries()) {
    assert.equal(row.options[0].selected, true); assert.equal(row.options[1].key, `filter:${i}:1`);
    assert.equal(action(f, row.options[1]).ok, true); assert.equal(extract(f).filters[i].options[1].selected, true);
  }
  assert.equal(action(f, snapshot.channels[1]).ok, true); assert.equal(extract(f).channels[1].selected, true);
});

test('actual nested catalog preserves video poster separation, dimensions and normalized media kinds', () => {
  const f = results(), snapshot = extract(f);
  assert.equal(snapshot.items.length, 4);
  assert.deepEqual(snapshot.items.map(i => i.mediaKind), ['video', 'image', 'image', 'image']);
  assert.deepEqual(snapshot.items.map(i => i.category), ['视频', '手机壁纸', '手机壁纸', '手机壁纸']);
  for (const [i, item] of snapshot.items.entries()) {
    assert.equal(item.thumbnail, `https://images.example/poster-${i}.jpg`); assert.equal(item.title, `实际图片${i}`);
    assert.equal(item.mediaUrl, ''); assert.equal(item.originalUrl, undefined); assert.equal(item.url, resultsUrl);
    assert.equal(item.width, 1920); assert.equal(item.height, 1080);
  }
  action(f, snapshot.channels[1]); assert.equal(extract(f).items[1].category, '电脑壁纸');
});

test('batch entry, checkbox selection, select all and saved status execute real card actions', () => {
  const f = results(); assert.equal(extract(f).batch, false);
  assert.equal(action(f, { key: 'batch-entry:0', label: '下载' }).ok, true); assert.equal(extract(f).batch, true);
  const first = extract(f).items[0];
  assert.equal(cardAction(f, first.thumbnail, 'select'), true); assert.equal(extract(f).items[0].selected, true);
  assert.equal(cardAction(f, first.thumbnail, 'save'), true); assert.equal(extract(f).items[0].saved, true);
  assert.equal(action(f, extract(f).batchActions[0]).ok, true); assert.ok(extract(f).items.every(i => i.selected));
  f.bar.parentElement.textContent = '已选 4 项'; assert.equal(extract(f).batchCount, '已选 4 项');
  assert.equal(action(f, { key: 'batch-entry:0', label: '取消' }).ok, true); assert.equal(extract(f).batch, false);
});

test('card actions reject stale source, missing card, unknown action and disabled/non-checkbox controls', () => {
  const f = results(), thumbnail = extract(f).items[0].thumbnail, select = f.cards[0].querySelector('.card-image-button'), save = f.cards[0].querySelector('.save-button');
  assert.equal(cardAction(f, thumbnail, 'save', resultsUrl + '&stale=1'), false);
  assert.equal(cardAction(f, 'https://images.example/missing.jpg', 'save'), false);
  assert.equal(cardAction(f, thumbnail, 'download'), false);
  save.disabled = true; assert.equal(cardAction(f, thumbnail, 'save'), false);
  select.disabled = true; assert.equal(cardAction(f, thumbnail, 'select'), false);
  select.disabled = false; select.setAttribute('role', 'button'); assert.equal(cardAction(f, thumbnail, 'select'), false);
  assert.equal(save.clicks + select.clicks, 0);
});

for (const changed of ['selected', 'saved', 'batch', 'batchCount', 'hasMore', 'notice']) {
  test(`signature changes when only ${changed} changes`, () => {
    const f = results(), before = extract(f).signature;
    if (changed === 'selected') f.cards[0].querySelector('.card-image-button').setAttribute('aria-checked', 'true');
    if (changed === 'saved') f.cards[0].querySelector('.save-button').setAttribute('aria-pressed', 'true');
    if (changed === 'batch') f.entry.setAttribute('aria-pressed', 'true');
    if (changed === 'batchCount') f.bar.parentElement.textContent = '已选 2 项';
    if (changed === 'hasMore') f.more.disabled = true;
    if (changed === 'notice') f.notice.textContent = '请选择至少一项';
    assert.notEqual(extract(f).signature, before);
  });
}

test('hidden loading and empty nodes do not block ready; visible loading and empty are reflected', () => {
  const f = results(); assert.equal(extract(f).loading, false); assert.equal(extract(f).empty, false); assert.equal(extract(f).ready, true);
  f.loading.style.display = 'block'; assert.equal(extract(f).loading, true); assert.equal(extract(f).ready, false);
  f.loading.style.visibility = 'hidden'; assert.equal(extract(f).loading, false);
  f.empty.style.display = 'block'; f.empty.hidden = true; assert.equal(extract(f).empty, false);
  f.empty.hidden = false; f.empty.setAttribute('aria-hidden', 'true'); assert.equal(extract(f).empty, false);
  f.empty.setAttribute('aria-hidden', 'false'); f.document.queries['.wallpaper-card'] = [];
  f.document.queries['.wallpaper-grid img, .feed-grid img, .feed-masonry img'] = [];
  assert.equal(extract(f).empty, true); assert.equal(extract(f).ready, true); assert.equal(extract(f).items.length, 0);
});

test('clear removes only tag, retains sort/channel/kind, and refuses stale or wrong routes', () => {
  const f = results(), cleaned = new URL(f.run(service.clearScript(resultsUrl)));
  assert.equal(cleaned.searchParams.has('tag'), false); assert.equal(cleaned.searchParams.get('sort'), 'latest');
  assert.equal(cleaned.searchParams.get('kind'), 'image'); assert.equal(cleaned.searchParams.get('channel'), 'phone');
  assert.equal(f.run(service.clearScript(resultsUrl + '&stale=1')), '');
  f.context.location = new URL(overviewUrl); assert.equal(f.run(service.clearScript(overviewUrl)), '');
});

test('ArkWeb parse accepts direct and JSON-quoted results and returns model defaults on errors', () => {
  const snapshot = extract(results()), captured = action(overview(), { key: 'all:0', label: '查看全部' });
  for (const wrap of [value => JSON.stringify(value), value => JSON.stringify(JSON.stringify(value))]) {
    assert.equal(service.parse(wrap(snapshot)).items.length, 4); assert.equal(service.parse(wrap(snapshot)).url, resultsUrl);
    assert.equal(service.parseAction(wrap(captured)).ok, true); assert.equal(service.parseAction(wrap(captured)).url, captured.url);
  }
  for (const raw of ['', 'undefined', '{broken', '"unterminated']) {
    assert.equal(service.parse(raw).ready, false); assert.equal(service.parse(raw).items.length, 0);
    assert.equal(service.parseAction(raw).ok, false); assert.equal(service.parseAction(raw).url, '');
  }
});
