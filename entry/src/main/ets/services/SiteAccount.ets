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

  // Exact public image hosts already observed on this site, never a suffix match.
  // Identity still comes exclusively from the current account's public header.
  static isTrustedAvatarUrl(value: string): boolean {
    if (value.length > 4096 || !/^https:\/\/(?:qishuibizhi\.com|a-ho-img\.dtstatic\.com|hbimg\.huabanimg\.com)(?::443)?\/[^\s\\#]*$/i.test(value)) {
      return false;
    }
    try {
      const decoded = decodeURIComponent(decodeURIComponent(value));
      return !/[\u0000-\u0020\\]/.test(decoded) &&
        !/(?:download|ticket|token|signature|credential|authorization|password|secret|x-amz-|x-oss-|[?&](?:auth|sign|sig|key|expires)=)/i.test(decoded);
    } catch (_) { return false; }
  }

  // Read only account identity exposed by the public responsive header.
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
        const publicAccount = (node) => {
          if (!node) return false;
          for (let current = node; current; current = current.parentElement) {
            if (current.hidden || current.getAttribute('aria-hidden') === 'true') return false;
            const currentStyle = getComputedStyle(current);
            if (currentStyle.visibility === 'hidden' || currentStyle.opacity === '0' ||
              (current !== node && currentStyle.display === 'none')) return false;
          }
          if (visible(node)) return true;
          const desktopAnchor = node.matches('header.header > .header-inner > a.header-account:not(.is-mobile)');
          const mobileButton = node.matches('header.header > div.header-inner > button.header-account.header-account-avatar[type="button"]');
          if (!desktopAnchor && !mobileButton) return false;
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
        const trustedAvatar = (href) => {
          if (typeof href !== 'string' || href.length > 4096 || /[\\u0000-\\u0020\\\\#]/.test(href)) return '';
          try {
            const image = new URL(href, location.href);
            if (image.protocol !== 'https:' || image.username || image.password ||
              (image.port && image.port !== '443') ||
              !['qishuibizhi.com', 'a-ho-img.dtstatic.com', 'hbimg.huabanimg.com'].includes(image.hostname)) return '';
            const decoded = decodeURIComponent(decodeURIComponent(image.href));
            if (/[\\u0000-\\u0020\\\\]/.test(decoded) ||
              /(?:download|ticket|token|signature|credential|authorization|password|secret|x-amz-|x-oss-|[?&](?:auth|sign|sig|key|expires)=)/i.test(decoded)) return '';
            return image.href;
          } catch (_) { return ''; }
        };
        const guests = Array.from(document.querySelectorAll('a.header-account.header-account-login'));
        const guest = guests.find(node => publicAccount(node) && node.textContent.trim() === '登录' &&
          trustedLink(node.getAttribute('href')) &&
          new URL(node.getAttribute('href'), location.href).pathname === '/account/login');
        const accounts = Array.from(document.querySelectorAll('a.header-account.header-account-avatar'));
        const publicAccounts = accounts.filter(node => {
          const name = (node.getAttribute('title') || '').trim();
          return publicAccount(node) && name && node.getAttribute('aria-label') === name + ' 的个人主页' &&
            trustedLink(node.getAttribute('href'));
        });
        const mobileAccounts = Array.from(document.querySelectorAll('button.header-account.header-account-avatar'));
        const publicMobileAccounts = mobileAccounts.filter(node => {
          if (!node.matches('header.header > div.header-inner > button.header-account.header-account-avatar[type="button"]') ||
            !publicAccount(node) || node.getAttribute('type') !== 'button' ||
            node.getAttribute('aria-haspopup') !== 'dialog') return false;
          const match = /^查看 (.+) 的账号信息$/.exec(node.getAttribute('aria-label') || '');
          return !!(match && match[1].trim());
        });
        const account = publicAccounts[0];
        const mobileAccount = publicMobileAccounts[0];
        const names = publicAccounts.map(node => node.getAttribute('title').trim()).concat(
          publicMobileAccounts.map(node => /^查看 (.+) 的账号信息$/.exec(node.getAttribute('aria-label'))[1].trim()));
        if (names.some(name => name !== names[0])) return JSON.stringify(result);
        if ((account || mobileAccount) && !guest) {
          const name = account ? account.getAttribute('title').trim().slice(0, 80) :
            /^查看 (.+) 的账号信息$/.exec(mobileAccount.getAttribute('aria-label'))[1].trim().slice(0, 80);
          const identityNode = account || mobileAccount;
          result.status = 'signedIn';
          result.evidence = 'public-header-user';
          result.displayName = name;
          result.profileUrl = account ? new URL(account.getAttribute('href'), location.href).href : location.origin + '/';
          const image = identityNode.querySelector('img');
          if (image) {
            // Prefer the image the browser actually displays, including CDN fallback.
            const source = image.currentSrc || image.getAttribute('src');
            result.avatar = trustedAvatar(source);
          }
        } else if (guest && !account && !mobileAccount) {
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
        if (typeof snapshot.avatar === 'string' && SiteAccount.isTrustedAvatarUrl(snapshot.avatar)) {
          profile.avatar = snapshot.avatar;
        }
      }
    } catch (_) {}
    return profile;
  }
}
