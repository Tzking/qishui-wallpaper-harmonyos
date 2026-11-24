// Exercises the real LazyForEach data source without an ArkUI runtime.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/models/WallpaperDataSource.ets', import.meta.url), 'utf8')
  .replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+(?=class\b)/g, '');
const javascript = stripTypeScriptTypes(source, { mode: 'transform', sourceUrl: 'wallpaper-data-source.ts' });
const WallpaperDataSource = new Function(`${javascript}\nreturn WallpaperDataSource;`)();
const item = (id, title = id) => ({ id, title, thumbnail: `https://images.example/${id}.jpg`,
  url: 'https://qishuibizhi.com/', category: '手机壁纸', width: 1000, height: 2000 });

function setup() {
  const data = new WallpaperDataSource();
  const events = [];
  const listener = { onDataReloaded: () => events.push(['reload']),
    onDataAdd: i => events.push(['add', i]), onDataDelete: i => events.push(['delete', i]),
    onDataChange: i => events.push(['change', i]) };
  data.registerDataChangeListener(listener);
  return { data, events, listener };
}

test('pagination appends preserve existing keys and use granular notifications', () => {
  const { data, events } = setup();
  const counts = [];
  data.registerDataChangeListener({ onDataAdd: () => counts.push(data.totalCount()) });
  data.update([item('a'), item('b')]);
  assert.deepEqual(counts, [1, 2]);
  assert.equal(data.totalCount(), 2);
  events.length = 0;
  data.update([item('a'), item('b'), item('c'), item('d')]);
  assert.deepEqual(events, [['add', 2], ['add', 3]]);
  assert.equal(data.getData(0).id, 'a');
  assert.equal(data.getData(3).id, 'd');
});

test('identical polls avoid invalidating visible image components', () => {
  const { data, events } = setup();
  data.update([item('a')]);
  events.length = 0;
  data.update([item('a')]);
  assert.deepEqual(events, []);
});

test('same-key metadata refresh updates only the changed card', () => {
  const { data, events } = setup();
  data.update([item('a'), item('b')]);
  events.length = 0;
  data.update([item('a'), { ...item('b'), thumbnail: 'https://images.example/new.jpg' }]);
  assert.deepEqual(events, [['change', 1]]);
  assert.equal(data.getData(1).thumbnail, 'https://images.example/new.jpg');
});

test('search/category/reordering reload without exposing stale positions', () => {
  const { data, events } = setup();
  data.update([item('a'), item('b'), item('c')]);
  events.length = 0;
  data.update([item('c'), item('a')]);
  assert.deepEqual(events, [['reload']]);
  assert.equal(data.totalCount(), 2);
  assert.equal(data.getData(0).id, 'c');
});

test('removing a suffix sends descending indices including clear-to-empty', () => {
  const { data, events } = setup();
  data.update([item('a'), item('b'), item('c')]);
  events.length = 0;
  data.update([item('a')]);
  assert.deepEqual(events, [['delete', 2], ['delete', 1]]);
  events.length = 0;
  data.update([]);
  assert.deepEqual(events, [['delete', 0]]);
  assert.equal(data.totalCount(), 0);
});

test('data source owns its array and unregisters listeners safely', () => {
  const { data, events, listener } = setup();
  data.registerDataChangeListener(listener);
  const input = [item('a')];
  data.update(input);
  input.push(item('b'));
  assert.equal(data.totalCount(), 1);
  assert.deepEqual(events, [['add', 0]]);
  data.unregisterDataChangeListener(listener);
  data.unregisterDataChangeListener(listener);
  data.update([item('b')]);
  assert.deepEqual(events, [['add', 0]]);
});
