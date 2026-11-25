// Transpile actual Home navigation methods; ArkUI V1 @Watch is the harness boundary.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const root = '../entry/src/main/ets/';
const home = readFileSync(new URL(`${root}components/Home.ets`, import.meta.url), 'utf8');
const model = readFileSync(new URL(`${root}models/NavigationShellOptions.ets`, import.meta.url), 'utf8');
const immersive = readFileSync(new URL(`${root}components/ImmersiveNavigation.ets`, import.meta.url), 'utf8');
function method(name) {
  const match = new RegExp(`^  (?:private )?${name}\\(`, 'm').exec(home);
  assert.ok(match, `Actual Home method ${name} exists`);
  const opening = home.indexOf('{', match.index);
  let depth = 1;
  let end = opening + 1;
  for (; depth > 0 && end < home.length; end++) {
    if (home[end] === '{') depth++;
    if (home[end] === '}') depth--;
  }
  assert.equal(depth, 0);
  return home.slice(match.index, end);
}
const methods = ['aboutToAppear', 'syncNavigationOptions', 'selectTab', 'updateVisibleData',
  'dark', 'foreground', 'secondary', 'accentInk', 'onBackPress', 'scrollBottomInset'].map(method).join('\n');
const js = stripTypeScriptTypes(`${model.replace(/^@Observed\s*$/gm, '').replace(/export class/g, 'class')}
class HomeHarness { ${methods} }`, { mode: 'transform', sourceUrl: 'qishui-navigation.ts' });
const { NavigationLayout, NavigationShellOptions, NavigationShellContext, HomeHarness } = new Function('clearTimeout', 'setTimeout', `${js}\nreturn { NavigationLayout, NavigationShellOptions, NavigationShellContext, HomeHarness };`)(() => {}, () => 1);

function immersiveExpression(pattern) {
  const match = pattern.exec(immersive);
  assert.ok(match, `Actual immersive layout expression matches ${pattern}`);
  return new Function('NavigationLayout', `return function() { return ${match[1]}; };`)(NavigationLayout);
}
const immersiveHeight = immersiveExpression(/\.barHeight\(([^\n]+)\)/);
const immersiveMargin = immersiveExpression(/barBottomMargin: ([^\n]+),/);
const immersiveOpacity = immersiveExpression(/barOpacity: ([^\n]+),/);
const fallbackMargin = /\.margin\(\{ bottom: ([^\n]+) \}\)/g;
const basicShell = home.slice(home.indexOf('  private BasicNavigationShell('), home.indexOf('\n  build()'));
const fallbackMatch = [...basicShell.matchAll(fallbackMargin)];
assert.equal(fallbackMatch.length, 1, 'Fallback navigation has one bottom margin');
const basicMargin = new Function('NavigationLayout', `return function() { return ${fallbackMatch[0][1]}; };`)(NavigationLayout);
function createHome(wrapOptions = value => value) {
  const instance = new HomeHarness();
  Object.assign(instance, {
    navigationOptions: wrapOptions(new NavigationShellOptions()), navigationContext: new NavigationShellContext(), control: {}, settings: { themeMode: 'system', accentColor: '#087F8C' },
    systemDark: false, safeBottom: 0, safeLeft: 0, safeRight: 0, viewportWidth: 390, keyboardShown: false,
    keyword: 'old query', filter: '横屏', filePreview: '', portalOpen: false, detailOpen: false,
    catalogGeneration:0, favoritesOpen:false, downloadRefreshes: 0, visibleUpdates: 0,
    resumeDataset() {}, discoveryItems(){return [];}, favoriteItems(){return [];}, favoritesSource:{update(){}},
    restore() {}, visibleItems() { return []; }, reloadDownloads() { this.downloadRefreshes++; },
    cardSource: { update() { instance.visibleUpdates++; } }
  });
  let tab = 0;
  // Simulate only the ArkUI @Watch boundary. All handlers and synchronization are real Home methods.
  Object.defineProperty(instance, 'tab', { get: () => tab, set: value => {
    if (value === tab) return;
    tab = value;
    instance.updateVisibleData();
  } });
  instance.aboutToAppear();
  return instance;
}

test('navigation defaults to the official Logo red before user settings arrive', () => {
  assert.equal(new NavigationShellOptions().accentColor, '#FF2442');
});

test('both navigation bars rise 15vp and footers clear the bar with safeBottom counted once', () => {
  assert.equal(NavigationLayout.barHeight, 54);
  assert.equal(NavigationLayout.bottomGap, 35);
  assert.equal(NavigationLayout.contentGap, 17);
  const home = createHome();
  for (const safeBottom of [0, 16, 28, 48]) {
    home.safeBottom = safeBottom;
    home.syncNavigationOptions();
    const child = { options: home.navigationOptions };
    const margin = immersiveMargin.call(child);
    assert.equal(margin, safeBottom + 35);
    assert.equal(margin - (safeBottom + 20), 15, 'Lift is independent of system safe area');
    assert.equal(basicMargin.call(home), margin, 'Fallback and immersive bars align');
    assert.equal(immersiveHeight.call(child), 54);
    assert.equal(home.scrollBottomInset(), safeBottom + 106);
    assert.equal(home.scrollBottomInset() - margin - immersiveHeight.call(child), 17,
      'Footer has 17vp clearance above the bar without adding safeBottom twice');
  }
});

test('keyboard collapses immersive navigation and keeps only the small content inset', () => {
  const home = createHome();
  for (const safeBottom of [0, 28, 48]) {
    Object.assign(home, { safeBottom, keyboardShown: true });
    home.syncNavigationOptions();
    const child = { options: home.navigationOptions };
    assert.equal(immersiveHeight.call(child), 0);
    assert.equal(immersiveMargin.call(child), 0);
    assert.equal(immersiveOpacity.call(child), 0);
    assert.equal(home.scrollBottomInset(), 12);
    home.keyboardShown = false;
    home.syncNavigationOptions();
    assert.equal(immersiveHeight.call(child), 54);
    assert.equal(immersiveMargin.call(child), safeBottom + 35);
    assert.equal(immersiveOpacity.call(child), 1);
    assert.equal(home.scrollBottomInset(), safeBottom + 106);
  }
  assert.match(basicShell, /if \(!this\.keyboardShown\)/, 'Fallback is hidden while keyboard is shown');
});

test('builder retains plain context and observed ObjectLink options', () => {
  assert.match(model, /@Observed\s+export class NavigationShellOptions/);
  assert.doesNotMatch(model, /@Observed\s+export class NavigationShellContext/);
  assert.match(immersive, /@ObjectLink options: NavigationShellOptions/);
  assert.match(immersive, /options: context\.options/);
});

test('captured builder options update on the first direct 我的 click, without clicking 发现', () => {
  const home = createHome();
  const captured = home.navigationContext.options;
  assert.equal(captured, home.navigationOptions);
  captured.onChange(3);
  assert.equal(home.tab, 3);
  assert.equal(captured.index, 3);
  assert.equal(home.keyword, 'old query');
  assert.equal(home.filter, '横屏');
  assert.equal(home.navigationOptions, captured);
});

test('all tab transitions stay current through the same callback; native echo is harmless', () => {
  const home = createHome();
  const captured = home.navigationOptions;
  const callback = captured.onChange;
  for (const index of [3, 0, 2, 1, 3, 2, 0]) {
    callback(index);
    assert.equal(home.tab, index);
    assert.equal(captured.index, index);
    const updates = home.visibleUpdates;
    callback(index);
    assert.equal(home.visibleUpdates, updates);
    assert.equal(home.navigationOptions, captured);
    assert.equal(captured.onChange, callback);
  }
  assert.equal(home.downloadRefreshes, 2);
});

test('late safe area, resize, keyboard and theme values reach the initial captured object', () => {
  const home = createHome();
  const captured = home.navigationOptions;
  assert.equal(home.settings.accentColor, '#087F8C', 'Initialization preserves the saved accent color');
  assert.equal(captured.accentColor, '#087F8C', 'Navigation uses the saved accent rather than its model default');
  Object.assign(home, { safeBottom: 28, safeLeft: 12, safeRight: 20, viewportWidth: 720, keyboardShown: true, systemDark: true });
  home.settings.accentColor = '#FFFFFF';
  home.syncNavigationOptions();
  assert.equal(captured.safeBottom, 28);
  assert.equal(captured.width, 688);
  assert.equal(captured.keyboardShown, true);
  assert.equal(captured.dark, true);
  assert.equal(captured.accentColor, '#FFFFFF');
  assert.equal(captured.accentInk, '#000000');
  assert.equal(captured.foreground, home.foreground());
  assert.equal(captured.secondary, home.secondary());
  Object.assign(home, { safeBottom: 0, viewportWidth: 10, keyboardShown: false });
  home.settings.themeMode = 'light';
  home.syncNavigationOptions();
  assert.equal(captured.width, 1);
  assert.equal(captured.safeBottom, 0);
  assert.equal(captured.keyboardShown, false);
  assert.equal(captured.dark, false);
});

test('plain builder holder preserves nested observation through compiler argument unwrapping', () => {
  // Model ArkUI GetRawObject and @ObjectLink subscription at the boundary;
  // actual aboutToAppear/sync/select handlers provide the holder and updates.
  const rawValues = new WeakMap();
  const subscribers = new WeakMap();
  const home = createHome(raw => {
    const proxy = new Proxy(raw, { set(target, key, value) {
      const changed = target[key] !== value;
      target[key] = value;
      if (changed) for (const listener of subscribers.get(proxy)) listener(key, value);
      return true;
    } });
    rawValues.set(proxy, raw);
    subscribers.set(proxy, []);
    return proxy;
  });
  const getRawObject = value => rawValues.get(value) ?? value;
  const capturedContext = getRawObject(home.navigationContext);
  const childOptions = capturedContext.options;
  assert.equal(childOptions, home.navigationOptions);
  assert.notEqual(childOptions, getRawObject(home.navigationOptions));
  assert.ok(subscribers.has(childOptions), 'ObjectLink must receive the observed proxy');
  const changes = [];
  subscribers.get(childOptions).push((key, value) => { if (key === 'index') changes.push(value); });
  childOptions.onChange(3);
  childOptions.onChange(0);
  assert.deepEqual(changes, [3, 0]);
});

test('page back delegates to Home and synchronizes navigation to discovery immediately', () => {
  const home = createHome();
  const captured = home.navigationOptions;
  captured.onChange(3);
  assert.equal(home.control.onBack(), true);
  assert.equal(home.tab, 0);
  assert.equal(captured.index, 0);
});
