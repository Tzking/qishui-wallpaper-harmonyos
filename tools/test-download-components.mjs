import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

// Execute the components' actual state/interaction methods with mocked ArkUI
// hosts. Rendering and platform gesture dispatch remain device/build checks.
function component(name, endMarker, dependencies = {}) {
  const source = readFileSync(new URL(`../entry/src/main/ets/components/${name}.ets`, import.meta.url), 'utf8');
  const body = source.slice(0, source.indexOf(endMarker))
    .replace(/^import .*;\s*$/gm, '')
    .replace(/@\w+(?:\('[^']*'\))?\s*/g, '')
    .replace(`export struct ${name}`, `class ${name}`) + '\n}';
  const js = stripTypeScriptTypes(body, { mode: 'transform', sourceUrl: `${name}.ts` });
  return new Function(...Object.keys(dependencies), `${js}\nreturn ${name};`)(...Object.values(dependencies));
}
const record = path => ({ path, name: path, size: 10 });
const managerSource = readFileSync(new URL('../entry/src/main/ets/components/DownloadManager.ets', import.meta.url), 'utf8');

test('download content keeps the parent backdrop visible and reserves floating-tab clearance only in the list footer', () => {
  const rootStyle = managerSource.slice(managerSource.lastIndexOf("    }.width('100%').height('100%')"));
  assert.match(rootStyle, /\.backgroundColor\(Color\.Transparent\)/);
  assert.doesNotMatch(rootStyle, /bottom:\s*this\.bottomInset/);
  assert.match(managerSource, /\.padding\(\{ top: 8, bottom: this\.bottomInset \+ 12 \}\)/);
});

test('download actions have padded touchable capsules and theme-derived secondary fills', () => {
  const actions = [...managerSource.matchAll(/Button\([^\n]+\)[\s\S]*?(?=\.onClick\()/g)];
  assert.equal(actions.length, 6, 'export, edit/cancel, refresh, select all, delete and empty-state refresh');
  for (const [action] of actions) {
    assert.match(action, /\.height\(40\)/);
    assert.match(action, /\.borderRadius\(20\)/);
    assert.match(action, /\.padding\(\{ left: 16, right: 16 \}\)/);
    if (!action.includes('this.deleting ?')) {
      assert.match(action, /\.fontColor\(this\.accentColor\)\s*\.backgroundColor\(this\.accentWash\(\)\)/);
    }
  }
  assert.match(managerSource, /private accentWash\(\): string \{ return `#\$\{this\.dark \? '26' : '14'\}\$\{this\.accentColor\.slice\(1\)\}`; \}/);
  assert.match(managerSource, /\.backgroundColor\(this\.selected\.includes\(record\.path\) \? this\.accentWash\(\) :/);
});

function managerHarness(deleteRecords) {
  let dialog;
  const Manager = component('DownloadManager', '  @Builder', {
    AlertDialog: { show: options => { dialog = options; } },
    Scroller: class {},
    DownloadStore: { deleteRecords }
  });
  const manager = new Manager();
  manager.getUIContext = () => ({ getHostContext: () => ({ filesDir: '/mock' }) });
  return { manager, dialog: () => dialog };
}

test('record refresh prunes stale selections, preserves surviving choices and leaves new downloads unselected', () => {
  const { manager } = managerHarness(async () => { throw new Error('must not delete'); });
  manager.records = [record('/mock/a.jpg'), record('/mock/b.jpg')];
  manager.selected = ['/mock/a.jpg', '/mock/b.jpg'];
  manager.editing = true;
  manager.records = [record('/mock/b.jpg'), record('/mock/new.jpg')];
  manager.recordsChanged();
  assert.deepEqual(manager.selected, ['/mock/b.jpg']);
  assert.equal(manager.editing, true);
  manager.records = [];
  manager.recordsChanged();
  assert.deepEqual(manager.selected, []);
});

test('canceling the confirmation never invokes deletion and preserves selection', () => {
  let deletions = 0;
  const { manager, dialog } = managerHarness(async () => { deletions++; });
  manager.records = [record('/mock/a.jpg')];
  manager.editing = true;
  manager.toggle(manager.records[0]);
  manager.confirmDelete();
  assert.match(dialog().title, /1/);
  dialog().primaryButton.action();
  assert.equal(deletions, 0);
  assert.deepEqual(manager.selected, ['/mock/a.jpg']);
  assert.equal(manager.deleting, false);
});

test('partial deletion retains exactly failed selections, reports counts and refreshes once', async () => {
  const { manager } = managerHarness(async (_context, records, progress) => {
    assert.deepEqual(records.map(value => value.path), ['/mock/a.jpg', '/mock/b.jpg']);
    progress(1, 2);
    assert.equal(manager.status, '正在删除 1/2');
    return { deleted: ['/mock/a.jpg'], failed: ['/mock/b.jpg'] };
  });
  manager.records = [record('/mock/a.jpg'), record('/mock/b.jpg')];
  manager.selected = manager.records.map(value => value.path);
  manager.editing = true;
  let refreshes = 0;
  manager.onDeleted = () => refreshes++;
  await manager.remove(manager.records);
  assert.deepEqual(manager.selected, ['/mock/b.jpg']);
  assert.equal(manager.editing, true);
  assert.equal(manager.deleting, false);
  assert.match(manager.status, /已删除 1 项，失败 1 项/);
  assert.equal(refreshes, 1);
});

test('all-success deletion exits selection mode and unexpected failure preserves selections', async () => {
  const success = managerHarness(async () => ({ deleted: ['/mock/a.jpg'], failed: [] })).manager;
  success.selected = ['/mock/a.jpg'];
  success.editing = true;
  await success.remove([record('/mock/a.jpg')]);
  assert.deepEqual(success.selected, []);
  assert.equal(success.editing, false);
  assert.match(success.status, /已删除 1 项，失败 0 项/);
  const failure = managerHarness(async () => { throw new Error('host unavailable'); }).manager;
  failure.selected = ['/mock/a.jpg'];
  await failure.remove([record('/mock/a.jpg')]);
  assert.deepEqual(failure.selected, ['/mock/a.jpg']);
  assert.match(failure.status, /删除失败/);
  assert.equal(failure.deleting, false);
});

test('busy deletion blocks toggles, cancel and duplicate execution until settled', async () => {
  let finish;
  let calls = 0;
  const { manager } = managerHarness(() => {
    calls++;
    return new Promise(resolve => { finish = resolve; });
  });
  manager.editing = true;
  manager.selected = ['/mock/a.jpg'];
  const pending = manager.remove([record('/mock/a.jpg')]);
  manager.toggle(record('/mock/b.jpg'));
  manager.cancel();
  await manager.remove([record('/mock/a.jpg')]);
  assert.equal(calls, 1);
  assert.equal(manager.editing, true);
  assert.deepEqual(manager.selected, ['/mock/a.jpg']);
  finish({ deleted: [], failed: ['/mock/a.jpg'] });
  await pending;
});

test('MP4 rows use a static video label instead of decoding media with Image', () => {
  const { manager } = managerHarness(async () => { throw new Error('must not delete'); });
  assert.equal(manager.isVideo({name:'clip.MP4',path:'/mock/opaque'}),true);
  assert.equal(manager.isVideo({name:'saved file',path:'/mock/clip.mp4'}),true);
  assert.equal(manager.isVideo(record('/mock/photo.jpg')),false);
  assert.equal(manager.isVideo(record('/mock/clip.mp4.jpg')),false);
  const mediaBranch = managerSource.match(/if \(this\.isVideo\(record\)\) \{([\s\S]*?)\} else \{([\s\S]*?)\n        \}/);
  assert.ok(mediaBranch, 'video and image thumbnail branches stay separate');
  assert.match(mediaBranch[1], /Text\('视频'\)/);
  assert.doesNotMatch(mediaBranch[1], /Image\(|Video\(/);
  assert.match(mediaBranch[2], /Image\(`file:\/\/\$\{record\.path\}`\)/);
  assert.match(managerSource, /else \{ this\.onPreview\(record\); \}/);
});

test('local MP4 preview loads without website resolution and exposes no download or official actions', async () => {
  let resolves = 0;
  let requests = 0;
  class VideoService {
    cancel() {}
    static isPublicSource() { return false; }
    async resolve() { resolves++; throw new Error('local preview must not read website'); }
    async requestDownload() { requests++; throw new Error('local preview must not download'); }
  }
  const Preview = component('NativeVideoPreview', '  build()', {
    VideoController: class { pause() {} stop() {} },
    SiteVideo: VideoService,
    OriginalSource: class { cancel() {} }
  });
  const preview = new Preview();
  preview.source = 'file:///mock/clip.mp4';
  preview.poster = '';
  await preview.load();
  assert.equal(preview.playbackSource,preview.source);
  assert.match(preview.status,/本地视频/);
  assert.equal(preview.failed,false);
  assert.equal(preview.websiteActions(),false);
  await preview.download();
  assert.equal(resolves,0); assert.equal(requests,0);
  preview.poster = 'https://example.test/poster.jpg';
  assert.equal(preview.websiteActions(),false, 'local source remains playback-only even with an image');
  const previewSource = readFileSync(new URL('../entry/src/main/ets/components/NativeVideoPreview.ets', import.meta.url),'utf8');
  const actionBlock = previewSource.slice(previewSource.indexOf('        if (this.websiteActions())'));
  assert.match(actionBlock,/Button\(this\.busy \? '正在下载…' : '下载视频'\)/);
  assert.match(actionBlock,/Button\('打开官网'\)/);
});

test('preview clamps pan to fitted original bounds and resets transforms when source changes', () => {
  const Preview = component('HdImagePreview', '  build()');
  const preview = new Preview();
  preview.imageWidth = 4000;
  preview.imageHeight = 2000;
  preview.viewportWidth = 400;
  preview.viewportHeight = 600;
  preview.zoom = 2;
  preview.offsetX = 999;
  preview.offsetY = -999;
  preview.clampPan();
  assert.equal(preview.offsetX, 200);
  assert.equal(preview.offsetY, 0); // Letterboxing remains centered, never reveals extra blank area.
  preview.zoom = 5;
  preview.offsetY = -999;
  preview.clampPan();
  assert.equal(preview.offsetY, -200);
  preview.loaded = true;
  preview.failed = true;
  preview.sourceChanged();
  assert.equal(preview.zoom, 1);
  assert.equal(preview.offsetX, 0);
  assert.equal(preview.offsetY, 0);
  assert.equal(preview.loaded, false);
  assert.equal(preview.failed, false);
  assert.equal(preview.reloadKey, 1);
});
