import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const read = p => readFileSync(new URL(`../entry/src/main/ets/${p}`, import.meta.url), 'utf8');

test('My page uses theme-independent, high-contrast text and fill for default red capsules', () => {
  const home = read('components/Home.ets');
  const settings = home.slice(home.indexOf('private SettingsPage()'), home.indexOf('private DetailPage()'));
  assert.equal(settings.match(/solidAccent\(this.settings.accentColor\)/g)?.length, 4);
  assert.equal(settings.match(/solidAccentInk\(this.settings.accentColor\)/g)?.length, 4);
  const model = read('models/BrowseHeader.ets');
  const colors = model.slice(model.indexOf('export function solidAccent'));
  const js = stripTypeScriptTypes(colors.replaceAll('export function', 'function'), { mode: 'transform' });
  const { solidAccent, solidAccentInk } = new Function(`${js}\nreturn { solidAccent, solidAccentInk };`)();
  const fill = solidAccent('#FF2442');
  assert.equal(fill, '#C91D36');
  assert.equal(solidAccentInk('#FF2442'), '#FFFFFF');
  const channels = [1, 3, 5].map(start => parseInt(fill.slice(start, start + 2), 16) / 255);
  const luminance = channels.reduce((sum, c, i) => sum + [0.2126, 0.7152, 0.0722][i] *
    (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4), 0);
  assert.ok(1.05 / (luminance + 0.05) >= 4.5);
});
