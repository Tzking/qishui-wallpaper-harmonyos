import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/services/PublicImageLoader.ets', import.meta.url), 'utf8')
  .replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+(?=class\b)/g, '');
const js = stripTypeScriptTypes(source, { mode: 'transform' });
const jpeg = size => {
  const bytes = new Uint8Array(size);
  bytes.set([255, 216, 255, 224]);
  return bytes.buffer;
};
function fixture() {
  const state = { active: 0, maxActive: 0, requests: [], destroyed: 0, mode: 'ok', gates: [], releasePixels: 0, releaseSources: 0, desired: [] };
  const http = {
    RequestMethod: { GET: 'GET' }, HttpDataType: { ARRAY_BUFFER: 1 },
    createHttp() {
      let rejectRequest;
      let destroyed = false;
      return {
        async request(address, options) {
          state.requests.push({ address, options });
          state.active++;
          state.maxActive = Math.max(state.maxActive, state.active);
          try {
            if (state.mode === 'wait') await new Promise((resolve, reject) => { state.gates.push(resolve); rejectRequest = reject; });
            return { responseCode: ['403', '567'].includes(state.mode) ? Number(state.mode) : 200, result: state.mode === 'html' ? new TextEncoder().encode('<html>not image</html>').buffer : jpeg(state.mode === 'large' ? 5 * 1024 * 1024 + 1 : state.mode === 'medium' ? 3 * 1024 * 1024 : 32) };
          } finally { state.active--; }
        },
        destroy() { assert.equal(destroyed, false, 'HTTP client destroyed twice'); destroyed = true; state.destroyed++; rejectRequest?.(new Error('cancelled')); }
      };
    }
  };
  const image = {
    PixelMapFormat: { RGBA_8888: 3 },
    createImageSource() { return {
      async getImageInfo() { return { size: state.mode === 'huge' ? { width: 20000, height: 20000 } : { width: 4000, height: 8000 } }; },
      async createPixelMap(options) { state.desired.push(options.desiredSize); return { async release() { state.releasePixels++; } }; },
      async release() { state.releaseSources++; }
    }; }
  };
  return { state, ...new Function('http', 'image', 'url', `${js}\nreturn { PublicImageLoader, PublicImageTicket };`)(http, image, { URL }) };
}
const address = i => `https://a-ho-img.dtstatic.com/uploads/image-${i}.jpg?x-image-process=image/resize,w_400`;
const flush = () => new Promise(resolve => setImmediate(resolve));

function previewFixture() {
  const preview = readFileSync(new URL('../entry/src/main/ets/services/PreviewDownload.ets', import.meta.url), 'utf8')
    .replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+(?=class\b)/g, '');
  const state = { failWrite: false, files: new Set(), pixelsReleased: 0, packersReleased: 0, closed: 0, gate: undefined };
  const loader = { async load() { if (state.gate) await state.gate; return { async release() { state.pixelsReleased++; } }; } };
  const image = { createImagePacker() { return { async packing() { return new ArrayBuffer(32); }, async release() { state.packersReleased++; } }; } };
  const fs = {
    OpenMode: { CREATE: 1, READ_WRITE: 2 },
    openSync(path) { state.files.add(path); return { fd: 1 }; },
    writeSync() { return state.failWrite ? 8 : 32; },
    closeSync() { state.closed++; },
    renameSync(from, to) { assert.ok(state.files.delete(from)); state.files.add(to); },
    accessSync(path) { return state.files.has(path); },
    unlinkSync(path) { state.files.delete(path); }
  };
  return { state, PreviewDownload: new Function('image', 'fs', 'PublicImageLoader', 'DownloadStore', `${stripTypeScriptTypes(preview, { mode: 'transform' })}\nreturn PreviewDownload;`)(image, fs, loader, { createPath: () => '/mock/preview.jpg' }) };
}

test('preview atomically saves JPEG and releases pixels, packer and file', async () => {
  const { state, PreviewDownload } = previewFixture();
  await PreviewDownload.save({}, { title: 'test', thumbnail: address(1) });
  assert.deepEqual([...state.files], ['/mock/preview.jpg']);
  assert.equal(state.pixelsReleased, 1);
  assert.equal(state.packersReleased, 1);
  assert.equal(state.closed, 1);
});

test('partial preview write fails, removes temporary file and allows next save', async () => {
  const { state, PreviewDownload } = previewFixture();
  state.failWrite = true;
  await assert.rejects(PreviewDownload.save({}, { thumbnail: address(1) }), /不完整/);
  assert.equal(state.files.size, 0);
  assert.equal(state.pixelsReleased, 1);
  assert.equal(state.packersReleased, 1);
  assert.equal(state.closed, 1);
  state.failWrite = false;
  await PreviewDownload.save({}, { thumbnail: address(1) });
  assert.ok(state.files.has('/mock/preview.jpg'));
});

test('preview rejects concurrent save while an existing decode is pending', async () => {
  const { state, PreviewDownload } = previewFixture();
  let release;
  state.gate = new Promise(resolve => { release = resolve; });
  const first = PreviewDownload.save({}, { thumbnail: address(1) });
  await assert.rejects(PreviewDownload.save({}, { thumbnail: address(2) }), /正在保存/);
  release();
  await first;
});

test('URL validation preserves public processing query and rejects unsafe or credential URLs', () => {
  const { PublicImageLoader: loader } = fixture();
  assert.equal(loader.normalize(address(1) + '#x'), address(1));
  for (const value of ['http://example.com/a.jpg', 'https://u:p@example.com/a.jpg', 'https://127.0.0.1/a.jpg', 'https://10.1.1.1/a.jpg', 'https://example.local/a.jpg', 'https://localhost/a.jpg', 'https://example.com:8443/a.jpg', 'https://example.com/a.jpg?token=x', 'https://example.com/download/a', 'https://example.com/a\\b', 'https://example.com/a b']) {
    assert.throws(() => loader.normalize(value), undefined, value);
  }
});

test('public GET has bounded response, no referer/cookies/auth and compressed-byte cache', async () => {
  const { state, PublicImageLoader: loader } = fixture();
  await loader.bytes(address(1));
  await loader.bytes(address(1));
  assert.equal(state.requests.length, 1);
  const { options } = state.requests[0];
  assert.equal(options.maxLimit, 5 * 1024 * 1024);
  assert.deepEqual(Object.keys(options.header), ['Accept', 'User-Agent']);
  assert.equal(options.header['User-Agent'], 'QishuiWallpaper/2.3.0 (HarmonyOS; public-thumbnail)');
  assert.equal(options.usingCache, false);
  assert.equal(state.destroyed, 1);
  loader.forget(address(1));
  await loader.bytes(address(1));
  assert.equal(state.requests.length, 2);
});

test('HTTP403/567, 200HTML and oversized bytes fail explicitly and are not cached', async () => {
  for (const mode of ['403', '567', 'html', 'large']) {
    const { state, PublicImageLoader: loader } = fixture();
    state.mode = mode;
    await assert.rejects(loader.bytes(address(1)), ['403', '567'].includes(mode) ? new RegExp(`HTTP ${mode}`) : mode === 'html' ? /格式/ : /5MB/);
    state.mode = 'ok';
    await loader.bytes(address(1));
    assert.equal(state.requests.length, 2);
    assert.equal(state.destroyed, 2);
  }
});

test('decode preserves ratio and caps pixel allocation; oversized source releases decoder', async () => {
  const { state, PublicImageLoader: loader } = fixture();
  const pixels = await loader.load(address(1), 10000, 10000);
  assert.deepEqual(state.desired, [{ width: 512, height: 1024 }]);
  assert.equal(state.releaseSources, 1);
  await pixels.release();
  state.mode = 'huge';
  await assert.rejects(loader.load(address(2), 640, 960), /尺寸/);
  assert.equal(state.releaseSources, 2);
});

test('only three jobs run; queued cancellation removes work and active cancellation aborts HTTP', async () => {
  const { state, PublicImageLoader: loader, PublicImageTicket: Ticket } = fixture();
  state.mode = 'wait';
  const tickets = Array.from({ length: 8 }, () => new Ticket());
  const jobs = tickets.map((ticket, index) => loader.bytes(address(index), ticket).then(() => 'ok', () => 'cancelled'));
  await flush();
  assert.equal(state.requests.length, 3);
  tickets[7].cancel();
  tickets[0].cancel();
  await flush();
  assert.equal(state.requests.length, 4);
  state.mode = 'ok';
  for (const release of state.gates) release();
  const results = await Promise.all(jobs);
  assert.equal(results[0], 'cancelled');
  assert.equal(results[7], 'cancelled');
  assert.equal(state.maxActive, 3);
  assert.equal(state.requests.length, 7);
  assert.equal(state.destroyed, 7);
});

test('queue rejects overflow and all queued tickets can cancel without starting HTTP', async () => {
  const { state, PublicImageLoader: loader, PublicImageTicket: Ticket } = fixture();
  state.mode = 'wait';
  const tickets = Array.from({ length: 28 }, () => new Ticket());
  const jobs = tickets.map((ticket, index) => loader.bytes(address(index), ticket).then(() => '', error => error.message));
  await flush();
  assert.equal(state.requests.length, 3);
  for (const ticket of tickets) ticket.cancel();
  const messages = await Promise.all(jobs);
  assert.match(messages[27], /任务较多/);
  assert.equal(state.requests.length, 3);
  assert.equal(state.destroyed, 3);
});

test('LRU byte cap evicts before the entry limit', async () => {
  const { state, PublicImageLoader: loader } = fixture();
  state.mode = 'medium';
  for (let index = 0; index < 3; index++) await loader.bytes(address(index));
  await loader.bytes(address(2));
  assert.equal(state.requests.length, 3);
  await loader.bytes(address(0));
  assert.equal(state.requests.length, 4);
});

test('LRU entry cap evicts oldest URL and never retains unbounded catalog entries', async () => {
  const { state, PublicImageLoader: loader } = fixture();
  for (let index = 0; index < 50; index++) await loader.bytes(address(index));
  await loader.bytes(address(49));
  assert.equal(state.requests.length, 50);
  await loader.bytes(address(0));
  assert.equal(state.requests.length, 51);
});

test('detail high-resolution budget decodes above the default cap without changing list consumers', async () => {
  const { state, PublicImageLoader: loader } = fixture();
  const pixels = await loader.load(address(2), 2048, 2048, undefined, true);
  assert.deepEqual(state.desired.at(-1), { width: 1024, height: 2048 });
  assert.ok(state.desired.at(-1).width * state.desired.at(-1).height <= 4000000);
  await pixels.release();
  const list = await loader.load(address(3), 10000, 10000);
  assert.deepEqual(state.desired.at(-1), { width: 512, height: 1024 });
  await list.release();
  assert.equal(loader.decodeTarget(9999, true), 2048);
  assert.equal(loader.decodeTarget(9999, false), 1024);
  assert.equal(loader.decodePixelBudget(true), 4000000);
  assert.equal(loader.decodePixelBudget(false), 1048576);
});
