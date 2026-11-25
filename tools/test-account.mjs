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
const methods = portal.slice(portal.indexOf('  aboutToAppear()'), portal.indexOf('  private back()'));
const source = `${model}\n${service}\nclass PortalHarness {\n${methods}\n}`
  .replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+(?=class\b)/g, '');
const js = stripTypeScriptTypes(source, { mode: 'transform', sourceUrl: 'qishui-account.ts' });
const { SiteAccount, AccountProfile, PortalHarness } = new Function('webview', `${js}\nreturn { SiteAccount, AccountProfile, PortalHarness };`)(
  { WebCookieManager: { saveCookieAsync: async () => {} }, WebviewController: class {} });
const origin = 'https://qishuibizhi.com';
const signed = { origin, status: 'signedIn', evidence: 'public-header-user', displayName: '壁纸用户', avatar: `${origin}/avatar.png`, profileUrl: `${origin}/me` };
const guest = { origin, status: 'guest', evidence: 'public-header-login' };
const plain = value => JSON.parse(JSON.stringify(value));

function anchor({ name = '', href = '/me', label = `${name} 的个人主页`, text = '', visible = true, image = '' } = {}) {
  return {
    textContent: text,
    matches: () => false,
    getClientRects: () => visible ? [{}] : [],
    getAttribute: key => ({ title: name, 'aria-label': label, href })[key] ?? null,
    querySelector: selector => selector === 'img' && image ? { getAttribute: () => image } : null
  };
}
function accountButton({ name = 'Example User', ariaLabel = `查看 ${name} 的账号信息`, type = 'button', haspopup = 'dialog', visible = true, image = '/avatar.png', inHeader = true, hidden = false, ancestorHidden = false } = {}) {
  const button = anchor({ visible, image });
  button.textContent = '';
  button.getAttribute = key => ({
    type, title: '账号信息', 'aria-haspopup': haspopup, 'aria-label': ariaLabel
  })[key] ?? null;
  button.querySelector = selector => selector === 'img' && image ? {
    getAttribute: key => ({ src: image, alt: '' })[key] ?? null
  } : null;
  button.hidden = hidden;
  button.matches = selector => selector === 'header.header > div.header-inner > button.header-account.header-account-avatar[type="button"]' && inHeader;
  if (inHeader) {
    const inner = anchor();
    const header = anchor();
    const toggle = anchor({ visible: true });
    inner.parentElement = header;
    header.querySelector = () => toggle;
    header.style = { display: 'block', visibility: 'visible', opacity: '1' };
    inner.style = { display: ancestorHidden ? 'none' : 'flex', visibility: 'visible', opacity: '1' };
    button.parentElement = inner;
    button.closest = selector => selector === 'header.header' ? header : null;
  }
  button.style = { display: visible ? 'block' : 'none', visibility: 'visible', opacity: '1' };
  return button;
}
function execute({ guests = [], accounts = [], mobileAccounts = [], pageOrigin = origin, fail = false } = {}) {
  const document = {
    querySelectorAll: selector => {
      if (fail) throw new Error('DOM unavailable');
      if (selector === 'a.header-account.header-account-login') return guests;
      if (selector === 'a.header-account.header-account-avatar') return accounts;
      if (selector === 'button.header-account.header-account-avatar') return mobileAccounts;
      throw new Error(`Unexpected DOM selector ${selector}`);
    }
  };
  for (const property of ['cookie', 'localStorage', 'sessionStorage']) {
    Object.defineProperty(document, property, { get() { throw new Error(`Sensitive read: ${property}`); } });
  }
  const context = { document, location: { origin: pageOrigin, href: `${pageOrigin}/` }, URL,
    getComputedStyle: node => ({ display: 'block', visibility: 'visible', opacity: '1', ...node.style }) };
  return SiteAccount.normalize(vm.runInNewContext(SiteAccount.buildAccountScript(), context, { timeout: 1000 }));
}

function responsiveAnchor({ name = '', hidden = false, toggleVisible = true, transparent = false, ancestorHidden = false } = {}) {
  const node = anchor({ name, text: name ? '' : '登录', href: name ? '/me' : '/account/login?tab=1', visible: false });
  const toggle = anchor({ visible: toggleVisible });
  const header = anchor();
  const inner = anchor();
  header.querySelector = () => toggle;
  inner.parentElement = header;
  inner.style = { display: ancestorHidden ? 'none' : 'block' };
  node.parentElement = inner;
  node.hidden = hidden;
  node.style = { display: 'none', opacity: transparent ? '0' : '1' };
  node.matches = selector => selector === 'header.header > .header-inner > a.header-account:not(.is-mobile)';
  node.closest = () => header;
  return node;
}

test('responsive public desktop header remains usable with mobile menu closed', () => {
  assert.equal(execute({ guests: [responsiveAnchor()] }).status, 'guest');
  assert.equal(execute({ accounts: [responsiveAnchor({ name: '移动用户' })] }).displayName, '移动用户');
  for (const options of [{ hidden: true }, { toggleVisible: false }, { transparent: true }, { ancestorHidden: true }]) {
    assert.equal(execute({ guests: [responsiveAnchor(options)] }).status, 'unknown');
    assert.equal(execute({ accounts: [responsiveAnchor({ ...options, name: '隐藏用户' })] }).status, 'unknown');
  }
  assert.equal(execute({ guests: [responsiveAnchor()], accounts: [anchor({ name: '矛盾用户' })] }).status, 'unknown');
  const transparentAncestor = anchor({ name: '透明父节点中的用户' });
  transparentAncestor.parentElement = anchor();
  transparentAncestor.parentElement.style = { opacity: '0' };
  assert.equal(execute({ accounts: [transparentAncestor] }).status, 'unknown');
  const explicitlyHidden = anchor({ name: '伪可见用户' });
  explicitlyHidden.hidden = true;
  assert.equal(execute({ accounts: [explicitlyHidden] }).status, 'unknown');
});

test('mobile public header button identifies an account with a responsive hidden copy', () => {
  const account = accountButton({ visible: false });
  assert.deepEqual(plain(execute({ mobileAccounts: [account] })), {
    status: 'signedIn', displayName: 'Example User', avatar: `${origin}/avatar.png`, profileUrl: `${origin}/`
  });
  assert.equal(execute({ mobileAccounts: [accountButton({ visible: true, name: 'Visible User' })] }).displayName, 'Visible User');
  assert.equal(execute({ mobileAccounts: [accountButton({ image: 'https://evil.example/avatar.png' })] }).avatar, '');
});

test('mobile account button requires exact header shape, identity label, type and dialog semantics', () => {
  for (const options of [
    { ariaLabel: 'Example User 的个人主页' },
    { ariaLabel: '查看 的账号信息' },
    { type: 'submit' },
    { haspopup: 'menu' },
    { inHeader: false }
  ]) {
    assert.equal(execute({ mobileAccounts: [accountButton(options)] }).status, 'unknown');
  }
  for (const visible of [true, false]) {
    for (const options of [{ hidden: true }, { ancestorHidden: true }]) {
      assert.equal(execute({ mobileAccounts: [accountButton({ ...options, visible })] }).status, 'unknown');
    }
  }
  for (const property of ['visibility', 'opacity']) {
    const account = accountButton();
    account.parentElement.style[property] = property === 'visibility' ? 'hidden' : '0';
    assert.equal(execute({ mobileAccounts: [account] }).status, 'unknown');
  }
  const ariaHidden = accountButton();
  ariaHidden.parentElement.getAttribute = key => key === 'aria-hidden' ? 'true' : null;
  assert.equal(execute({ mobileAccounts: [ariaHidden] }).status, 'unknown');
  const closedHeader = accountButton({ visible: false });
  closedHeader.closest('header.header').querySelector = () => anchor({ visible: false });
  assert.equal(execute({ mobileAccounts: [closedHeader] }).status, 'unknown');
});

test('mobile public account and guest evidence conflict conservatively', () => {
  const account = accountButton({ visible: false });
  assert.equal(execute({ mobileAccounts: [account], guests: [responsiveAnchor()] }).status, 'unknown');
  assert.equal(execute({ mobileAccounts: [account], accounts: [anchor({ name: 'Desktop User' })] }).status, 'unknown');
  assert.equal(execute({ mobileAccounts: [account, accountButton({ name: 'Different User' })] }).status, 'unknown');
  assert.equal(execute({ accounts: [anchor({ name: 'User One' }), anchor({ name: 'User Two' })] }).status, 'unknown');
  assert.equal(execute({ mobileAccounts: [account, accountButton()], accounts: [anchor({ name: 'Example User' })] }).status, 'signedIn');
});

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

test('avatar is limited to official or exact observed public image hosts without credentials', () => {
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

test('current account header preserves exact public CDN avatar URLs and never uses other images', () => {
  for (const host of ['a-ho-img.dtstatic.com', 'hbimg.huabanimg.com']) {
    const avatar = `https://${host}/uploads/avatar-user.jpg?x-image-process=image/resize,w_100`;
    assert.equal(SiteAccount.normalize(JSON.stringify({ ...signed, avatar })).avatar, avatar);
    assert.equal(execute({ mobileAccounts: [accountButton({ image: avatar })] }).avatar, avatar);
    const node = anchor({ name: '当前账号', image: '/user-avatar-default.jpg' });
    node.querySelector = selector => selector === 'img' ? { currentSrc: avatar, getAttribute: () => '/user-avatar-default.jpg' } : null;
    assert.equal(execute({ accounts: [node] }).avatar, avatar, 'use displayed account img currentSrc');
    for (const bad of [
      `https://${host}.evil.example/a.jpg`, `https://evil.${host}/a.jpg`,
      `https://user@${host}/a.jpg`, `https://user:pass@${host}/a.jpg`,
      `https://${host}:8443/a.jpg`, `http://${host}/a.jpg`,
      `https://${host}/a.jpg?token=secret`, `https://${host}/a.jpg?%74oken=secret`,
      `https://${host}/a.jpg?%2574oken=secret`, `https://${host}/a.jpg?Signature=secret`,
      `https://${host}/a.jpg?X-Amz-Credential=secret`, `https://${host}/a.jpg?sig=secret`,
      `https://${host}/a.jpg#fragment`, `https://${host}/a.jpg?key=secret`
    ]) {
      assert.equal(SiteAccount.normalize(JSON.stringify({ ...signed, avatar: bad })).avatar, '', bad);
      assert.equal(execute({ mobileAccounts: [accountButton({ image: bad })] }).avatar, '', bad);
    }
  }
  assert.equal(execute().avatar, '', 'no header means no account avatar');
});

function avatarHarness() {
  const avatar = readFileSync(new URL(`${root}components/AccountAvatar.ets`, import.meta.url), 'utf8');
  const methods = avatar.slice(avatar.indexOf('  aboutToAppear()'), avatar.indexOf('  build()'));
  const jobs = [];
  class Ticket { cancelled = false; cancel() { this.cancelled = true; } }
  const loader = { load(url, width, height, ticket) {
    return new Promise((resolve, reject) => jobs.push({ url, width, height, ticket, resolve, reject }));
  } };
  const js = stripTypeScriptTypes(`class AvatarHarness { ${methods} }`, { mode: 'transform' });
  const Avatar = new Function('PublicImageLoader', 'PublicImageTicket', 'SiteAccount', `${js}; return AvatarHarness`)(loader, Ticket, SiteAccount);
  const h = new Avatar();
  Object.assign(h, { url: 'https://a-ho-img.dtstatic.com/uploads/account.jpg', identity: 'user-A', generation: 0, alive: false });
  return { h, jobs };
}

const tickAvatar = async () => { for (let i = 0; i < 8; i++) await Promise.resolve(); };

test('account avatar cancels requests and rejects late pixels after account identity changes', async () => {
  const { h, jobs } = avatarHarness();
  h.aboutToAppear();
  assert.equal(jobs.length, 1);
  assert.deepEqual([jobs[0].width, jobs[0].height], [156, 156]);
  h.identity = 'user-B'; // Same URL still invalidates account A's outstanding request.
  h.sourceChanged();
  assert.equal(jobs[0].ticket.cancelled, true);
  let oldReleased = 0;
  const oldPixels = { release: async () => { oldReleased++; } };
  jobs[0].resolve(oldPixels);
  await tickAvatar();
  assert.equal(oldReleased, 1);
  assert.equal(h.pixels, undefined);
  let currentReleased = 0;
  const pixels = { release: async () => { currentReleased++; } };
  jobs[1].resolve(pixels);
  await tickAvatar();
  assert.equal(h.pixels, pixels);
  h.identity = '';
  h.url = '';
  h.sourceChanged();
  assert.equal(h.pixels, undefined, 'sign out immediately clears the displayed avatar');
  assert.equal(currentReleased, 1);
  assert.equal(jobs.length, 2);
});

test('account avatar retains person fallback for invalid sources, failures and disappear', async () => {
  const { h, jobs } = avatarHarness();
  h.identity = '';
  h.aboutToAppear();
  assert.equal(jobs.length, 0);
  h.identity = 'user-A';
  h.url = 'https://evil.example/avatar.jpg';
  h.sourceChanged();
  assert.equal(jobs.length, 0);
  h.url = 'https://hbimg.huabanimg.com/account.jpg';
  h.sourceChanged();
  jobs[0].reject(new Error('HTTP 403'));
  await tickAvatar();
  assert.equal(h.pixels, undefined);
  h.sourceChanged();
  h.aboutToDisappear();
  assert.equal(jobs[1].ticket.cancelled, true);
  let released = false;
  jobs[1].resolve({ release: async () => { released = true; } });
  await tickAvatar();
  assert.equal(h.pixels, undefined);
  assert.equal(released, true);
});

function harness(results) {
  const h = new PortalHarness();
  Object.assign(h, { accountPollTimer: -1, accountPollEpoch: 0, accountPollUntil: 0, serviceVisible: false });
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

test('duplicate and nested popup requests are explicitly rejected without replacing the active controller', () => {
  const { h } = harness([signed]);
  const calls = [];
  const first = { setWebController: controller => calls.push(['first', controller]) };
  h.openPopup(first, false);
  const controller = h.popupController;
  h.openPopup({ setWebController: controller => calls.push(['duplicate', controller]) }, false);
  h.openPopup({ setWebController: controller => calls.push(['nested', controller]) }, true);
  assert.equal(h.popupController, controller);
  assert.equal(h.popupHandler, first);
  assert.deepEqual(calls, [['duplicate', null], ['nested', null]]);
});

test('SPA route change invalidates an earlier guest read before publishing the new account', async () => {
  let release;
  const { h } = harness([() => new Promise(resolve => { release = resolve; }), signed]);
  h.serviceVisible = true;
  const previous = h.refreshAccount();
  h.historyChanged(false);
  release(JSON.stringify(guest));
  assert.equal((await previous).status, 'unknown');
  assert.equal((await h.refreshAccount()).status, 'signedIn');
  assert.deepEqual(h.events, ['signedIn']);
  h.serviceVisible = false;
  h.serviceVisibilityChanged();
  assert.equal(h.accountPollTimer, -1);
});

test('visible SPA observation reads late hydration, stops at its deadline and clears on hide', async t => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: 1000 });
  const { h, reads } = harness([signed]);
  h.serviceVisible = true;
  h.serviceVisibilityChanged();
  assert.equal(reads(), 0);
  t.mock.timers.tick(2000);
  for (let i = 0; i < 20; i++) await Promise.resolve();
  assert.equal(reads(), 1);
  assert.deepEqual(h.events, ['signedIn']);
  t.mock.timers.setTime(h.accountPollUntil);
  t.mock.timers.tick(2000);
  for (let i = 0; i < 20; i++) await Promise.resolve();
  assert.equal(reads(), 1, 'The two minute window cannot keep polling');
  h.serviceVisibilityChanged();
  h.serviceVisible = false;
  h.serviceVisibilityChanged();
  t.mock.timers.tick(3000);
  assert.equal(reads(), 1, 'Hidden catalog service performs no observation reads');
  assert.equal(h.accountPollTimer, -1);
});

test('guest account navigation stores login URL even before a Web controller is attached', () => {
  const homeSource = readFileSync(new URL(`${root}components/Home.ets`, import.meta.url), 'utf8');
  const match = /  private openAccount\(\): void \{[\s\S]*?\n  \}/.exec(homeSource);
  assert.ok(match);
  const openPortal = /  private openPortal\(url: string\): void \{[\s\S]*?\n  \}/.exec(homeSource);
  assert.ok(openPortal);
  const source = stripTypeScriptTypes(`class HomeHarness { ${match[0]} ${openPortal[0]} }`, { mode: 'transform' });
  const HomeHarness = new Function('SiteAccount', `${source}; return HomeHarness;`)(SiteAccount);
  const h = new HomeHarness();
  Object.assign(h, { account: { status: 'guest' }, originalBusy: false, portalUrl: origin + '/',
    portalControl: { currentUrl: () => '', navigate() { throw new Error('Web not attached'); } } });
  h.openAccount();
  assert.equal(h.portalUrl, SiteAccount.LOGIN_URL);
  assert.equal(h.portalOpen, true);
});

function navigationHarness() {
  const { h } = harness([guest]);
  const loaded = [];
  Object.assign(h, { controllerReady: false, pendingNavigation: '', url: origin + '/', control: {},
    downloadDelegate: Object.fromEntries(['onBeforeDownload', 'onDownloadUpdated', 'onDownloadFinish',
      'onDownloadFailed'].map(name => [name, () => {}])) });
  h.controller.loadUrl = url => loaded.push(url);
  h.controller.setDownloadDelegate = () => {};
  h.aboutToAppear();
  const attached = /\.onControllerAttached\(\(\) => \{([\s\S]*?)\}\)/.exec(portal);
  assert.ok(attached, 'Execute the actual Browser controller-attached callback');
  return { h, loaded, attach(controller = h.controller, isPopup = false) {
    new Function('controller', 'isPopup', attached[1]).call(h, controller, isPopup);
  } };
}

test('pre-attach URL watcher and control callback both load the saved login intent after actual attachment callback', () => {
  for (const route of ['prop', 'control']) {
    const { h, loaded, attach } = navigationHarness();
    if (route === 'prop') {
      h.url = SiteAccount.LOGIN_URL;
      h.updateUrl();
    } else {
      h.control.openAccount();
    }
    assert.deepEqual(loaded, [], 'No controller API is used before attach');
    assert.equal(h.pendingNavigation, SiteAccount.LOGIN_URL);
    attach({ setDownloadDelegate() {} }, true);
    assert.equal(h.controllerReady, false, 'A popup attach cannot consume the main pending URL');
    assert.deepEqual(loaded, []);
    attach();
    assert.deepEqual(loaded, [SiteAccount.LOGIN_URL]);
    assert.equal(h.pendingNavigation, '');
    attach();
    assert.deepEqual(loaded, [SiteAccount.LOGIN_URL], 'Consumed intent is not replayed');
  }
});

test('pending navigation keeps the latest allowed URL and is discarded on disappearance', () => {
  const { h, loaded, attach } = navigationHarness();
  h.control.navigate(SiteAccount.LOGIN_URL);
  h.control.navigate(origin + '/me');
  h.control.navigate('javascript:alert(1)');
  attach();
  assert.deepEqual(loaded, [origin + '/me']);
  h.controllerReady = false;
  h.control.navigate(SiteAccount.LOGIN_URL);
  h.aboutToDisappear();
  assert.equal(h.pendingNavigation, '');
  attach();
  assert.deepEqual(loaded, [origin + '/me']);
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
