import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { posix as path } from 'node:path';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/services/DownloadStore.ets', import.meta.url), 'utf8');
const js = stripTypeScriptTypes(source.replace(/^import .*;\s*$/gm, '').replace(/export class/g, 'class'),
  { mode: 'transform', sourceUrl: 'qishui-download-store.ts' });
const directory = '/sandbox/files/wallpapers';
const created = [];
const fs = { accessSync: () => false, mkdirSync: value => created.push(value) };
const DownloadStore = new Function('fs', 'Date', `${js}\nreturn DownloadStore;`)(fs, { now: () => 1795600000000 });
const context = { filesDir: '/sandbox/files' };
const create = name => DownloadStore.createPath(context, name);
const suggestedPart = value => path.basename(value).replace(/^\d+_/, '');
const byteLength = value => Buffer.byteLength(value, 'utf8');

function assertSafe(value) {
  assert.equal(path.dirname(value), directory);
  const name = path.basename(value);
  assert.match(name, /^1795600000000_.+/);
  assert.ok(byteLength(name) <= 255, `filename is ${byteLength(name)} bytes`);
  assert.ok(byteLength(suggestedPart(value)) <= 200);
  assert.doesNotMatch(name, /[\\/:*?"<>|\x00-\x1f\x7f]/);
  assert.ok(!name.endsWith('.') && !name.endsWith(' '));
  assert.ok(name.isWellFormed());
}

test('preserves ordinary filenames and extensions and uses the private wallpaper directory', () => {
  for (const name of ['壁纸.jpg', 'photo.original.JPEG', 'picture.avif', 'animated.webp', 'plain title']) {
    const value = create(name);
    assertSafe(value);
    assert.equal(suggestedPart(value), name);
  }
  assert.ok(created.every(value => value === directory));
});

test('regression: 80 Chinese characters fit with the native original label and temporary/final extensions', () => {
  const value = create('壁'.repeat(80) + '_原图');
  assertSafe(value);
  assert.ok(value.endsWith('_原图'));
  for (const suffix of ['.part', '.jpg', '.png', '.webp', '.avif', '.heic', '.heif']) {
    assert.ok(byteLength(path.basename(value + suffix)) <= 255);
  }
});

test('retains usable extensions when ASCII, Chinese or emoji titles exceed the byte budget', () => {
  for (const title of ['a'.repeat(500), '壁'.repeat(500), '😀'.repeat(200), '图😀é'.repeat(150)]) {
    const value = create(title + '.JPEG');
    assertSafe(value);
    assert.ok(value.endsWith('.JPEG'));
    assert.ok(suggestedPart(value).length > '.JPEG'.length);
    assert.ok(byteLength(path.basename(value + '.part')) <= 255);
  }
});

test('applies the byte boundary exactly without splitting multibyte characters', () => {
  assert.equal(suggestedPart(create('a'.repeat(196) + '.png')), 'a'.repeat(196) + '.png');
  assert.equal(suggestedPart(create('a'.repeat(197) + '.png')), 'a'.repeat(196) + '.png');
  assert.equal(suggestedPart(create('壁'.repeat(66) + '.png')), '壁'.repeat(65) + '.png');
  assert.equal(suggestedPart(create('😀'.repeat(50) + '.png')), '😀'.repeat(49) + '.png');
  for (const separator of [' ', '.']) {
    const value = create('a'.repeat(199) + separator + 'more text');
    assertSafe(value);
    assert.equal(suggestedPart(value), 'a'.repeat(199));
  }
});

test('preserves both original label and extension under truncation', () => {
  const value = create('壁😀'.repeat(100) + '_原图.heif');
  assertSafe(value);
  assert.ok(value.endsWith('_原图.heif'));
  assert.ok(byteLength(path.basename(value + '.part')) <= 255);
});

test('empty, whitespace and dot-only input receive a usable fallback filename', () => {
  for (const name of ['', ' ', '   ', '.', '..', ' ... ']) {
    const value = create(name);
    assertSafe(value);
    assert.equal(suggestedPart(value), 'wallpaper.jpg');
  }
  assertSafe(create('_原图'));
  assert.equal(suggestedPart(create('_原图')), 'wallpaper_原图');
});

test('path traversal, absolute paths, reserved characters and controls cannot escape the directory', () => {
  for (const name of ['../../outside.jpg', '..\\..\\outside.png', '/tmp/evil.jpg', 'C:\\temp\\evil.jpg',
    'a\0b\nc\rd\t.jpg', 'a:*?"<>|b.jpg', 'picture.jpg.  ', '\u007f.jpg']) {
    const value = create(name);
    assertSafe(value);
    assert.ok(path.basename(value).length > '1795600000000_'.length);
  }
});

test('unpaired UTF16 surrogates are sanitized while valid emoji survive', () => {
  assert.equal(suggestedPart(create('a\ud800b\udc00😀.png')), 'a_b_😀.png');
  assertSafe(create('a\ud800b\udc00😀.png'));
});
