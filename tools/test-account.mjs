// Run with Node 24: node tools/test-account.mjs
// Transpile the actual ArkTS service and actual portal account methods.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
import vm from 'node:vm';

const root = '../entry/src/main/ets/';
const model = readFileSync(new URL(`${root}models/AccountProfile.ets`, import.meta.url), 'utf8');
const service = readFileSync(new URL(`${root}services/SiteAccount.ets`, import.meta.url), 'utf8');
const portal = readFileSync(new URL(`${root}components/WebPortal.ets`, import.meta.url), 'utf8');
const methods = portal.slice(portal.indexOf('  private activeController()'), portal.indexOf('  private back()'));
const source = `${model}\n${service}\nclass PortalHarness {\n${methods}\n}`
  .replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+(?=class\b)/g, '');
const js = stripTypeScriptTypes(source, { mode: 'transform', sourceUrl: 'qishui-account.ts' });
const { SiteAccount, AccountProfile, PortalHarness } = new Function('webview', `${js}\nreturn { SiteAccount, AccountProfile, PortalHarness };`)(
  { WebCookieManager: { saveCookieAsync: async () => {} } });
const origin = 'https://qishuibizhi.com';
const signed = { origin, status: 'signedIn', evidence: 'public-header-user', displayName: '壁纸用户', avatar: `${origin}/avatar.png`, profileUrl: `${origin}/me` };
const guest = { origin, status: 'guest', evidence: 'public-header-login' };
const plain = value => JSON.parse(JSON.stringify(value));

function anchor({ name = '', href = '/me', label = `${name} 的个人主页`, text = '', visible = true, image = '' } = {}) {
  return {
    textContent: text,
    getClientRects: () => visible ? [{}] : [],
    getAttribute: key => ({ title: name, 'aria-label': label, href })[key] ?? null,
    querySelector: selector => selector === 'img' && image ? { getAttribute: () => image } : null
  };
}
function execute({ guests = [], accounts = [], pageOrigin = origin, fail = false } = {}) {
  const document = {
    querySelectorAll: selector => {
      if (fail) throw new Error('DOM unavailable');
      if (selector === 'a.header-account.header-account-login') return guests;
      if (selector === 'a.header-account.header-account-avatar') return accounts;
      throw new Error(`Unexpected DOM selector ${selector}`);
    }
  };
  for (const property of ['cookie', 'localStorage', 'sessionStorage']) {
    Object.defineProperty(document, property, { get() { throw new Error(`Sensitive read: ${property}`); } });
  }
  const context = { document, location: { origin: pageOrigin, href: `${pageOrigin}/` }, URL,
    getComputedStyle: () => ({ display: 'block', visibility: 'visible', opacity: '1' }) };
  return SiteAccount.normalize(vm.runInNewContext(SiteAccount.buildAccountScript(), context, { timeout: 1000 }));
}

test('explicit visible official login anchor is guest; absent or hidden anchor stays unknown', () => {
  const login = anchor({ href: '/account/login?tab=1', text: '登录' });
  assert.equal(execute({ guests: [login] }).status, 'guest');
  assert.equal(execute().status, 'unknown');
  assert.equal(execute({ guests: [anchor({ href: '/account/login', text: '登录', visible: false })] }).status, 'unknown');
  assert.equal(execute({ guests: [anchor({ href: 'https://evil.example/account/login', text: '登录' })] }).status, 'unknown');
});

test('public user header requires visible name, matching accessible label and official link', () => {
  const account = anchor({ name: '壁纸用户', image: '/avatar.png' });
  assert.deepEqual(plain(execute({ accounts: [account] })), { status: 'signedIn', displayName: '壁纸用户', avatar: `${origin}/avatar.png`, profileUrl: `${origin}/me` });
  for (const account of [anchor(), anchor({ name: '壁纸用户', label: '登录' }),
    anchor({ name: '壁纸用户', href: 'https://evil.example/me' }), anchor({ name: '壁纸用户', visible: false })]) {
    assert.equal(execute({ accounts: [account] }).status, 'unknown');
  }
  assert.equal(execute({ accounts: [account], guests: [anchor({ href: '/account/login', text: '登录' })] }).status, 'unknown');
});

test('profile URL follows the actual visible user link and rejects nonofficial, credentialed or non443 targets', () => {
  const href = `${origin}/profile/visible-user?tab=account`;
  assert.equal(execute({ accounts: [anchor({ name: '用户', href })] }).profileUrl, href);
  assert.equal(SiteAccount.normalize(JSON.stringify({ ...signed, profileUrl: `${origin}:443/profile/user` })).profileUrl,
    `${origin}:443/profile/user`);
  for (const profileUrl of ['http://qishuibizhi.com/me', 'https://evil.example/me',
    'https://qishuibizhi.com.evil.example/me', 'https://name@qishuibizhi.com/me',
    'https://name:secret@qishuibizhi.com/me', 'https://qishuibizhi.com:8443/me',
    'https://qishuibizhi.com\\\\@evil.example/me', 'javascript:alert(1)', '/me']) {
    assert.equal(SiteAccount.normalize(JSON.stringify({ ...signed, profileUrl })).profileUrl, '');
    if (profileUrl !== '/me') {
      assert.equal(execute({ accounts: [anchor({ name: '用户', href: profileUrl })] }).status, 'unknown');
    }
  }
  for (const status of ['guest', 'unknown']) {
    assert.equal(SiteAccount.normalize(JSON.stringify({ ...signed, status, profileUrl: href })).profileUrl, '');
  }
});

test('avatar is limited to official HTTPS without userinfo or non443 ports in both DOM and normalization', () => {
  for (const avatar of [`${origin}/avatar.png`, `${origin}:443/avatar.png`]) {
    assert.equal(SiteAccount.normalize(JSON.stringify({ ...signed, avatar })).avatar, avatar);
    assert.equal(execute({ accounts: [anchor({ name: '用户', image: avatar })] }).avatar,
      `${origin}/avatar.png`);
  }
  for (const avatar of ['http://qishuibizhi.com/avatar.png', 'https://third-party.example/avatar.png',
    'https://qishuibizhi.com.evil.example/avatar.png', 'https://name@qishuibizhi.com/avatar.png',
    'https://name:secret@qishuibizhi.com/avatar.png', 'https://qishuibizhi.com:8443/avatar.png',
    'https://127.0.0.1/avatar.png', 'https://192.168.1.1/avatar.png', 'https://10.0.0.1/avatar.png',
    'https://[::1]/avatar.png', 'https://localhost/avatar.png', 'file:///avatar.png', 'data:image/png;base64,AAAA']) {
    assert.equal(SiteAccount.normalize(JSON.stringify({ ...signed, avatar })).avatar, '');
    const profile = execute({ accounts: [anchor({ name: '用户', image: avatar })] });
    assert.equal(profile.status, 'signedIn');
    assert.equal(profile.avatar, '');
  }
  for (const status of ['guest', 'unknown']) {
    assert.equal(SiteAccount.normalize(JSON.stringify({ ...signed, status })).avatar, '');
  }
});

test('untrusted origin and script errors stay unknown; no credential or internal state APIs', () => {
  assert.equal(execute({ pageOrigin: 'https://qishuibizhi.com.evil.example', accounts: [anchor({ name: '用户' })] }).status, 'unknown');
  assert.equal(execute({ fail: true }).status, 'unknown');
  assert.doesNotMatch(SiteAccount.buildAccountScript(), /cookie|storage|__react|fiber|\bfetch\b|XMLHttpRequest|\binput\b|\.click\(/i);
  assert.equal(SiteAccount.isTrustedUrl('https://qishuibizhi.com.evil.example/'), false);
  assert.equal(SiteAccount.isTrustedUrl('https://qishuibizhi.com@evil.example/'), false);
  assert.equal(SiteAccount.isTrustedUrl('http://qishuibizhi.com/'), false);
  assert.equal(SiteAccount.isTrustedUrl(`${origin}/account/login?tab=1`), true);
});

test('normalize handles ArkWeb quoting, malformed and contradictory payloads conservatively', () => {
  assert.equal(SiteAccount.normalize(JSON.stringify(JSON.stringify(signed))).status, 'signedIn');
  for (const raw of ['', 'undefined', 'null', '[]', '{}', '{broken', JSON.stringify({ ...signed, origin: 'https://evil.example' }),
    JSON.stringify({ ...signed, evidence: '' }), JSON.stringify({ ...signed, displayName: '' }),
    JSON.stringify({ ...guest, evidence: 'public-header-user' })]) {
    assert.deepEqual(plain(SiteAccount.normalize(raw)), plain(new AccountProfile()));
  }
  assert.equal(SiteAccount.normalize(JSON.stringify({ ...signed, avatar: 'javascript:alert(1)' })).avatar, '');
});

function harness(results) {
  const h = new PortalHarness();
  let reads = 0;
  h.accountGeneration = 0;
  h.controllerReady = true;
  h.popupOpen = false;
  h.events = [];
  h.controller = {
    getUrl: () => `${origin}/`,
    runJavaScript: () => {
      const result = results[Math.min(reads++, results.length - 1)];
      return typeof result === 'function' ? result() : Promise.resolve(JSON.stringify(result));
    },
    refresh: () => {
      h.events.push('main-refresh');
      // Browser pageEnd after the replacement document has loaded.
      setTimeout(() => { h.accountLoading = false; }, 0);
    }
  };
  h.onAccountChanged = profile => h.events.push(profile.status);
  h.onClose = () => h.events.push('close');
  return { h, reads: () => reads };
}

test('portal retries hydration, coalesces refreshes and inspects active popup', async () => {
  const { h, reads } = harness([guest, signed]);
  const task = h.refreshAccount();
  assert.equal(h.refreshAccount(), task);
  assert.equal((await task).status, 'signedIn');
  assert.equal(reads(), 2);
  h.popupOpen = true;
  h.popupController = { getUrl: () => `${origin}/`, runJavaScript: async () => JSON.stringify(signed) };
  h.controller.getUrl = () => 'https://external.example/';
  assert.equal((await h.refreshAccount()).status, 'signedIn');
});

test('ArkWeb JavaScript rejection is unknown and untrusted controllers are never evaluated', async () => {
  const { h, reads } = harness([() => Promise.reject(new Error('renderer unavailable'))]);
  assert.equal((await h.readAccount(h.controller)).status, 'unknown');
  h.controller.getUrl = () => 'https://qishuibizhi.com.evil.example/';
  assert.equal((await h.readAccount(h.controller)).status, 'unknown');
  assert.equal(reads(), 1);
});

test('navigation invalidates stale account responses', async () => {
  let release;
  const { h } = harness([() => new Promise(resolve => { release = resolve; })]);
  const task = h.refreshAccount();
  h.invalidateAccount();
  release(JSON.stringify(signed));
  assert.equal((await task).status, 'unknown');
  assert.deepEqual(h.events, []);
});

test('closing waits for account refresh and has bounded completion for stalled JavaScript', async () => {
  const { h } = harness([() => new Promise(() => {})]);
  const started = Date.now();
  await h.finish();
  assert.ok(Date.now() - started < 4500, 'close must not hang on page JavaScript');
  assert.deepEqual(h.events, ['unknown', 'close']);
});

test('finish preserves popup login until main reload completes and Home dismiss still reads signed in', async () => {
  const { h } = harness([guest]);
  let mainLoaded = false;
  let mainReads = 0;
  let notifyRefresh;
  const refreshStarted = new Promise(resolve => { notifyRefresh = resolve; });
  h.popupOpen = true;
  h.popupController = {
    getUrl: () => `${origin}/`,
    runJavaScript: async () => {
      h.events.push('popup-read');
      return JSON.stringify(signed);
    }
  };
  h.controller.runJavaScript = async () => {
    mainReads++;
    h.events.push('main-read');
    return JSON.stringify(mainLoaded ? signed : guest);
  };
  h.controller.refresh = () => {
    h.events.push('main-refresh');
    notifyRefresh();
  };
  let homeDismiss;
  h.onClose = () => {
    h.events.push('close');
    // Mirrors Home.closePortal: it awaits dismiss before changing the URL.
    homeDismiss = h.dismiss();
  };
  const finishing = h.finish();
  await refreshStarted;
  assert.equal(mainReads, 0, 'the old guest main document must not be inspected');
  assert.equal(h.events.includes('close'), false, 'onClose must wait for main reload');
  assert.ok(h.events.indexOf('popup-read') < h.events.indexOf('main-refresh'));
  assert.equal(h.accountLoading, true);
  mainLoaded = true;
  h.accountLoading = false; // Browser pageEnd for the new authenticated document.
  await finishing;
  await homeDismiss;
  assert.ok(h.events.indexOf('main-refresh') < h.events.indexOf('main-read'));
  assert.ok(h.events.indexOf('main-read') < h.events.indexOf('close'));
  assert.ok(mainReads >= 2, 'Home dismiss must also inspect the reloaded main document');
  assert.equal(h.events.includes('guest'), false);
  assert.equal(h.events.at(-1), 'signedIn');
  assert.equal(h.closing, false);
});

test('an old popup close cannot dismiss a replacement popup while account refresh is pending', async () => {
  const { h } = harness([signed]);
  let release;
  h.popupOpen = true;
  h.popupController = {
    getUrl: () => `${origin}/`,
    runJavaScript: () => new Promise(resolve => { release = resolve; })
  };
  const closing = h.closePopup();
  // Navigation clears the old popup; windowNew then attaches a new controller.
  h.clearPopup();
  h.invalidateAccount();
  const replacement = { getUrl: () => `${origin}/`, runJavaScript: async () => JSON.stringify(signed) };
  h.popupController = replacement;
  h.popupOpen = true;
  h.invalidateAccount();
  release(JSON.stringify(signed));
  await closing;
  assert.equal(h.popupOpen, true);
  assert.equal(h.popupController, replacement);
  assert.deepEqual(h.events, []);
});

test('manual account refresh waits for a replacement document instead of rereading stale guest DOM', async () => {
  const { h, reads } = harness([signed]);
  let completeLoad;
  h.controller.refresh = () => {
    h.events.push('main-refresh');
    completeLoad = () => { h.accountLoading = false; };
  };
  const task = h.reloadAccount();
  assert.equal(reads(), 0);
  assert.equal((await h.refreshAccount()).status, 'unknown');
  assert.equal(reads(), 0, 'loading DOM must never publish a guest result');
  assert.deepEqual(h.events, ['main-refresh']);
  completeLoad();
  assert.equal((await task).status, 'signedIn');
  assert.equal(reads(), 1);
  assert.deepEqual(h.events, ['main-refresh', 'signedIn']);
});

test('a reload abandoned for another window never publishes the old document account', async () => {
  const { h, reads } = harness([signed]);
  h.controller.refresh = () => h.events.push('main-refresh');
  const task = h.reloadAccount();
  h.popupOpen = true;
  h.popupController = { getUrl: () => `${origin}/`, runJavaScript: async () => JSON.stringify(signed) };
  assert.equal((await task).status, 'unknown');
  assert.equal(reads(), 0);
  assert.deepEqual(h.events, ['main-refresh']);
});

test('dismiss reads the active account before allowing Home to navigate away', async () => {
  let resolveRead;
  const { h } = harness([() => new Promise(resolve => { resolveRead = resolve; })]);
  let dismissed = false;
  const task = h.dismiss().then(() => { dismissed = true; });
  await Promise.resolve();
  assert.equal(dismissed, false);
  resolveRead(JSON.stringify(signed));
  await task;
  assert.equal(dismissed, true);
  assert.deepEqual(h.events, ['signedIn']);
});

test('closing popup reads its account before refreshing the existing main session', async () => {
  const { h } = harness([signed]);
  h.popupOpen = true;
  h.popupController = { getUrl: () => `${origin}/`, runJavaScript: async () => JSON.stringify(signed) };
  await h.closePopup();
  assert.equal(h.popupOpen, false);
  assert.deepEqual(h.events.slice(0, 2), ['signedIn', 'main-refresh']);
  await h.refreshAccount();
});
