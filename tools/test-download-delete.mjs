import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/services/DownloadStore.ets', import.meta.url), 'utf8');
const js = stripTypeScriptTypes(source.replace(/^import .*;\s*$/gm, '').replace(/export class/g, 'class'),
  { mode: 'transform', sourceUrl: 'qishui-download-delete.ts' });
const directory = '/sandbox/files/wallpapers';
const context = { filesDir: '/sandbox/files' };
const record = name => ({ path: `${directory}/${name}`, name, size: 10, modified: 1 });
const stat = type => ({ isFile: () => type === 'file', isDirectory: () => type === 'dir',
  isSymbolicLink: () => type === 'link' });

function mockStore(entries = {}, failures = []) {
  // All targets exist only in this Map: the test never unlinks a host file.
  const objects = new Map([['/sandbox/files', 'dir'], [directory, 'dir'],
    ...Object.entries(entries).map(([name, type]) => [`${directory}/${name}`, type])]);
  const calls = [];
  const fs = {
    lstatSync: value => {
      if (!objects.has(value)) throw new Error('ENOENT');
      return stat(objects.get(value));
    },
    listFileSync: value => [...objects.keys()].filter(key => key.startsWith(`${value}/`))
      .map(key => key.slice(value.length + 1)).filter(name => !name.includes('/')),
    unlink: async value => {
      calls.push(value);
      if (failures.includes(value)) throw new Error('EACCES');
      if (!objects.has(value)) throw new Error('ENOENT');
      objects.delete(value);
    }
  };
  const store = new Function('fs', `${js}\nreturn DownloadStore;`)(fs);
  return { store, objects, calls, fs };
}

test('deletes only exact listed regular files and reports progress once per unique target', async () => {
  const { store, objects, calls } = mockStore({ 'a.jpg': 'file', 'b.png': 'file', 'keep.jpg': 'file' });
  const progress = [];
  const result = await store.deleteRecords(context, [record('a.jpg'), record('a.jpg'), record('b.png')],
    (done, total) => progress.push([done, total]));
  assert.deepEqual(result.deleted, [record('a.jpg').path, record('b.png').path]);
  assert.deepEqual(result.failed, []);
  assert.deepEqual(calls, result.deleted);
  assert.deepEqual(progress, [[1, 2], [2, 2]]);
  assert.equal(objects.has(record('keep.jpg').path), true);
});

test('rejects outside paths, nested children, aliases and temporary files without unlinking', async () => {
  const { store, calls } = mockStore({ 'safe.jpg': 'file', 'x.part': 'file', 'x.PART': 'file',
    'x.crdownload': 'file', 'x.CRDOWNLOAD': 'file' });
  const paths = ['/sandbox/files/outside.jpg', `${directory}2/x.jpg`, `${directory}/../outside.jpg`,
    `${directory}//safe.jpg`, `${directory}/./safe.jpg`, `${directory}/nested/x.jpg`,
    `${directory}/..\\outside.jpg`, `${directory}/`, `${directory}/.`, `${directory}/..`,
    'file://' + record('safe.jpg').path, record('x.part').path, record('x.PART').path,
    record('x.crdownload').path, record('x.CRDOWNLOAD').path, `${directory}/x\0.jpg`];
  const result = await store.deleteRecords(context, paths.map(path => ({ path })));
  assert.deepEqual(result.failed, paths);
  assert.deepEqual(result.deleted, []);
  assert.deepEqual(calls, []);
});

test('rejects directories, file symlinks, missing and unlisted targets', async () => {
  const { store, calls, fs } = mockStore({ folder: 'dir', 'link.jpg': 'link', 'hidden.jpg': 'file' });
  fs.listFileSync = () => ['folder', 'link.jpg'];
  const targets = ['folder', 'link.jpg', 'missing.jpg', 'hidden.jpg'].map(record);
  const result = await store.deleteRecords(context, targets);
  assert.deepEqual(result.failed, targets.map(target => target.path));
  assert.deepEqual(calls, []);
});

test('fails closed when wallpaper directory or filesDir is a symlink or not a directory', async () => {
  for (const parent of [context.filesDir, directory]) {
    for (const type of ['link', 'file']) {
      const { store, objects, calls } = mockStore({ 'safe.jpg': 'file' });
      objects.set(parent, type);
      const result = await store.deleteRecords(context, [record('safe.jpg')]);
      assert.deepEqual(result.failed, [record('safe.jpg').path]);
      assert.deepEqual(calls, []);
      assert.equal(objects.has(record('safe.jpg').path), true);
    }
  }
});

test('partial unlink failure preserves failed targets and continues with remaining selections', async () => {
  const failedPath = record('b.jpg').path;
  const { store, objects, calls } = mockStore({ 'a.jpg': 'file', 'b.jpg': 'file', 'c.jpg': 'file' }, [failedPath]);
  const progress = [];
  const result = await store.deleteRecords(context, ['a.jpg', 'b.jpg', 'c.jpg'].map(record),
    (done, total) => progress.push([done, total]));
  assert.deepEqual(result.deleted, [record('a.jpg').path, record('c.jpg').path]);
  assert.deepEqual(result.failed, [failedPath]);
  assert.equal(objects.has(failedPath), true);
  assert.equal(calls.length, 3);
  assert.deepEqual(progress, [[1, 3], [2, 3], [3, 3]]);
});

test('revalidates the parent for each target and treats lstat errors as per-item failures', async () => {
  const { store, objects, calls, fs } = mockStore({ 'a.jpg': 'file', 'b.jpg': 'file' });
  const unlink = fs.unlink;
  fs.unlink = async value => { await unlink(value); objects.set(directory, 'link'); };
  const result = await store.deleteRecords(context, ['a.jpg', 'b.jpg'].map(record));
  assert.deepEqual(result.deleted, [record('a.jpg').path]);
  assert.deepEqual(result.failed, [record('b.jpg').path]);
  assert.deepEqual(calls, [record('a.jpg').path]);
  const empty = await store.deleteRecords(context, []);
  assert.deepEqual(empty.deleted, []);
  assert.deepEqual(empty.failed, []);
});
