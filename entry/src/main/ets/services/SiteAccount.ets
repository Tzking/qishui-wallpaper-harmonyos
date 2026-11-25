import { AccountProfile } from '../models/AccountProfile';

class AccountSnapshot {
  origin: string = '';
  status: string = 'unknown';
  evidence: string = '';
  displayName: string = '';
  avatar: string = '';
  profileUrl: string = '';
}

export class SiteAccount {
  static readonly LOGIN_URL: string = 'https://qishuibizhi.com/account/login?tab=1';

  static isTrustedUrl(url: string): boolean {
    return /^https:\/\/qishuibizhi\.com(?::443)?(?:[/?#][^\s\\]*|$)$/i.test(url);
  }

  // Public header renderer verified in /_next/static/chunks/2smt-r6ln9c_4.js:
  // account.user -> a.header-account.header-account-avatar, title=user.name,
  // aria-label=user.name + ' 的个人主页'; otherwise the explicit login anchor.
  // Inspect only public header DOM. Never inspect page internals or credential fields.
  static buildAccountScript(): string {
    return `(() => {
      const result = { origin: location.origin, status: 'unknown', evidence: '', displayName: '', avatar: '', profileUrl: '' };
      try {
        if (location.origin !== 'https://qishuibizhi.com') return JSON.stringify(result);
        const visible = (node) => {
          if (!node || !node.getClientRects().length) return false;
          const style = getComputedStyle(node);
          return style.display !== 'none' && style.visibility !== 'hidden' && style.opacity !== '0';
        };
        // Mobile CSS hides the desktop public account copy; the menu copy only
        // exists while open. Accept that exact responsive copy, never arbitrary
        // hidden account nodes or an explicitly hidden/transparent ancestor.
        const publicAccount = (node) => {
          if (!node) return false;
          for (let current = node; current; current = current.parentElement) {
            if (current.hidden || current.getAttribute('aria-hidden') === 'true') return false;
            const currentStyle = getComputedStyle(current);
            if (currentStyle.visibility === 'hidden' || currentStyle.opacity === '0' ||
              (current !== node && currentStyle.display === 'none')) return false;
          }
          if (visible(node)) return true;
          if (!node || !node.matches('header.header > .header-inner > a.header-account:not(.is-mobile)')) return false;
          const header = node.closest('header.header');
          const toggle = header && header.querySelector('.header-inner > button.menu-toggle');
          const style = getComputedStyle(node);
          return visible(header) && visible(toggle) && style.display === 'none' &&
            style.visibility === 'visible' && style.opacity !== '0';
        };
        const trustedLink = (href) => {
          if (typeof href !== 'string' || href.indexOf(String.fromCharCode(92)) >= 0) return false;
          const link = new URL(href, location.href);
          return link.origin === location.origin && !link.username && !link.password &&
            (!link.port || link.port === '443');
        };
        const guests = Array.from(document.querySelectorAll('a.header-account.header-account-login'));
        const guest = guests.find(node => publicAccount(node) && node.textContent.trim() === '登录' &&
          trustedLink(node.getAttribute('href')) &&
          new URL(node.getAttribute('href'), location.href).pathname === '/account/login');
        const accounts = Array.from(document.querySelectorAll('a.header-account.header-account-avatar'));
        const account = accounts.find(node => {
          const name = (node.getAttribute('title') || '').trim();
          return publicAccount(node) && name && node.getAttribute('aria-label') === name + ' 的个人主页' &&
            trustedLink(node.getAttribute('href'));
        });
        if (account && !guest) {
          result.status = 'signedIn';
          result.evidence = 'public-header-user';
          result.displayName = account.getAttribute('title').trim().slice(0, 80);
          result.profileUrl = new URL(account.getAttribute('href'), location.href).href;
          const image = account.querySelector('img');
          if (image) {
            const source = image.getAttribute('src');
            if (source && trustedLink(source)) result.avatar = new URL(source, location.href).href;
          }
        } else if (guest && !account) {
          result.status = 'guest';
          result.evidence = 'public-header-login';
        }
      } catch (_) { result.status = 'unknown'; result.evidence = ''; }
      return JSON.stringify(result);
    })()`;
  }

  static normalize(raw: string): AccountProfile {
    const profile = new AccountProfile();
    try {
      // ArkWeb versions may return a JSON string directly or quote that string once.
      let value: string = raw;
      if (value.startsWith('"')) {
        value = JSON.parse(value) as string;
      }
      const snapshot = JSON.parse(value) as AccountSnapshot;
      if (!snapshot || snapshot.origin !== 'https://qishuibizhi.com') { return profile; }
      if (snapshot.status === 'guest' && snapshot.evidence === 'public-header-login') {
        profile.status = 'guest';
      } else if (snapshot.status === 'signedIn' && snapshot.evidence === 'public-header-user' &&
        typeof snapshot.displayName === 'string' && snapshot.displayName.trim().length > 0) {
        profile.status = 'signedIn';
        profile.displayName = snapshot.displayName.trim().slice(0, 80);
        if (typeof snapshot.profileUrl === 'string' && SiteAccount.isTrustedUrl(snapshot.profileUrl)) {
          profile.profileUrl = snapshot.profileUrl;
        }
        if (typeof snapshot.avatar === 'string' && SiteAccount.isTrustedUrl(snapshot.avatar)) {
          profile.avatar = snapshot.avatar;
        }
      }
    } catch (_) {}
    return profile;
  }
}
