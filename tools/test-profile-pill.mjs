import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const read = p => readFileSync(new URL(`../entry/src/main/ets/${p}`, import.meta.url), 'utf8');

test('My page uses theme-independent, high-contrast text and fill for default red capsules', () => {
  const home = read('components/Home.ets');
  const settings = home.slice(home.indexOf('private SettingsPage()'), home.indexOf('private DetailPage()'));
  // Check each surviving accent capsule, not the total number of helper calls.
  const buttons = [...settings.matchAll(/^\s*Button\(([^\r\n]*)\r?\n((?:[ \t]+\.[^\r\n]*\r?\n)*)/gm)];
  const capsule = (label, declaration) => {
    const matches = buttons.filter(([, start]) => declaration.test(start));
    assert.equal(matches.length, 1, `Find exactly one ${label} button declaration`);
    return matches[0][1] + matches[0][2];
  };
  for (const [label, declaration] of [
    ['account management / login', /^this\.account\.status === 'signedIn' \? '管理账号' : '官网登录'\)/],
    ['apply accent color', /^'应用'\)/]
  ]) {
    const button = capsule(label, declaration);
    assert.match(button, /\.backgroundColor\(solidAccent\(this\.settings\.accentColor\)\)/, `${label}: contrast-safe fill`);
    assert.match(button, /\.fontColor\(solidAccentInk\(this\.settings\.accentColor\)\)/, `${label}: matching ink`);
  }
  const theme = capsule('theme selector', /^mode === 'system' \? '跟随系统'/);
  assert.match(theme, /\.backgroundColor\(this\.settings\.themeMode === mode \? solidAccent\(this\.settings\.accentColor\) : this\.pageBackground\(\)\)/);
  assert.match(theme, /\.fontColor\(this\.settings\.themeMode === mode \? solidAccentInk\(this\.settings\.accentColor\) : this\.foreground\(\)\)/);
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
