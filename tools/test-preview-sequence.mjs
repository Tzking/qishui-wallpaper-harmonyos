import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const base = '../entry/src/main/ets/';
const wallpaper = readFileSync(new URL(`${base}models/Wallpaper.ets`, import.meta.url), 'utf8')
  .replace(/\bexport\s+/g, '');
const sequence = readFileSync(new URL(`${base}models/PreviewSequence.ets`, import.meta.url), 'utf8')
  .replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+/g, '');
const js = stripTypeScriptTypes(`${wallpaper}\n${sequence}`, { mode: 'transform' });
const { Wallpaper, buildPreviewSequence, previewNeighbour, previewItemKey, PREVIEW_SEQUENCE_LIMIT } =
  new Function(`${js}\nreturn { Wallpaper, buildPreviewSequence, previewNeighbour, previewItemKey, PREVIEW_SEQUENCE_LIMIT };`)();

const item = (id, values = {}) => Object.assign(new Wallpaper(), {
  id: String(id), title: String(id), thumbnail: `https://img.example/${id}.jpg`,
  url: 'https://qishuibizhi.com/', category: '手机壁纸', width: 1000, height: 2000, ...values
});

test('ordered snapshot keeps entry tap position and neighbour order', () => {
  const list = [item('a'), item('b'), item('c'), item('d')];
  const built = buildPreviewSequence(list, item('c'), 'discover');
  assert.deepEqual(built.items.map(i => i.id), ['a', 'b', 'c', 'd']);
  assert.equal(built.index, 2);
  assert.equal(built.truncated, false);
  assert.equal(previewNeighbour(built.index, -1, built.items.length), 1);
  assert.equal(previewNeighbour(built.index, 1, built.items.length), 3);
});

test('snapshot is a value copy so later list refresh cannot reorder it', () => {
  const list = [item('a'), item('b')];
  const built = buildPreviewSequence(list, item('a'), 'favorites');
  list.reverse();
  list.push(item('z'));
  assert.deepEqual(built.items.map(i => i.id), ['a', 'b']);
});

test('duplicate entries collapse while the tapped entry keeps its exact identity', () => {
  const list = [item('a'), item('b'), item('b')];
  const built = buildPreviewSequence(list, item('b'), 'search');
  assert.deepEqual(built.items.map(i => i.id), ['a', 'b']);
  assert.equal(built.index, 1);
  assert.equal(previewItemKey(built.items[1]), 'b\u0000https://img.example/b.jpg');
});

test('selected item missing from the window becomes the only entry', () => {
  const built = buildPreviewSequence([item('x'), item('y')], item('missing'), 'favorites');
  assert.deepEqual(built.items.map(i => i.id), ['missing']);
  assert.equal(built.index, 0);
});

test('boundaries never wrap and the sequence is bounded for very long lists', () => {
  const list = Array.from({ length: PREVIEW_SEQUENCE_LIMIT + 20 }, (_, i) => item(i));
  const built = buildPreviewSequence(list, item(0), 'category');
  assert.equal(built.items.length, PREVIEW_SEQUENCE_LIMIT);
  assert.equal(built.index, 0);
  assert.equal(built.items[0].id, '0');
  assert.equal(built.truncated, true);
  assert.equal(previewNeighbour(0, -1, built.items.length), -1);
  assert.equal(previewNeighbour(built.items.length - 1, 1, built.items.length), -1);
  assert.equal(previewNeighbour(-1, 1, 3), 0);
  assert.equal(previewNeighbour(3, 1, 3), -1);
});

test('tapped entry beyond the cap keeps neighbours on both sides', () => {
  const list = Array.from({ length: PREVIEW_SEQUENCE_LIMIT + 20 }, (_, i) => item(i));
  const tapped = PREVIEW_SEQUENCE_LIMIT + 10;
  const built = buildPreviewSequence(list, item(tapped), 'category');
  assert.equal(built.items.length, PREVIEW_SEQUENCE_LIMIT);
  assert.equal(built.truncated, true);
  assert.equal(built.items[built.index].id, String(tapped));
  const prev = previewNeighbour(built.index, -1, built.items.length);
  const next = previewNeighbour(built.index, 1, built.items.length);
  assert.notEqual(prev, -1);
  assert.notEqual(next, -1);
  assert.equal(built.items[prev].id, String(tapped - 1));
  assert.equal(built.items[next].id, String(tapped + 1));
});

test('window clamps at the tail boundary while keeping the tapped entry inside', () => {
  const list = Array.from({ length: PREVIEW_SEQUENCE_LIMIT + 20 }, (_, i) => item(i));
  const tapped = PREVIEW_SEQUENCE_LIMIT + 19;
  const built = buildPreviewSequence(list, item(tapped), 'category');
  assert.equal(built.items.length, PREVIEW_SEQUENCE_LIMIT);
  assert.equal(built.items[built.index].id, String(tapped));
  assert.equal(built.index, PREVIEW_SEQUENCE_LIMIT - 1);
  assert.equal(previewNeighbour(built.index, 1, built.items.length), -1);
  const prev = previewNeighbour(built.index, -1, built.items.length);
  assert.equal(built.items[prev].id, String(tapped - 1));
});
