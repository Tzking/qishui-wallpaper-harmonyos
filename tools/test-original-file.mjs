import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/services/OriginalFileDownload.ets', import.meta.url), 'utf8');
const js = stripTypeScriptTypes(source.replace(/^import .*;\s*$/gm, '').replace('export class', 'class'),
  { mode: 'transform', sourceUrl: 'qishui-original-file.ts' });
const png = Uint8Array.from([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82]);
const context = { filesDir: '/sandbox' };
const address = 'https://images.example.com/full.png?site=value&token=actual-visible-value';
function harness(options = {}) {
  const state = { files: new Map(), open: new Map(), requests: [], destroyed: 0, closed: 0, timer: undefined, writes: 0, sequence: 0 };
  const fs = {
    OpenMode: { CREATE: 1, READ_WRITE: 2 },
    openSync(path) { const file = { fd: state.open.size + 1, path }; state.files.set(path, []); state.open.set(file.fd, file); return file; },
    writeSync(fd, buffer) {
      state.writes++;
      if (options.writeError) throw new Error('disk full');
      if (options.zeroWrite) return 0;
      const amount = Math.min(options.shortWrite ?? buffer.byteLength, buffer.byteLength);
      state.files.get(state.open.get(fd).path).push(...new Uint8Array(buffer).subarray(0, amount));
      return amount;
    },
    closeSync(file) { assert.ok(state.open.has(file.fd)); state.open.delete(file.fd); state.closed++; },
    renameSync(from, to) { if (options.renameError) throw new Error('rename failed'); state.files.set(to, state.files.get(from)); state.files.delete(from); },
    accessSync: path => state.files.has(path), unlinkSync: path => state.files.delete(path)
  };
  const http = { RequestMethod: { GET: 'GET' }, createHttp() {
    const listeners = new Map();
    return {
      on: (name, callback) => listeners.set(name, callback),
      destroy() { state.destroyed++; },
      requestInStream(url, settings) {
        state.requests.push({ url, settings });
        if (options.stall) return new Promise(() => {});
        return new Promise((resolve, reject) => queueMicrotask(() => {
          if (options.networkError) { reject(new Error('network unavailable')); return; }
          const data = options.data ?? png;
          for (const headers of options.redirectHeaders ?? []) listeners.get('headersReceive')(headers);
          listeners.get('headersReceive')(options.finalHeaders ?? { 'Content-Type': options.mime ?? 'image/png; charset=binary',
            'Content-Length': String(options.declaredSize ?? data.length) });
          if (options.beforeData) resolve(options.code ?? 200);
          for (let start = 0; start < data.length; start += 5) {
            const chunk = data.subarray(start, start + 5);
            listeners.get('dataReceive')(chunk.buffer.slice(chunk.byteOffset, chunk.byteOffset + chunk.byteLength));
          }
          listeners.get('dataEnd')();
          if (!options.beforeData) resolve(options.code ?? 200);
        }));
      }
    };
  } };
  const DownloadStore = { createPath: (_, title) => `/sandbox/${++state.sequence}_${title.replace(/[\\/:*?"<>|]/g, '_')}` };
  const OriginalFileDownload = new Function('http', 'url', 'fs', 'DownloadStore', 'setTimeout', 'clearTimeout',
    `${js}\nreturn OriginalFileDownload;`)(http, { URL }, fs, DownloadStore,
    callback => { state.timer = callback; return 1; }, () => { state.timer = undefined; });
  return { service: OriginalFileDownload, state };
}
function cleanFailure(state) { assert.equal(state.files.size, 0); assert.equal(state.open.size, 0); assert.equal(state.timer, undefined); assert.ok(state.destroyed >= 1); }

test('streams exact observed full URL unchanged, writes bytes unchanged and atomically publishes original PNG', async () => {
  const { service, state } = harness();
  const result = await service.save(context, address, '壁纸');
  assert.match(result, /_壁纸_原图\.png$/);
  assert.deepEqual(state.files.get(result), Array.from(png));
  assert.equal(state.files.size, 1);
  assert.equal(state.open.size, 0);
  assert.equal(state.closed, 1);
  assert.equal(state.timer, undefined);
  const request = state.requests[0];
  assert.equal(request.url, address);
  assert.deepEqual(Object.keys(request.settings.header), ['Accept', 'User-Agent']);
  assert.equal(request.settings.header['User-Agent'], 'QishuiWallpaper/2.2.4 (HarmonyOS; original-download)');
  assert.equal(request.settings.usingCache, false);
  assert.equal(request.settings.connectTimeout, 10000);
  assert.equal(request.settings.readTimeout, 20000);
});

test('short writes are completed without truncation and tiny chunks preserve magic bytes', async () => {
  const { service, state } = harness({ shortWrite: 2, beforeData: true });
  const result = await service.save(context, address, '原图');
  assert.deepEqual(state.files.get(result), Array.from(png));
  assert.ok(state.writes > 4);
});

test('rejects non-200, HTML disguises, MIME mismatch, empty or truncated files and cleans partials', async () => {
  for (const options of [{ code: 403 }, { code: 567 }, { data: new TextEncoder().encode('<html>login page</html>') },
    { mime: 'text/html' }, { mime: 'application/octet-stream' }, { mime: 'image/unknown' }, { mime: 'image/avif' }, { data: new Uint8Array(0) }, { declaredSize: png.length + 1 }, { data: png.subarray(0, 8) }]) {
    const { service, state } = harness(options);
    await assert.rejects(service.save(context, address, '错误'));
    cleanFailure(state);
  }
});

test('official CDN image/jpeg response with PNG magic saves unchanged PNG with .png extension', async () => {
  const { service, state } = harness({ mime: 'image/jpeg', data: png });
  const result = await service.save(context,
    'https://a-ho-img.dtstatic.com/uploads/blog/202507/03/gVS2XzXphQLJZA6.jpeg', '官网原图');
  assert.ok(result.endsWith('.png'));
  assert.deepEqual(state.files.get(result), Array.from(png));
  assert.equal(state.files.size, 1);
  assert.equal(state.open.size, 0);
});

test('64MiB cap rejects declared size or undeclared stream growth without retaining a completed file', async () => {
  const declared = harness({ declaredSize: 64 * 1024 * 1024 + 1 });
  await assert.rejects(declared.service.save(context, address, '过大'), /64MB/);
  cleanFailure(declared.state);
  // Reduce the actual service cap only in this isolated test to exercise byte accounting.
  const growth = harness({ declaredSize: 0 });
  growth.service.MAX_BYTES = 12;
  await assert.rejects(growth.service.save(context, address, '增长'), /64MB/);
  cleanFailure(growth.state);
});

test('write, rename and network failures close descriptors, delete partial files and release busy state', async () => {
  for (const options of [{ writeError: true }, { zeroWrite: true }, { renameError: true }, { networkError: true }]) {
    const { service, state } = harness(options);
    await assert.rejects(service.save(context, address, '失败'));
    cleanFailure(state);
    await assert.rejects(service.save(context, address, '重试'), error => !error.message.includes('正在下载'));
  }
});

test('overall deadline aborts a stalled stream and concurrent requests do not allocate extra files', async () => {
  const { service, state } = harness({ stall: true });
  const first = service.save(context, address, '首个');
  await assert.rejects(service.save(context, address, '并发'), /正在下载/);
  assert.equal(state.requests.length, 1);
  state.timer();
  await assert.rejects(first, /超时/);
  cleanFailure(state);
});

test('validates HTTPS origin before allocation while preserving legitimate visible query values', async () => {
  const { service, state } = harness();
  for (const bad of ['', 'http://images.example.com/a.png', 'https://user:pass@images.example.com/a',
    'https://127.0.0.1/a', 'https://10.0.0.1/a', 'https://192.168.1.1/a', 'https://172.16.0.1/a',
    'https://169.254.169.254/a', 'https://[::1]/a', 'https://localhost/a', 'https://images.example.com:444/a', 'https://images.example.com/a\nb']) {
    await assert.rejects(service.save(context, bad, '无效'));
  }
  assert.equal(state.requests.length, 0);
  assert.equal(state.files.size, 0);
});

function bmff(major, compatible = major) {
  const result = new Uint8Array(28);
  result[3] = 24;
  result.set(new TextEncoder().encode(`ftyp${major}`), 4);
  result.set(new TextEncoder().encode(`${compatible}mif1`), 16);
  result.set(new TextEncoder().encode('data'), 24);
  return result;
}

test('validates AVIF and HEIC/HEIF still-image ftyp brands with matching MIME without decoding', async () => {
  for (const options of [
    { data: bmff('avif'), mime: 'image/avif', extension: 'avif' },
    { data: bmff('heic'), mime: 'image/heic', extension: 'heic' },
    { data: bmff('heix'), mime: 'image/heif', extension: 'heic' },
    { data: bmff('mif1', 'heic'), mime: 'image/heif', extension: 'heif' },
    { data: bmff('mif1', 'avif'), mime: 'image/avif', extension: 'avif' }
  ]) {
    const { service, state } = harness(options);
    const result = await service.save(context, address, '高效图');
    assert.ok(result.endsWith(`.${options.extension}`));
    assert.deepEqual(state.files.get(result), Array.from(options.data));
  }
});

test('rejects video, sequence, ambiguous or truncated ftyp containers and incorrect image MIME', async () => {
  for (const options of [
    { data: bmff('isom'), mime: 'image/avif' },
    { data: bmff('mp42'), mime: 'video/mp4' },
    { data: bmff('avis'), mime: 'image/avif' },
    { data: bmff('hevc'), mime: 'image/heic' },
    { data: bmff('mif1', 'mif1'), mime: 'image/heif' },
    { data: bmff('avif'), mime: 'image/png' },
    { data: bmff('heic'), mime: 'image/avif' },
    { data: bmff('avif').subarray(0, 20), mime: 'image/avif' }
  ]) {
    const { service, state } = harness(options);
    await assert.rejects(service.save(context, address, '拒绝'));
    cleanFailure(state);
  }
});

test('redirect headers are replaced by final headers and response credentials are never sent back', async () => {
  const options = { redirectHeaders: [
    { 'Content-Type': 'text/html', 'Content-Length': '101', 'Set-Cookie': 'private=session', Authorization: 'Bearer hidden' },
    { Location: 'https://images.example.com/next', 'Content-Type': 'application/json', 'Content-Length': '1' }
  ] };
  const { service, state } = harness(options);
  await service.save(context, address, '重定向');
  assert.equal(state.requests.length, 1);
  assert.deepEqual(Object.keys(state.requests[0].settings.header), ['Accept', 'User-Agent']);
  assert.equal(state.requests[0].url, address);
  const missingMime = harness({ ...options, finalHeaders: { 'Content-Length': String(png.length) } });
  await assert.rejects(missingMime.service.save(context, address, '缺失类型'));
  cleanFailure(missingMime.state);
});

test('recognizes JPEG, GIF and WebP originals without recompression', async () => {
  const cases = [
    { data: Uint8Array.from([255, 216, 255, 224, 0, 16, 74, 70, 73, 70, 0, 1]), mime: 'image/jpeg', extension: 'jpg' },
    { data: new TextEncoder().encode('GIF89a12345678'), mime: 'image/gif', extension: 'gif' },
    { data: new TextEncoder().encode('RIFF1234WEBP1234'), mime: 'image/webp', extension: 'webp' }
  ];
  for (const options of cases) {
    const { service, state } = harness(options);
    const result = await service.save(context, address, '原件');
    assert.ok(result.endsWith(`.${options.extension}`));
    assert.deepEqual(state.files.get(result), Array.from(options.data));
  }
});
