// Run with Node 24: node tools/test-services.mjs
// Transpiles the actual service. No copies of its normalization/storage logic.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const modelSource = readFileSync(new URL('../entry/src/main/ets/models/Wallpaper.ets', import.meta.url), 'utf8');
const storeSource = readFileSync(new URL('../entry/src/main/ets/services/PreferencesStore.ets', import.meta.url), 'utf8');
const source = `${modelSource}\n${storeSource}`
  .replace(/^import\s+.*?;\s*$/gm, '')
  .replace(/\bexport\s+(?=class\b)/g, '');
const javascript = stripTypeScriptTypes(source, { mode: 'transform', sourceUrl: 'qishui-services.ts' });
const instantiate = new Function('preferences', `${javascript}\nreturn { PreferencesStore, AppSettings, Wallpaper };`);

class MockPreferences {
  committed = new Map();
  cached = new Map();
  writes = [];
  failures = [];
  maxValueBytes = 0;

  fail(operation, at = 1) {
    this.failures.push({ operation, remaining: at });
  }

  check(operation) {
    const fault = this.failures.find(item => item.operation === operation);
    if (fault && --fault.remaining === 0) {
      this.failures.splice(this.failures.indexOf(fault), 1);
      throw new Error(`Injected ${operation} failure`);
    }
  }

  restart() {
    // Only flushed data survives process/cache recreation.
    this.cached.clear();
  }

  async getPreferences(_context, { name }) {
    this.check('open');
    if (!this.cached.has(name)) {
      this.cached.set(name, new Map(this.committed.get(name) ?? []));
    }
    const live = this.cached.get(name);
    return {
      get: async (key, fallback) => {
        this.check('get');
        return live.has(key) ? live.get(key) : fallback;
      },
      put: async (key, value) => {
        this.check('put');
        if (typeof value === 'string') {
          const bytes = Buffer.byteLength(value, 'utf8');
          this.maxValueBytes = Math.max(this.maxValueBytes, bytes);
          assert.ok(bytes <= 8192, `Preferences value exceeds 8192 UTF-8 bytes (${bytes})`);
          // UTF-8 conversion intentionally replaces lone UTF-16 surrogates.
          value = Buffer.from(value, 'utf8').toString('utf8');
          this.writes.push({ name, key, bytes });
        }
        live.set(key, value);
      },
      delete: async key => {
        this.check('delete');
        live.delete(key);
      },
      flush: async () => {
        this.check('flush');
        this.committed.set(name, new Map(live));
      }
    };
  }
}

function fixture() {
  const mock = new MockPreferences();
  const classes = instantiate(mock);
  return {
    mock,
    ...classes,
    context: { filesDir: '/mock/app/files' },
    restart() {
      mock.restart();
      return instantiate(mock).PreferencesStore;
    }
  };
}

function wallpaper(Wallpaper, index, title = `自然风景 ${index}`) {
  const item = new Wallpaper();
  item.id = `wallpaper-${index}`;
  item.title = title;
  item.url = `https://qishuibizhi.com/detail/${index}`;
  item.thumbnail = `https://images.example.com/${index}.jpg`;
  item.category = '自然风景';
  item.width = 1920;
  item.height = 1080;
  return item;
}

function plain(value) {
  return JSON.parse(JSON.stringify(value));
}

function injectText(mock, name, text) {
  mock.committed.set(name, new Map([
    ['active', 0], ['bank_0_count', 1], ['bank_0_0', text]
  ]));
  mock.restart();
}

test('empty storage and storage read errors return usable defaults', async () => {
  const f = fixture();
  assert.equal((await f.PreferencesStore.loadSettings(f.context)).accentColor, '#FF2442');
  assert.deepEqual(plain(await f.PreferencesStore.loadSettings(f.context)), plain(new f.AppSettings()));
  assert.deepEqual(await f.PreferencesStore.loadFavorites(f.context), []);
  assert.deepEqual(await f.PreferencesStore.loadCachedWallpapers(f.context), []);
  f.mock.fail('open');
  assert.deepEqual(plain(await f.PreferencesStore.loadSettings(f.context)), plain(new f.AppSettings()));
});

test('old default blue migrates once to official logo red and preserves all other local settings', async () => {
  const f = fixture();
  const favorite = wallpaper(f.Wallpaper, 'accent-migration', '迁移不影响收藏');
  await f.PreferencesStore.saveFavorites(f.context, [favorite]);
  injectText(f.mock, 'qishui_v2_settings', JSON.stringify({
    accentColor: '#0a59f7', themeMode: 'dark', gridColumns: 4, adaptiveGrid: false, compactMode: true
  }));
  const settings = await f.PreferencesStore.loadSettings(f.context);
  assert.equal(settings.accentColor, '#FF2442');
  assert.equal(settings.defaultAccentVersion, 1);
  assert.deepEqual(plain(settings), { accentColor: '#FF2442', defaultAccentVersion: 1,
    themeMode: 'dark', gridColumns: 4, adaptiveGrid: false, compactMode: true });
  assert.deepEqual(plain(await f.restart().loadSettings(f.context)), plain(settings), 'load persists migration marker');
  assert.deepEqual(plain(await f.PreferencesStore.loadFavorites(f.context)), plain([favorite]));
  settings.accentColor = '#0A59F7'; // A deliberate later choice of blue is retained.
  await f.PreferencesStore.saveSettings(f.context, settings);
  assert.equal((await f.restart().loadSettings(f.context)).accentColor, '#0A59F7');
});

test('default accent migration preserves custom colors and valid settings even if marker write fails', async () => {
  for (const color of ['#12aBcF', '#FF2442', '#2680eb']) {
    const f = fixture();
    injectText(f.mock, 'qishui_v2_settings', JSON.stringify({ accentColor: color, themeMode: 'light' }));
    const settings = await f.PreferencesStore.loadSettings(f.context);
    assert.equal(settings.accentColor, color);
    assert.equal(settings.themeMode, 'light');
    assert.equal((await f.restart().loadSettings(f.context)).accentColor, color);
  }
  const f = fixture();
  injectText(f.mock, 'qishui_v2_settings', JSON.stringify({ accentColor: '#0A59F7', themeMode: 'dark', gridColumns: 3 }));
  f.mock.fail('put');
  const settings = await f.PreferencesStore.loadSettings(f.context);
  assert.equal(settings.accentColor, '#FF2442');
  assert.equal(settings.themeMode, 'dark');
  assert.equal(settings.gridColumns, 3);
  assert.equal((await f.restart().loadSettings(f.context)).accentColor, '#FF2442', 'a failed migration can retry');
});

test('legacy grid settings migrate to automatic and an old manual count still round-trips without affecting layout', async () => {
  const f = fixture();
  injectText(f.mock, 'qishui_v2_settings', JSON.stringify({ gridColumns: 3 }));
  const migrated = await f.PreferencesStore.loadSettings(f.context);
  assert.equal(migrated.adaptiveGrid, true);
  assert.equal(migrated.gridColumns, 3, 'an obsolete stored value is preserved for forward compatibility');
  migrated.adaptiveGrid = false;
  await f.PreferencesStore.saveSettings(f.context, migrated);
  const restored = await f.restart().loadSettings(f.context);
  assert.equal(restored.adaptiveGrid, false);
  assert.equal(restored.gridColumns, 3);
  injectText(f.mock, 'qishui_v2_settings', JSON.stringify({ adaptiveGrid: 'false' }));
  assert.equal((await f.restart().loadSettings(f.context)).adaptiveGrid, true);
});

test('account balances are not persisted as settings or accepted from an old settings snapshot', async () => {
  const f = fixture();
  const snapshot = { account: { imageRemaining: 73, videoRemaining: 29 }, imageRemaining: 73, videoRemaining: 29 };
  injectText(f.mock, 'qishui_v2_settings', JSON.stringify({ ...snapshot, themeMode: 'dark' }));
  const loaded = await f.PreferencesStore.loadSettings(f.context);
  assert.deepEqual(plain(loaded), { ...plain(new f.AppSettings()), themeMode: 'dark' });

  const fresh = fixture();
  await fresh.PreferencesStore.saveSettings(fresh.context, { ...loaded, ...snapshot });
  assert.deepEqual(plain(await fresh.restart().loadSettings(fresh.context)), plain(loaded));
  const stored = [...fresh.mock.committed.get('qishui_v2_settings').values()].filter(value => typeof value === 'string').join('');
  assert.doesNotMatch(stored, /"(?:account|imageRemaining|videoRemaining)"/);
});

test('malformed JSON, wrong root type and missing chunks fall back safely', async () => {
  const f = fixture();
  for (const text of ['{broken', 'null', '[]', '42']) {
    injectText(f.mock, 'qishui_v2_settings', text);
    assert.deepEqual(plain(await f.PreferencesStore.loadSettings(f.context)), plain(new f.AppSettings()));
  }
  for (const text of ['{broken', 'null', '{}', '"string"']) {
    injectText(f.mock, 'qishui_v2_favorites', text);
    assert.deepEqual(await f.PreferencesStore.loadFavorites(f.context), []);
  }
  f.mock.committed.set('qishui_v2_cache', new Map([['active', 1], ['bank_1_count', 2], ['bank_1_0', '['] ]));
  f.mock.restart();
  assert.deepEqual(await f.PreferencesStore.loadCachedWallpapers(f.context), []);
});

test('valid settings survive a restart; invalid color, theme and values use defaults', async () => {
  const f = fixture();
  const settings = new f.AppSettings();
  Object.assign(settings, { accentColor: '#12aBcF', themeMode: 'dark', gridColumns: 3, compactMode: true });
  await f.PreferencesStore.saveSettings(f.context, settings);
  assert.deepEqual(plain(await f.restart().loadSettings(f.context)), plain(settings));
  for (const themeMode of ['light', 'system']) {
    settings.themeMode = themeMode;
    await f.PreferencesStore.saveSettings(f.context, settings);
    assert.equal((await f.PreferencesStore.loadSettings(f.context)).themeMode, themeMode);
  }
  await f.PreferencesStore.saveSettings(f.context, {
    accentColor: 'javascript:alert(1)', themeMode: 'ultraviolet', gridColumns: 2.5, compactMode: 'yes'
  });
  assert.deepEqual(plain(await f.restart().loadSettings(f.context)), plain(new f.AppSettings()));
});

test('cache deduplicates before the 500-item cap, preserves order and filters unsafe detail URLs', async () => {
  const f = fixture();
  const unique = Array.from({ length: 530 }, (_, i) => wallpaper(f.Wallpaper, i));
  const invalid = wallpaper(f.Wallpaper, 'unsafe');
  invalid.url = 'https://qishuibizhi.com.evil.example/detail/1';
  const input = [invalid, ...unique.slice(0, 50), ...unique];
  await f.PreferencesStore.saveCachedWallpapers(f.context, input);
  const result = await f.restart().loadCachedWallpapers(f.context);
  assert.equal(result.length, 500);
  assert.deepEqual(result.map(item => item.id), unique.slice(0, 500).map(item => item.id));
  assert.ok(result.every(item => item.url.startsWith('https://qishuibizhi.com/')));
});

test('legacy favorites without originalUrl keep their records and default the new field after restart', async () => {
  const f = fixture();
  const original = wallpaper(f.Wallpaper, 'legacy-original', '旧版本地收藏 🌈');
  const legacy = plain(original);
  delete legacy.originalUrl;
  injectText(f.mock, 'qishui_v2_favorites', JSON.stringify([legacy]));
  const restored = await f.restart().loadFavorites(f.context);
  assert.equal(restored.length, 1);
  assert.deepEqual(plain(restored[0]), { ...legacy, originalUrl: '' });
  await f.PreferencesStore.saveFavorites(f.context, restored);
  assert.deepEqual(plain(await f.restart().loadFavorites(f.context)), plain(restored));
});

test('original media URLs survive save/load/restart only when HTTPS, query-free and without fragment or userinfo', async () => {
  const f = fixture();
  const urls = [
    'https://cdn.example.com/originals/wallpaper-4k.jpg',
    'https://cdn.example.com:443/originals/wallpaper-8k.png',
    'https://cdn.example.com/originals/wallpaper.jpg?ticket=temporary-secret',
    'https://cdn.example.com/originals/wallpaper.jpg#fragment',
    'https://user:password@cdn.example.com/originals/wallpaper.jpg',
    'https://user@cdn.example.com/originals/wallpaper.jpg',
    'http://cdn.example.com/originals/wallpaper.jpg',
    'file:///originals/wallpaper.jpg',
    'javascript:alert(1)'
  ];
  const input = urls.map((url, index) => {
    const item = wallpaper(f.Wallpaper, `original-policy-${index}`);
    item.originalUrl = url;
    return item;
  });
  for (const [save, load] of [
    ['saveFavorites', 'loadFavorites'], ['saveCachedWallpapers', 'loadCachedWallpapers']
  ]) {
    await f.PreferencesStore[save](f.context, input);
    const immediate = await f.PreferencesStore[load](f.context);
    const restarted = await f.restart()[load](f.context);
    assert.equal(restarted.length, input.length, 'invalid original URLs must not discard a valid wallpaper record');
    assert.deepEqual(plain(restarted), plain(immediate));
    assert.deepEqual(restarted.map(item => item.originalUrl), [urls[0], urls[1], ...urls.slice(2).map(() => '')]);
    assert.deepEqual(restarted.map(item => item.id), input.map(item => item.id));
  }
  const persisted = Array.from(f.mock.committed.values()).flatMap(bank => Array.from(bank.values()))
    .filter(value => typeof value === 'string').join('');
  for (const rejected of urls.slice(2)) {
    assert.ok(!persisted.includes(rejected), `Rejected original URL was written to Preferences: ${rejected}`);
  }
});

test('Chinese favorites span many chunks, round-trip after restart, and are not capped at 500', async () => {
  const f = fixture();
  const items = Array.from({ length: 530 }, (_, i) => wallpaper(f.Wallpaper, i, '中文山川壁纸'.repeat(20)));
  await f.PreferencesStore.saveFavorites(f.context, items);
  assert.deepEqual(plain(await f.restart().loadFavorites(f.context)), plain(items));
  assert.ok(f.mock.writes.filter(item => item.name === 'qishui_v2_favorites').length > 20);
  assert.ok(f.mock.maxValueBytes <= 8192);
});

test('emoji and Chinese titles survive UTF-8 chunk persistence without replacement characters', async () => {
  const f = fixture();
  const items = Array.from({ length: 65 }, (_, i) => {
    const item = wallpaper(f.Wallpaper, i, `山川 ${'🌈✨🫧'.repeat(70)} ${i}`);
    // Vary record length so surrogate pairs exercise different chunk boundaries.
    item.id = `emoji-${'x'.repeat(i % 37)}-${i}`;
    return item;
  });
  await f.PreferencesStore.saveFavorites(f.context, items);
  const loaded = await f.restart().loadFavorites(f.context);
  const changed = loaded.findIndex((item, index) => item.title !== items[index]?.title);
  assert.equal(loaded.length, items.length);
  assert.equal(changed, -1, `UTF-8 roundtrip changed title at record ${changed}: chunking split an emoji surrogate pair`);
  assert.deepEqual(plain(loaded), plain(items));
});

test('long titles are bounded while retained Chinese/emoji content remains readable', async () => {
  const f = fixture();
  const item = wallpaper(f.Wallpaper, 1, '长标题🌈'.repeat(200));
  await f.PreferencesStore.saveFavorites(f.context, [item]);
  const [loaded] = await f.restart().loadFavorites(f.context);
  assert.ok(loaded.title.length > 0 && loaded.title.length <= 512);
  assert.ok(item.title.startsWith(loaded.title));
  assert.ok(!loaded.title.includes('\uFFFD'), 'Title truncation/persistence introduced a replacement character');
});

test('a first failed save rejects its caller and does not poison the queued next save', async () => {
  const f = fixture();
  f.mock.fail('put');
  const failed = f.PreferencesStore.saveFavorites(f.context, [wallpaper(f.Wallpaper, 'failed')]);
  const recovered = f.PreferencesStore.saveFavorites(f.context, [wallpaper(f.Wallpaper, 'recovered')]);
  await assert.rejects(failed);
  await recovered;
  const loaded = await f.restart().loadFavorites(f.context);
  assert.deepEqual(loaded.map(item => item.id), ['wallpaper-recovered']);
});

for (const failingFlush of [1, 2]) {
  test(`failed flush ${failingFlush} keeps the previous committed snapshot after restart`, async () => {
    const f = fixture();
    const original = [wallpaper(f.Wallpaper, 'original')];
    await f.PreferencesStore.saveFavorites(f.context, original);
    f.mock.fail('flush', failingFlush);
    await assert.rejects(f.PreferencesStore.saveFavorites(f.context,
      Array.from({ length: 40 }, (_, i) => wallpaper(f.Wallpaper, `replacement-${i}`))));
    const freshStore = f.restart();
    assert.deepEqual(plain(await freshStore.loadFavorites(f.context)), plain(original));
    const recovered = [wallpaper(f.Wallpaper, 'after-failure')];
    await freshStore.saveFavorites(f.context, recovered);
    assert.deepEqual(plain(await f.restart().loadFavorites(f.context)), plain(recovered));
  });
}
