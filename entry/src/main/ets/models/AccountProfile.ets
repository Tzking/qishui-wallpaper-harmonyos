export class AccountProfile {
  status: string = 'unknown';
  displayName: string = '';
  avatar: string = '';
  // Navigation target only. Never used as identity evidence.
  profileUrl: string = '';
  // Verified dedicated public personal path derived from the trusted header link.
  // Empty when only the site root, /me, login or other generic route is available.
  identityKey: string = '';
  // True only when this read actually observed the visible 个人信息 dialog.
  // Distinguishes "dialog absent" from "dialog present but a field missing".
  dialogObserved: boolean = false;
  // Monotonic document/session token assigned by the portal on publish. A change
  // means reload, navigation, window replacement or another document session.
  sessionToken: number = 0;
  // Balances confirmed by the visible public 个人信息 dialog. -1 means no
  // confirmed value may be displayed.
  imageRemaining: number = -1;
  videoRemaining: number = -1;
  balancesKnown: boolean = false;
}
