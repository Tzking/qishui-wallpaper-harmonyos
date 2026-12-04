import { AccountProfile } from '../models/AccountProfile';

class AccountSnapshot {
  origin: string = '';
  status: string = 'unknown';
  evidence: string = '';
  displayName: string = '';
  avatar: string = '';
  profileUrl: string = '';
  dialogObserved: boolean = false;
  imageRemaining: number = -1;
  videoRemaining: number = -1;
  balancesKnown: boolean = false;
}

export class SiteAccount {
  static readonly LOGIN_URL: string = 'https://qishuibizhi.com/account/login?tab=1';

  static isTrustedUrl(url: string): boolean {
    return /^https:\/\/qishuibizhi\.com(?::443)?(?:[/?#][^\s\\]*|$)$/i.test(url);
  }

  // A dedicated public personal path needs its own identifier segment. The root,
  // /me, login and other account-generic routes are navigation targets only and
  // never prove that two observations are the same person.
  static identityPath(value: string): string {
    const match = /^https:\/\/qishuibizhi\.com(?::443)?(\/[^?#\s\\]*)/i.exec(value);
    if (!match) { return ''; }
    const path = match[1];
    const segments = path.split('/').filter((part: string) => part.length > 0);
    if (segments.length < 2) { return ''; }
    const head = segments[0].toLowerCase();
    if (head === 'account' || head === 'login' || head === 'signin' || head === 'signup' ||
      head === 'register' || head === 'me' || head === 'user' || head === 'users' ||
      head === 'help' || head === 'about') { return ''; }
    return path.slice(0, 200);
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
      const result = { origin: location.origin, status: 'unknown', evidence: '', displayName: '', avatar: '', profileUrl: '',
        dialogObserved: false, imageRemaining: -1, videoRemaining: -1, balancesKnown: false };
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
          // Balances are read only from the visible 个人信息 dialog on the same
          // origin. Each of the two public controls is matched by its exact
          // accessible name 图片余额：N，查看说明 / 视频余额：N，查看说明 (full or
          // half width colon and comma). No generic class guess and no derived
          // value is ever used; conflicting repeated labels are rejected and an
          // absent control stays -1.
          const hiddenChain = (node) => {
            for (let current = node; current; current = current.parentElement) {
              if (current.hidden || current.getAttribute('aria-hidden') === 'true') return true;
              const currentStyle = getComputedStyle(current);
              if (currentStyle.visibility === 'hidden' || currentStyle.opacity === '0' ||
                (current !== node && currentStyle.display === 'none')) return true;
            }
            return false;
          };
          const normalizeDigits = (value) => value.replace(/[０-９]/g, digit => String(digit.charCodeAt(0) - 0xFF10));
          const balanceOf = (label) => {
            const normalized = normalizeDigits(label).replace(/，/g, ',');
            const match = /^\\s*(图片|视频)余额\\s*[:：]\\s*([0-9]{1,6})\\s*,\\s*查看说明\\s*$/.exec(normalized.trim());
            if (!match) return null;
            return { kind: match[1], value: Number(match[2]) };
          };
          const dialogLike = Array.from(document.querySelectorAll('[role="dialog"], dialog[open]')).filter(node => {
            if (!visible(node) || hiddenChain(node)) return false;
            const titledBy = node.getAttribute('aria-labelledby');
            const labelledTitle = titledBy ? titledBy.split(/\\s+/).some(id => {
              const label = document.getElementById(id);
              return !!(label && visible(label) && !hiddenChain(label) && (label.textContent || '').trim() === '个人信息');
            }) : false;
            const ariaTitle = node.getAttribute('aria-label') === '个人信息';
            const headings = Array.from(node.querySelectorAll('h1, h2, h3, h4, [role="heading"]'))
              .filter(label => visible(label) && !hiddenChain(label));
            return ariaTitle || labelledTitle || headings.some(label => (label.textContent || '').trim() === '个人信息');
          });
          if (dialogLike.length > 0) {
            result.dialogObserved = true;
            // A control must belong to the identified 个人信息 dialog itself; a
            // nested dialog inside it is a different surface and is excluded.
            const nestedDialog = (node, dialog) => {
              for (let current = node.parentElement; current && current !== dialog; current = current.parentElement) {
                if (current.getAttribute('role') === 'dialog' ||
                  (current.tagName === 'DIALOG' && current.hasAttribute('open'))) return true;
              }
              return false;
            };
            const byKind = { 图片: [], 视频: [] };
            dialogLike.forEach(dialog => {
              Array.from(dialog.querySelectorAll('button[aria-label], [role="button"][aria-label]')).forEach(node => {
                if (!visible(node) || hiddenChain(node) || nestedDialog(node, dialog)) return;
                const parsed = balanceOf(node.getAttribute('aria-label') || '');
                if (parsed) byKind[parsed.kind].push(parsed.value);
              });
            });
            const agreed = (list) => list.length > 0 && list.every(value => value === list[0]) ? list[0] : -1;
            result.imageRemaining = agreed(byKind['图片']);
            result.videoRemaining = agreed(byKind['视频']);
            result.balancesKnown = result.imageRemaining >= 0 || result.videoRemaining >= 0;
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
    profile.balancesKnown = false;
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
          profile.identityKey = SiteAccount.identityPath(snapshot.profileUrl);
        }
        if (typeof snapshot.avatar === 'string' && SiteAccount.isTrustedAvatarUrl(snapshot.avatar)) {
          profile.avatar = snapshot.avatar;
        }
        profile.dialogObserved = snapshot.dialogObserved === true;
        if (snapshot.balancesKnown === true) {
          if (typeof snapshot.imageRemaining === 'number' && Number.isInteger(snapshot.imageRemaining) &&
            snapshot.imageRemaining >= 0 && snapshot.imageRemaining <= 999999) {
            profile.imageRemaining = snapshot.imageRemaining;
            profile.balancesKnown = true;
          }
          if (typeof snapshot.videoRemaining === 'number' && Number.isInteger(snapshot.videoRemaining) &&
            snapshot.videoRemaining >= 0 && snapshot.videoRemaining <= 999999) {
            profile.videoRemaining = snapshot.videoRemaining;
            profile.balancesKnown = true;
          }
        }
      }
    } catch (_) {}
    return profile;
  }
}
