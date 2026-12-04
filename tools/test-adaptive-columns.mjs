// Adaptive waterfall column math: usable width + minimum card width only.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const model = readFileSync(new URL('../entry/src/main/ets/models/BrowseHeader.ets', import.meta.url), 'utf8');
const js = stripTypeScriptTypes(model.replace(/export /g, ''), { mode: 'transform' });
const { waterfallColumnCount, waterfallColumnsTemplate, preferredCardWidth, solidAccent } =
  new Function(`${js}\nreturn { waterfallColumnCount, waterfallColumnsTemplate, preferredCardWidth, solidAccent };`)();
const Home = readFileSync(new URL('../entry/src/main/ets/components/Home.ets', import.meta.url), 'utf8');
const usable = (viewport, safeLeft = 0, safeRight = 0) => Math.max(1, viewport - safeLeft - safeRight - 32);

test('390vp and 600vp both derive their column count from the card minimum width', () => {
  assert.equal(waterfallColumnCount(usable(390), preferredCardWidth('手机壁纸', 0)), 2);
  assert.equal(waterfallColumnCount(usable(600), preferredCardWidth('手机壁纸', 0)), 3);
  assert.equal(waterfallColumnsTemplate(usable(390), preferredCardWidth('手机壁纸', 0)), '1fr 1fr');
  assert.equal(waterfallColumnsTemplate(usable(600), preferredCardWidth('手机壁纸', 0)), '1fr 1fr 1fr');
});

test('narrow avatar cards fit more columns while wide desktop cards keep fewer', () => {
  assert.equal(preferredCardWidth('头像', 0), 128);
  assert.equal(preferredCardWidth('电脑壁纸', 0), 216);
  assert.equal(preferredCardWidth('手机壁纸', 0), 156);
  assert.equal(preferredCardWidth('电脑壁纸', 1), 156, 'only the discovery tab uses the wide minimum');
  assert.equal(waterfallColumnCount(usable(390), 128), 2);
  assert.equal(waterfallColumnCount(usable(600), 128), 4);
  assert.equal(waterfallColumnCount(usable(390), 216), 1);
  assert.equal(waterfallColumnCount(usable(600), 216), 2);
});

test('column count always stays inside 1..8 for any width and never divides by zero', () => {
  assert.equal(waterfallColumnCount(1, 156), 1);
  assert.equal(waterfallColumnCount(0, 156), 1);
  assert.equal(waterfallColumnCount(-500, 156), 1);
  assert.equal(waterfallColumnCount(5000, 40), 8, 'upper bound is 8 columns');
  assert.equal(waterfallColumnCount(5000, 0), 1, 'a non-positive minimum falls back to one column');
  assert.equal(waterfallColumnCount(Number.NaN, 156), 1);
  assert.equal(waterfallColumnCount(500, Number.POSITIVE_INFINITY), 1);
  for (const width of [320, 360, 390, 430, 500, 600, 720, 900, 1200]) {
    const count = waterfallColumnCount(usable(width), 156);
    assert.ok(count >= 1 && count <= 8, `width ${width}`);
    assert.equal(waterfallColumnsTemplate(usable(width), 156), '1fr '.repeat(count).trim());
  }
});

test('Home reads no stored column preference and the settings page exposes no column chooser', async () => {
  const columns = Home.slice(Home.indexOf('  private columns(): string'), Home.indexOf('  private scrollBottomInset()'))
    .replace(/^\s*\/\/[^\r\n]*/gm, '');
  assert.match(columns, /waterfallColumnsTemplate\(this\.usableWidth\(\), preferredCardWidth\(this\.category, this\.tab\)\)/);
  assert.doesNotMatch(columns, /gridColumns|adaptiveGrid|manualLimit|settings\./);
  const settings = Home.slice(Home.indexOf('private SettingsPage()'), Home.indexOf('private DetailPage()'));
  assert.doesNotMatch(settings, /gridColumns|每行壁纸|\$\{count\} 列|'自适应'/);
  assert.doesNotMatch(settings, /adaptiveGrid/);
  assert.match(settings, /自适应瀑布流/);
  // Exercise the real load/save and Home snapshot code with an in-memory ArkData store.
  const legacy = { gridColumns: 4, adaptiveGrid: false, compactMode: true, themeMode: 'dark' };
  const values = new Map([['active', 0], ['bank_0_count', 1], ['bank_0_0', JSON.stringify(legacy)]]);
  const preferences = { async getPreferences(_context, { name }) {
    assert.equal(name, 'qishui_v2_settings');
    return {
      get: async (key, fallback) => values.get(key) ?? fallback,
      put: async (key, value) => values.set(key, value),
      delete: async key => values.delete(key),
      flush: async () => {}
    };
  } };
  const ets = name => readFileSync(new URL(`../entry/src/main/ets/${name}.ets`, import.meta.url), 'utf8');
  const persist = Home.slice(Home.indexOf('  private persistSettings()'), Home.indexOf('  private applyColor('));
  const storageSource = `${ets('models/Wallpaper')}\n${ets('services/PreferencesStore')}\nclass HomeHarness { ${persist} }`
    .replace(/^import .*;\r?$/gm, '').replace(/\bexport (?=class)/g, '');
  const { PreferencesStore, HomeHarness } = new Function('preferences',
    `${stripTypeScriptTypes(storageSource, { mode: 'transform' })}; return { PreferencesStore, HomeHarness };`)(preferences);
  const context = {};
  const home = new HomeHarness();
  Object.assign(home, { context: () => context, updateBars() {}, settings: await PreferencesStore.loadSettings(context) });
  const compatibilityFields = ({ gridColumns, adaptiveGrid, compactMode, themeMode }) =>
    ({ gridColumns, adaptiveGrid, compactMode, themeMode });
  assert.deepEqual(compatibilityFields(home.settings), legacy);
  home.settings.themeMode = 'light';
  home.persistSettings();
  assert.deepEqual(compatibilityFields(await PreferencesStore.loadSettings(context)), { ...legacy, themeMode: 'light' });
  assert.deepEqual(compatibilityFields(JSON.parse(values.get(`bank_${values.get('active')}_0`))), { ...legacy, themeMode: 'light' });
  assert.equal(solidAccent('#FF2442'), '#C91D36');
});