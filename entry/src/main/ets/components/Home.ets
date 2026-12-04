import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { Wallpaper, AppSettings } from '../models/Wallpaper';
import { WallpaperDataSource } from '../models/WallpaperDataSource';
import { PreviewSequence, buildPreviewSequence, previewNeighbour } from '../models/PreviewSequence';
import { PreferencesStore } from '../services/PreferencesStore';
import { DownloadStore, DownloadRecord } from '../services/DownloadStore';
import { PreviewDownload } from '../services/PreviewDownload';
import { OriginalSource, OriginalDownloadSnapshot, OriginalTicket, OriginalPreparation,
  OriginalTarget, DownloadBinding } from '../services/OriginalSource';
import { DownloadManager } from './DownloadManager';
import { HdImagePreview } from './HdImagePreview';
import { ImmersivePreviewPager } from './ImmersivePreviewPager';
import { AccountAvatar } from './AccountAvatar';
import { CatalogSession } from '../models/CatalogSession';
import { NativeCategoryPage } from './NativeCategoryPage';
import { NativeVideoPreview } from './NativeVideoPreview';
import { DiscoveryItem } from '../models/SiteDiscoveryData';
import { SiteCatalog } from '../services/SiteCatalog';
import { SiteSearch } from '../services/SiteSearch';
import { WebPortal, PortalControl } from '../components/WebPortal';
import { PublicThumbnail } from './PublicThumbnail';
import { NavigationShellOptions, NavigationShellContext, NavigationLayout } from '../models/NavigationShellOptions';
import { AccountProfile } from '../models/AccountProfile';
import { SiteAccount } from '../services/SiteAccount';
import { BrowseHeaderScroll, solidAccent, solidAccentInk, waterfallColumnsTemplate, preferredCardWidth } from '../models/BrowseHeader';

class CatalogPayload {
  items: Wallpaper[] = [];
  hasMore: boolean = true;
  matched: boolean = false;
  empty: boolean = false;
  loading: boolean = false;
}

export class HomeControl {
  onBack: () => boolean = () => false;
  onShow: () => void = () => {};
}

@Component
export struct Home {
  control: HomeControl = new HomeControl();
  @BuilderParam navigationShell: (context: NavigationShellContext, content: () => void) => void = this.BasicNavigationShell;
  @StorageLink('systemDark') @Watch('updateBars') private systemDark: boolean = false;
  @StorageLink('safeTop') private safeTop: number = 0;
  @StorageLink('safeBottom') @Watch('syncNavigationOptions') private safeBottom: number = 0;
  @StorageLink('safeLeft') @Watch('syncNavigationOptions') private safeLeft: number = 0;
  @StorageLink('safeRight') @Watch('syncNavigationOptions') private safeRight: number = 0;
  @StorageLink('keyboardShown') @Watch('syncNavigationOptions') private keyboardShown: boolean = false;
  @StorageLink('foregroundTick') @Watch('onForegroundChanged') private foregroundTick: number = 0;
  @State private account: AccountProfile = new AccountProfile();
  @State private accountRefreshing: boolean = false;
  @State private accountAvatarFailed: boolean = false;
  @State private settings: AppSettings = new AppSettings();
  @State @Watch('updateVisibleData') private tab: number = 0;
  @State @Watch('updateVisibleData') private items: Wallpaper[] = [];
  @State @Watch('updateFavoritesData') private favorites: Wallpaper[] = [];
  @State private downloads: DownloadRecord[] = [];
  @State @Watch('updateVisibleData') private keyword: string = '';
  @State @Watch('updateVisibleData') private searchTerm: string = '';
  @State @Watch('updateVisibleData') private searchResults: Wallpaper[] = [];
  private searchController: TextInputController = new TextInputController();
  private catalogGeneration: number = 0;
  private searchEmptySince: number = 0;
  @State @Watch('updateVisibleData') private filter: string = '全部';
  @State @Watch('updateVisibleData') private category: string = '手机壁纸';
  @State private catalogLoading: boolean = true;
  @State private catalogError: boolean = false;
  @State private hasMore: boolean = true;
  @State @Watch('updateFavoritesData') private favoritesOpen: boolean = false;
  @State @Watch('updateFavoritesData') private localFavoritesKeyword: string = '';
  @State @Watch('updateFavoritesData') private localFavoritesFilter: string = '全部';
  @State private categoryResumeKey: number = 0;
  @State private categoryScrollTopKey: number = 0;
  @State private discoveryExpanded: boolean = true;
  private readonly discoveryScroll: BrowseHeaderScroll = new BrowseHeaderScroll();
  private lastNavTapIndex: number = -1;
  private lastNavTapAt: number = 0;
  @State private categoryActive: boolean = true;
  @State private videoOpen: boolean = false;
  @State private selectedVideoSource: string = '';
  @State private selectedVideoTitle: string = '';
  @State private selectedVideoPoster: string = '';
  @State private selectedVideoPageUrl: string = '';
  @State private detailOpen: boolean = false;
  @State private selected: Wallpaper = new Wallpaper();
  @State private previewSequence: PreviewSequence = new PreviewSequence();
  private previewGeneration: number = 0;
  private previewController: SwiperController = new SwiperController();
  @State private portalOpen: boolean = false;
  @State private portalUrl: string = 'https://qishuibizhi.com/';
  @State private previewBusy: boolean = false;
  @State private originalBusy: boolean = false;
  @State private originalStatus: string = '';
  @State private originalItemId: string = '';
  @State private originalNeedsAction: boolean = false;
  @State private originalSavedPath: string = '';
  @State private favoriteBusy: boolean = false;
  @State private accountUncertain: boolean = false;
  private portalClosing: boolean = false;
  private originalSource: OriginalSource = new OriginalSource();
  // Detail preflight: armed once per opened item/page generation. It is read-only
  // and its result is reused by the later authorizing download; it never clicks
  // the primary/secondary controls and never pages the public feed.
  private detailTicket: OriginalTicket = new OriginalTicket();
  private detailTicketSeq: number = 0;
  private detailPreparation: OriginalPreparation = new OriginalPreparation();
  private detailPreparationTask: Promise<void> | undefined = undefined;
  @State private colorInput: string = '#FF2442';
  @State @Watch('syncNavigationOptions') private viewportWidth: number = 390;
  @State private navigationOptions: NavigationShellOptions = new NavigationShellOptions();
  @State private filePreview: string = '';
  @State private filePreviewName: string = '';
  @State private filePreviewSize: number = 0;
  private navigationContext: NavigationShellContext = new NavigationShellContext();
  private portalControl: PortalControl = new PortalControl();
  private cardSource: WallpaperDataSource = new WallpaperDataSource();
  private favoritesSource: WallpaperDataSource = new WallpaperDataSource();
  private favoritesScroller: Scroller = new Scroller();
  private settingsScroller: Scroller = new Scroller();
  private downloadsScroller: Scroller = new Scroller();
  private catalogScrollers: Map<string, Scroller> = new Map<string, Scroller>();
  private catalogSession: CatalogSession = new CatalogSession();
  private timer: number = -1;
  private collecting: boolean = false;
  private serviceAttached: boolean = false;
  private lastBackAt: number = 0;
  private alive: boolean = true;

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private dark(): boolean {
    return this.settings.themeMode === 'dark' || (this.settings.themeMode === 'system' && this.systemDark);
  }
  private pageBackground(): string { return this.dark() ? '#0D1219' : '#F5F7F9'; }
  private accentWash(): string { return `#${this.dark() ? '18' : '0D'}${this.settings.accentColor.slice(1)}`; }
  private surface(): string { return this.dark() ? '#19212B' : '#FFFFFF'; }
  private foreground(): string { return this.dark() ? '#F3F5F7' : '#17212B'; }
  private secondary(): string { return this.dark() ? '#AAB2BD' : '#606B78'; }
  private line(): string { return this.dark() ? '#333A43' : '#E3E8EE'; }
  private accentInk(): string {
    const hex = this.settings.accentColor.slice(1);
    const rgb: number[] = [parseInt(hex.slice(0, 2), 16), parseInt(hex.slice(2, 4), 16), parseInt(hex.slice(4, 6), 16)];
    const linear = rgb.map((value: number) => value / 255 <= 0.04045 ? value / 3294.6 : Math.pow((value / 255 + 0.055) / 1.055, 2.4));
    return linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722 > 0.179 ? '#000000' : '#FFFFFF';
  }
  private toast(message: string): void {
    try { this.getUIContext().getPromptAction().showToast({ message: message }); } catch (_) {}
  }

  aboutToAppear(): void {
    this.control.onBack = () => this.onBackPress();
    this.control.onShow = () => { this.refreshAccount(false, false); };
    this.alive = true;
    this.navigationContext.options = this.navigationOptions;
    this.navigationOptions.onChange = (index: number) => this.selectTab(index);
    this.navigationOptions.onTabTap = (index: number) => this.handleNavTap(index);
    this.syncNavigationOptions();
    this.restore();
    this.timer = setTimeout(() => { this.serviceAttached = true; this.collect(0); }, 2500);
  }
  aboutToDisappear(): void {
    this.control.onBack = () => false;
    this.control.onShow = () => {};
    this.alive = false;
    this.originalSource.cancel();
    this.catalogGeneration++;
    clearTimeout(this.timer);
    this.clearBalanceSnapshot();
  }
  private async restore(): Promise<void> {
    this.settings = await PreferencesStore.loadSettings(this.context());
    this.colorInput = this.settings.accentColor;
    this.favorites = await PreferencesStore.loadFavorites(this.context());
    const cache = await PreferencesStore.loadCachedWallpapers(this.context());
    ['手机壁纸', '电脑壁纸', '头像'].forEach((key: string) => { this.catalogSession.get(key, cache); });
    if (this.items.length === 0 && cache.length > 0) { this.items = this.catalogSession.get(this.category, cache).items; }
    this.reloadDownloads();
    this.updateBars();
  }
  private updateBars(): void {
    this.syncNavigationOptions();
    try {
      window.getLastWindow(this.context()).then((win: window.Window) => {
        win.setWindowBackgroundColor(this.pageBackground());
        win.setWindowSystemBarProperties({ statusBarColor: '#00000000',
          statusBarContentColor: this.foreground(), navigationBarColor: '#00000000',
          navigationBarContentColor: this.foreground() }).catch(() => {});
      }).catch(() => {});
    } catch (_) {}
  }
  private persistSettings(): void {
    const snapshot = new AppSettings();
    snapshot.accentColor = this.settings.accentColor;
    snapshot.themeMode = this.settings.themeMode;
    // Kept only so an already stored value round-trips; layout no longer reads it.
    snapshot.gridColumns = this.settings.gridColumns;
    snapshot.adaptiveGrid = this.settings.adaptiveGrid;
    snapshot.compactMode = this.settings.compactMode;
    PreferencesStore.saveSettings(this.context(), snapshot).catch(() => this.toast('设置保存失败，请重试'));
    this.updateBars();
  }
  private applyColor(value: string): void {
    if (!/^#[0-9a-fA-F]{6}$/.test(value)) {
      this.toast('请输入 # 加六位十六进制颜色');
      return;
    }
    this.settings.accentColor = value.toUpperCase();
    this.colorInput = this.settings.accentColor;
    this.persistSettings();
  }
  private favorite(item: Wallpaper): boolean {
    return this.favorites.some((entry: Wallpaper) => entry.id === item.id);
  }
  private async toggleFavorite(item: Wallpaper): Promise<void> {
    if (this.favoriteBusy) { return; }
    const before = this.favorites;
    const added = !this.favorite(item);
    this.favoriteBusy = true;
    this.favorites = added ? [item, ...before] : before.filter((entry: Wallpaper) => entry.id !== item.id);
    try {
      await PreferencesStore.saveFavorites(this.context(), this.favorites);
      this.toast(added ? '已加入本地收藏' : '已取消收藏');
    } catch (_) {
      this.favorites = before;
      this.toast('收藏保存失败，已恢复原状态，请重试');
    } finally { this.favoriteBusy = false; }
  }
  private async rememberOriginal(item: Wallpaper, source: string): Promise<void> {
    item.originalUrl = source;
    this.items = this.items.map((entry: Wallpaper) => entry.id === item.id ? item : entry);
    this.searchResults = this.searchResults.map((entry: Wallpaper) => entry.id === item.id ? item : entry);
    const until = Date.now() + 2000;
    while (this.favoriteBusy && this.alive && Date.now() < until) {
      await new Promise<void>((resolve) => { setTimeout(resolve, 50); });
    }
    if (this.favoriteBusy || !this.alive) { return; }
    if (this.favorite(item)) {
      this.favorites = this.favorites.map((entry: Wallpaper) => entry.id === item.id ? item : entry);
      try { await PreferencesStore.saveFavorites(this.context(), this.favorites); }
      catch (_) { this.toast('原图已下载，收藏信息更新失败，请稍后重试'); }
    }
  }
  private reloadDownloads(): void {
    try { this.downloads = DownloadStore.list(this.context()); } catch (_) {
      console.warn('[QishuiDiag] download.list.refreshFailed');
      this.toast('下载列表读取失败');
    }
  }
  private async exportFile(record: DownloadRecord): Promise<void> {
    try {
      if (await DownloadStore.exportFile(this.context(), record)) { this.toast('已保存到所选位置'); }
    } catch (_) { this.toast('文件保存失败，请重试'); }
  }
  private async savePreview(): Promise<void> {
    if (this.previewBusy) { return; }
    const item = this.selected;
    this.previewBusy = true;
    try {
      await PreviewDownload.save(this.context(), item);
      this.reloadDownloads();
      this.toast('预览图已保存到下载，可导出到文件');
    } catch (_) { this.toast('预览保存失败，请重试或下载原图'); }
    this.previewBusy = false;
  }
  private onForegroundChanged(): void {
    if (this.alive) { this.refreshAccount(false, false); }
  }
  @State private balanceSnapshotAt: number = 0;
  private balanceExpiryTimer: number = -1;
  private clearBalanceSnapshot(): void {
    if (this.balanceExpiryTimer !== -1) { clearTimeout(this.balanceExpiryTimer); this.balanceExpiryTimer = -1; }
    this.balanceSnapshotAt = 0;
  }
  private armBalanceExpiry(delay: number): void {
    if (this.balanceExpiryTimer !== -1) { clearTimeout(this.balanceExpiryTimer); this.balanceExpiryTimer = -1; }
    this.balanceExpiryTimer = setTimeout(() => {
      this.balanceExpiryTimer = -1;
      this.balanceSnapshotAt = 0;
    }, delay);
  }
  private receiveAccount(profile: AccountProfile): void {
    if (!this.alive) { return; }
    const now = Date.now();
    const hasBalance = profile.balancesKnown && (profile.imageRemaining >= 0 || profile.videoRemaining >= 0);
    const sameVerifiedIdentity = this.account.status !== 'unknown' &&
      this.account.identityKey.length > 0 && profile.identityKey.length > 0 &&
      profile.identityKey === this.account.identityKey;
    if (this.balanceExpiryTimer !== -1) { clearTimeout(this.balanceExpiryTimer); this.balanceExpiryTimer = -1; }
    if (profile.status !== 'signedIn') {
      this.balanceSnapshotAt = 0;
    } else if (hasBalance) {
      this.balanceSnapshotAt = now;
      this.armBalanceExpiry(120000);
    } else if (!profile.dialogObserved && sameVerifiedIdentity &&
      this.balanceSnapshotAt > 0 && now - this.balanceSnapshotAt <= 120000) {
      // No stable header name or avatar is identity evidence. Preserve the last
      // dialog-confirmed balance only while both sides expose the same verified
      // identity path and the original confirmation is still inside its deadline.
      profile.imageRemaining = this.account.imageRemaining;
      profile.videoRemaining = this.account.videoRemaining;
      profile.balancesKnown = this.account.balancesKnown;
      this.armBalanceExpiry(120000 - (now - this.balanceSnapshotAt));
    } else {
      this.balanceSnapshotAt = 0;
    }
    this.accountUncertain = profile.status === 'unknown';
    if (profile.avatar !== this.account.avatar) { this.accountAvatarFailed = false; }
    this.account = profile;
  }
  private async refreshAccount(notify: boolean = false, reload: boolean = false): Promise<void> {
    if (this.accountRefreshing || this.originalBusy || !this.alive) { return; }
    this.accountRefreshing = true;
    const reloadSession = notify || reload;
    if (reloadSession) { this.catalogGeneration++; clearTimeout(this.timer); this.categoryActive = false; }
    try {
      const profile = await this.portalControl.refreshAccount(notify || reload);
      this.receiveAccount(profile);
      if (notify && this.alive) {
        this.toast(profile.status === 'signedIn' ? '已同步官网账号状态' :
          (profile.status === 'guest' ? '当前尚未登录' : '暂未确认账号状态，请打开官网查看'));
      }
    } catch (_) {
      if (notify && this.alive) { this.toast('账号状态读取失败，请重试'); }
    } finally {
      this.accountRefreshing = false;
      if (reloadSession && this.alive && !this.portalOpen) { this.resumeDataset(); }
    }
  }
  private openAccount(): void {
    if (this.originalBusy) { this.toast('原图正在处理中，请稍候'); return; }
    if (this.account.status === 'signedIn') {
      this.openPortal(this.account.profileUrl || 'https://qishuibizhi.com/');
    } else {
      this.openPortal(SiteAccount.LOGIN_URL);
    }
  }
  // Only a value confirmed by the public 个人信息 dialog of the current,
  // verified account session is shown. Unknown, guest, switched-account and
  // missing-field states stay neutral; nothing is derived or remembered.
  private remainingImages(): number {
    if (this.account.status !== 'signedIn' || this.accountUncertain ||
      this.balanceSnapshotAt <= 0 || Date.now() - this.balanceSnapshotAt > 120000) { return -1; }
    const value = this.account.imageRemaining;
    return Number.isInteger(value) && value >= 0 ? value : -1;
  }
  private remainingVideos(): number {
    if (this.account.status !== 'signedIn' || this.accountUncertain ||
      this.balanceSnapshotAt <= 0 || Date.now() - this.balanceSnapshotAt > 120000) { return -1; }
    const value = this.account.videoRemaining;
    return Number.isInteger(value) && value >= 0 ? value : -1;
  }
  private balanceLabel(kind: string, value: number): string {
    if (value >= 0) { return `${kind}余额 ${value}`; }
    return this.account.status === 'signedIn' ? `${kind}余额以官网为准` : `前往官网查看${kind}余额`;
  }
  private balanceAccessibility(kind: string, value: number): string {
    if (value >= 0) { return `${kind}余额：${value}，来自官网个人信息`; }
    return this.account.status === 'signedIn' ?
      `${kind}余额未确认，以官网个人信息为准` : `${kind}余额未知，前往官网登录查看`;
  }
  private openPortal(url: string): void {
    if (this.originalBusy) { this.toast('原图正在处理中，请稍候'); return; }
    if (!/^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(url)) { return; }
    if (this.portalUrl === url && this.portalControl.currentUrl() !== url) { this.portalControl.navigate(url); }
    this.portalUrl = url;
    this.portalOpen = true;
  }
  private async closePortal(): Promise<void> {
    if (this.portalClosing) { return; }
    this.portalClosing = true;
    try {
      // Finish reading the logged-in document before any catalog navigation.
      await this.portalControl.dismiss();
      if (!this.alive) { return; }
      let closeTimer: number = -1;
      await Promise.race<string>([
        this.portalControl.evaluate(SiteCatalog.closeCardScript()).catch(() => ''),
        new Promise<string>((resolve) => { closeTimer = setTimeout(() => resolve(''), 500); })
      ]);
      if (closeTimer !== -1) { clearTimeout(closeTimer); }
      this.portalOpen = false;
      if (this.tab === 1) { this.categoryResumeKey++; return; }
      const home = this.searchTerm ? SiteSearch.url(this.searchTerm) : 'https://qishuibizhi.com/';
      if (this.portalControl.currentUrl().split('#')[0] !== home) {
        if (this.portalUrl === home) { this.portalControl.navigate(home); }
        this.portalUrl = home;
      }
      this.collect(0);
    } finally { this.portalClosing = false; }
  }
  // Opening a detail arms one read-only preflight bound to this exact item and
  // page generation. The native preview renders from local state immediately;
  // the preflight result is only a prepared hint and never submits authorization.
  private openDetail(item: Wallpaper, snapshot: Wallpaper[] = [], source: string = 'discover'): void {
    // Freeze the ordered list the visitor sees at this moment. It is captured by
    // value, so later feed refreshes never reorder or drop the swiped entries.
    const built = buildPreviewSequence(snapshot, item, source);
    this.previewGeneration++;
    const sequence = new PreviewSequence();
    sequence.items = built.items;
    sequence.index = built.index >= 0 ? built.index : 0;
    sequence.source = source;
    sequence.total = built.total;
    sequence.truncated = built.truncated;
    sequence.generation = this.previewGeneration;
    this.previewSequence = sequence;
    this.selected = sequence.items.length > 0 ? sequence.items[sequence.index] : item;
    this.detailOpen = true;
    this.detailTicketSeq++;
    const ticket = new OriginalTicket();
    ticket.itemKey = OriginalTarget.key(this.selected);
    ticket.seq = this.detailTicketSeq;
    this.detailTicket = ticket;
    this.detailPreparation = new OriginalPreparation();
    this.detailPreparation.itemKey = ticket.itemKey;
    this.detailPreparation.seq = ticket.seq;
    this.startDetailPreflight(ticket, this.selected);
  }
  private currentDetailItem(): Wallpaper {
    const items = this.previewSequence.items;
    if (items.length === 0) { return this.selected; }
    const index = Math.max(0, Math.min(this.previewSequence.index, items.length - 1));
    return items[index];
  }
  // Switching pages re-binds the detail generation. While an authorized download
  // is busy the switch is refused so the download keeps its own item.
  private stepDetail(delta: number): void {
    // Assisted paging is refused at the source while a save or original download
    // is busy, so the pager cannot leave the busy item even through the buttons.
    if (this.originalBusy || this.previewBusy) { this.toast('正在保存或下载，请稍候再切换'); return; }
    const next = previewNeighbour(this.previewSequence.index, delta, this.previewSequence.items.length);
    if (next < 0) { return; }
    this.activateDetailIndex(next, true);
  }
  private onPagerActive(item: Wallpaper, index: number): void {
    if (this.originalBusy || this.previewBusy) {
      // Keep the current page pinned to the busy download/save item instead of
      // silently switching to another image mid-operation.
      this.previewController.changeIndex(this.previewSequence.index);
      return;
    }
    if (index === this.previewSequence.index && item.id === this.selected.id &&
      item.thumbnail === this.selected.thumbnail) { return; }
    this.activateDetailIndex(index, false);
  }
  private activateDetailIndex(index: number, scroll: boolean = false): void {
    const items = this.previewSequence.items;
    if (index < 0 || index >= items.length) { return; }
    const next = items[index];
    this.previewSequence.index = index;
    this.selected = next;
    if (scroll) { this.previewController.changeIndex(index); }
    // A newer detail generation invalidates any in-flight preparation, so a
    // late result for the previous page never attaches to the current one.
    this.detailTicketSeq++;
    const ticket = new OriginalTicket();
    ticket.itemKey = OriginalTarget.key(next);
    ticket.seq = this.detailTicketSeq;
    this.detailTicket = ticket;
    this.detailPreparation = new OriginalPreparation();
    this.detailPreparation.itemKey = ticket.itemKey;
    this.detailPreparation.seq = ticket.seq;
    this.startDetailPreflight(ticket, next);
  }
  private closeDetail(): void {
    if (!this.detailOpen) { return; }
    this.detailOpen = false;
    // A newer generation means no late preparation or queued website script may
    // be reused for a detail the visitor already left.
    this.detailTicketSeq++;
    this.detailPreparation = new OriginalPreparation();
    this.detailPreparationTask = undefined;
    // Cancel a preparation still reading this page; an active authorized download
    // is never cancelled just because the native detail was closed.
    if (!this.originalBusy) {
      try { this.originalSource.cancel(); } catch (_) {}
      // The preparation may have opened the public card viewer behind the native
      // detail; put the hidden website back on its list so collection can resume.
      if (!this.portalOpen && this.portalControl.evaluate) {
        this.portalControl.evaluate(SiteCatalog.closeCardScript()).catch(() => '');
      }
    }
    if (this.portalControl.evaluate) {
      this.portalControl.evaluate(OriginalSource.disarmScript()).catch(() => '');
    }
    if (this.alive && this.tab === 0 && !this.portalOpen && !this.originalBusy) { this.queueCollect(0, 800); }
  }
  private startDetailPreflight(ticket: OriginalTicket, item: Wallpaper): void {
    if (this.portalOpen) { return; }
    // Each opened detail gets its own bounded preparation. A newer detail bumps
    // the service generation, so an older run finishes with done=false and is
    // never written into the current detail's state.
    const run = async (): Promise<void> => {
      let prepared = new OriginalPreparation();
      try {
        prepared = await this.originalSource.prepare(this.portalControl, item, ticket);
      } catch (_) {
        prepared = new OriginalPreparation();
      }
      if (!prepared.done || !this.alive || !this.detailOpen) { return; }
      const current = this.detailTicket;
      if (current.seq !== ticket.seq || current.itemKey !== ticket.itemKey ||
        OriginalTarget.key(this.selected) !== ticket.itemKey || this.selected.id !== item.id) { return; }
      this.detailPreparation = prepared;
      if (this.originalBusy) { return; }
      if (prepared.reason === 'invalid') {
        // Deterministic, immediate: this item has no verifiable public identity.
        // Surface it without waiting for any click or website response.
        this.originalItemId = item.id;
        this.originalStatus = '这条壁纸缺少可核验的公开来源，请打开官网查看';
        this.originalNeedsAction = true;
        console.info('[QishuiDiag] original.prepare result=invalid');
      } else if (prepared.matched) {
        console.info('[QishuiDiag] original.prepare result=matched');
      } else {
        // Bounded failure path: the website entry never became usable within the
        // preparation budget, so surface the unavailable hint now instead of
        // leaving the detail silently pending until a download click.
        this.originalItemId = item.id;
        this.originalStatus = '暂未确认这条壁纸（官网详情未就绪），可稍后重试或打开官网，收藏仍保留';
        this.originalNeedsAction = true;
        console.info('[QishuiDiag] original.prepare result=preparing');
      }
    };
    this.detailPreparationTask = run().catch(() => {});
  }
  private reusablePreparation(item: Wallpaper): OriginalPreparation | undefined {
    const prepared = this.detailPreparation;
    if (!prepared.done || !prepared.matched) { return undefined; }
    if (prepared.seq !== this.detailTicket.seq || prepared.itemKey !== OriginalTarget.key(item)) { return undefined; }
    return prepared;
  }
  private async openOriginal(): Promise<void> {
    if (this.originalBusy) { return; }
    const item = this.currentDetailItem();
    this.originalBusy = true;
    this.originalNeedsAction = false;
    this.originalSavedPath = '';
    this.originalItemId = item.id;
    this.originalStatus = '正在准备原图…';
    clearTimeout(this.timer);
    try {
      const until = Date.now() + 10000;
      if (this.accountRefreshing) { this.originalStatus = '正在等待账号同步…'; }
      while ((this.collecting || this.accountRefreshing) && Date.now() < until) {
        await new Promise<void>((resolve) => { setTimeout(resolve, 50); });
      }
      if (this.collecting || this.accountRefreshing) { throw new Error('网站正在同步，请稍后重试'); }
      if (!this.alive) { return; }
      // Reuse the read-only preparation made when this detail opened. It is only
      // valid for the same item and the same detail generation; otherwise a fresh
      // read-only lookup runs now and nothing from the earlier detail is reused.
      const ticket = this.detailTicket;
      // If the bounded preparation from this exact detail is still running, let
      // it settle (its own deadline bounds this wait). Only when it finished
      // unmatched does a fresh bounded lookup run below.
      if (this.detailPreparationTask && !this.detailPreparation.done) {
        let prepTimer: number = -1;
        await Promise.race<void>([
          this.detailPreparationTask,
          new Promise<void>((resolve) => { prepTimer = setTimeout(() => resolve(), 6500); })
        ]);
        if (prepTimer !== -1) { clearTimeout(prepTimer); }
        if (!this.alive) { return; }
      }
      const prepared = this.reusablePreparation(item);
      let matched: boolean = false;
      let observedUrl: string = '';
      let reason: string = '';
      const settledUnavailable = !prepared && this.detailPreparation.done &&
        this.detailPreparation.seq === ticket.seq &&
        this.detailPreparation.itemKey === OriginalTarget.key(item);
      if (prepared) {
        matched = true;
        observedUrl = prepared.url;
      } else if (settledUnavailable) {
        // The bounded preparation for this same detail already concluded without
        // a match. Exit bounded instead of re-searching the whole feed.
        reason = this.detailPreparation.reason === 'invalid' ? 'invalid' : 'preparing';
      } else {
        const result = await this.originalSource.resolve(this.portalControl, item,
          (message: string) => { if (this.alive) { this.originalStatus = message; } });
        matched = result.matched;
        observedUrl = result.url;
        reason = result.reason;
      }
      if (!this.alive) { return; }
      if (matched) {
        console.info(`[QishuiDiag] original.resolve result=matched url=${observedUrl ? 'observed' : 'pending'} reused=${prepared ? 'yes' : 'no'}`);
      } else {
        console.info(`[QishuiDiag] original.resolve result=${reason === 'preparing' ? 'preparing' : 'missing'}`);
      }
      if (!matched) {
        // A definitive miss means the public feed was read to its end and this
        // object is absent. An explicit 'preparing' result means the feed or
        // viewer never became usable, so never report it as absent.
        if (reason === 'invalid') {
          this.originalStatus = '这条壁纸缺少可核验的公开来源，请打开官网查看';
          this.originalNeedsAction = true;
          if (this.alive) { this.toast(this.originalStatus); }
          return;
        }
        const missing = reason !== 'preparing';
        this.originalStatus = missing ?
          '这条缓存壁纸未在官网当前结果中找到，请刷新列表或前往官网搜索，收藏仍保留' :
          '暂未确认这条壁纸（官网结果尚未读完或详情未就绪），请稍后重试，收藏仍保留';
        this.originalNeedsAction = missing;
        if (this.alive) { this.toast(this.originalStatus); }
        return;
      }
      // Keep the authorized website session mounted behind the native detail.
      const baseline = this.portalControl.downloadSnapshot();
      this.originalStatus = '正在准备下载文件，可继续浏览…';
      // A single authorization on the detail already prepared and verified. The
      // discover entry bounds its start window so "一直等待" exits quickly; the
      // category entry keeps the wider window the site's slower dialog needs.
      const binding: DownloadBinding = await this.originalSource.authorizeDownload(
        this.portalControl, item, ticket, this.tab === 0 ? 20000 : 90000);
      if (!this.alive) { return; }
      if (!binding.started) {
        const latest = this.portalControl.downloadSnapshot();
        throw new Error(latest.attempt > baseline.attempt && latest.failure ? latest.failure :
          '未能开始下载，可能需要登录、验证或检查下载额度，请打开官网处理');
      }
      const saved = await this.originalSource.waitBoundDownload(this.portalControl, binding,
        () => !this.alive, (snapshot: OriginalDownloadSnapshot) => {
          if (!this.alive) { return; }
          this.originalStatus = snapshot.percent >= 0 ? `正在下载原图 ${snapshot.percent}%` : '正在下载原图…';
        });
      if (!this.alive) { return; }
      if (saved.state !== 'completed') { throw new Error(saved.failure || '原图下载未完成，请重试'); }
      this.originalSavedPath = saved.path;
      this.reloadDownloads();
      this.originalStatus = '原图已下载，可高清预览或在“下载”中管理';
      this.toast('原图已下载');
    } catch (error) {
      this.originalStatus = (error as Error).message || '原图下载失败，请重试';
      this.originalNeedsAction = true;
      if (this.alive) { this.toast(this.originalStatus); }
    } finally {
      if (!this.portalOpen && !this.originalNeedsAction && this.alive && this.tab !== 1) {
        const home = this.searchTerm ? SiteSearch.url(this.searchTerm) : 'https://qishuibizhi.com/';
        if (this.portalControl.currentUrl().split('#')[0] !== home) { this.portalControl.navigate(home); }
        if (this.searchTerm) {
          await this.evaluateCatalog(SiteCatalog.closeCardScript()).catch(() => '');
        } else {
          await this.originalSource.restoreCatalog(this.portalControl, this.category);
        }
      }
      this.originalBusy = false;
      if (this.alive && this.tab === 1 && !this.portalOpen && !this.originalNeedsAction) { this.categoryResumeKey++; }
      if (this.alive && this.tab === 0 && !this.portalOpen && !this.originalNeedsAction) {
        this.timer = setTimeout(() => this.collect(0), 1000);
      }
    }
  }
  private openOriginalHelp(): void {
    if (this.originalBusy) { return; }
    if (/^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(this.portalControl.currentUrl())) {
      this.portalOpen = true;
    } else { this.openPortal('https://qishuibizhi.com/'); }
  }
  private previewDownload(record: DownloadRecord): void {
    if (/\.mp4$/i.test(record.name) || /\.mp4$/i.test(record.path)) {
      this.selectedVideoSource = `file://${record.path}`;
      this.selectedVideoTitle = record.name;
      this.selectedVideoPoster = '';
      this.selectedVideoPageUrl = '';
      this.videoOpen = true;
      return;
    }
    this.filePreviewName = record.name;
    this.filePreviewSize = record.size;
    this.filePreview = record.path;
  }
  private previewOriginal(): void {
    const record = this.downloads.find((entry: DownloadRecord) => entry.path === this.originalSavedPath);
    if (record) { this.previewDownload(record); }
    else { this.toast('文件已被移除，请重新下载'); }
  }

  onBackPress(): boolean {
    if (this.portalOpen) {
      if (!this.portalControl.back()) { this.closePortal(); }
      return true;
    }
    if (this.filePreview.length > 0) { this.filePreview = ''; return true; }
    if (this.videoOpen) { this.videoOpen = false; return true; }
    if (this.detailOpen) { this.closeDetail(); return true; }
    if (this.favoritesOpen) { this.favoritesOpen = false; return true; }
    if (this.tab !== 0) { this.selectTab(0); return true; }
    const now = Date.now();
    if (now - this.lastBackAt < 2000) { return false; }
    this.lastBackAt = now;
    this.toast('再按一次返回退出');
    return true;
  }

  private catalogUrl(): string {
    return this.searchTerm ? SiteSearch.url(this.searchTerm) : 'https://qishuibizhi.com/';
  }
  private queueCollect(attempt: number, delay: number): void {
    clearTimeout(this.timer);
    const generation = this.catalogGeneration;
    this.timer = setTimeout(() => {
      if (this.alive && generation === this.catalogGeneration) { this.collect(attempt); }
    }, delay);
  }
  private async evaluateCatalog(script: string): Promise<string> {
    let timer: number = -1;
    try {
      return await Promise.race<string>([
        this.portalControl.evaluate(script),
        new Promise<string>((_resolve, reject) => {
          timer = setTimeout(() => reject(new Error('网站响应超时')), 1800);
        })
      ]);
    } finally { if (timer !== -1) { clearTimeout(timer); } }
  }
  private isCatalogRoute(): boolean {
    const current = this.portalControl.currentUrl();
    return this.searchTerm ? current.split('#')[0] === this.catalogUrl() : SiteCatalog.isHomeUrl(current);
  }
  private navigateCatalog(): void {
    const target = this.catalogUrl();
    if (this.isCatalogRoute()) { return; }
    if (this.portalUrl !== target) { this.portalUrl = target; }
    else if (this.portalControl.currentUrl().split('#')[0] !== target) { this.portalControl.navigate(target); }
  }
  private onServiceLoaded(): void {
    this.serviceAttached = true;
    if (this.tab === 1 || this.portalOpen || this.originalBusy || this.accountRefreshing) { return; }
    if (!this.isCatalogRoute()) {
      this.navigateCatalog();
      return;
    }
    const generation = this.catalogGeneration;
    if (this.searchTerm) { this.queueCollect(0, 800); return; }
    this.evaluateCatalog(SiteCatalog.categoryScript(this.category))
      .then(() => { if (generation === this.catalogGeneration) { this.queueCollect(0, 800); } })
      .catch(() => { if (generation === this.catalogGeneration) { this.queueCollect(0, 800); } });
  }
  private resetCatalog(query: string): void {
    this.setDiscoveryExpanded(true);
    this.catalogGeneration++;
    this.searchTerm = query;
    const state = this.catalogSession.switch(this.catalogKey(), query ? [] : this.items);
    if (query) { this.searchResults = state.items; } else { this.items = state.items; this.searchResults = []; }
    this.searchEmptySince = 0;
    this.catalogLoading = true;
    this.catalogError = false;
    this.hasMore = true;
    clearTimeout(this.timer);
    this.navigateCatalog();
    this.queueCollect(0, 1200);
  }
  private submitSearch(submittedText?: string): void {
    if (this.isFavorites()) {
      if (submittedText !== undefined) { this.localFavoritesKeyword = submittedText; }
      this.searchController.stopEditing();
      return;
    }
    if (this.originalBusy || this.portalClosing) { this.toast('原图或网站正在处理中，请稍候'); return; }
    const query = SiteSearch.normalize(submittedText !== undefined ? submittedText : this.keyword);
    if (!query) { this.toast('请输入关键词'); return; }
    this.keyword = query;
    this.searchController.stopEditing();
    this.resetCatalog(query);
  }
  private clearSearch(): void {
    if (this.isFavorites()) { this.localFavoritesKeyword = ''; return; }
    if (this.originalBusy || this.portalClosing) { this.toast('原图或网站正在处理中，请稍候'); return; }
    this.keyword = '';
    if (this.tab === 0 && this.searchTerm) { this.resetCatalog(''); }
  }
  private chooseCategory(value: string): void {
    if (this.originalBusy || this.portalClosing) { this.toast('原图或网站正在处理中，请稍候'); return; }
    if (this.category === value && !this.searchTerm) { return; }
    this.category = value;
    this.keyword = '';
    this.searchController.stopEditing();
    this.resetCatalog('');
    // A channel change on the existing homepage has no page-end event.
    if (this.serviceAttached && this.isCatalogRoute()) {
      this.onServiceLoaded();
    }
  }
  private async collect(attempt: number = 0): Promise<void> {
    // The detail preflight owns the shared website document while a wallpaper
    // detail is open; the catalog collector must not navigate it underneath.
    if (!this.alive || this.tab !== 0 || !this.serviceAttached || this.portalOpen || this.originalBusy ||
      this.accountRefreshing || this.detailOpen) { return; }
    if (this.collecting) { this.queueCollect(attempt, 200); return; }
    this.collecting = true;
    const generation = this.catalogGeneration;
    const query = this.searchTerm;
    const category = this.category;
    let found: number = 0;
    let settledEmpty: boolean = false;
    try {
      if (!/^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(this.portalControl.currentUrl())) {
        throw new Error('Unexpected service origin');
      }
      if (query) {
        const ready = await this.evaluateCatalog(SiteSearch.prepareScript(query));
        if (ready !== 'true') { throw new Error('正在准备官网搜索'); }
      } else {
        const ready = await this.evaluateCatalog(SiteCatalog.categoryScript(category));
        if (ready !== 'true') { throw new Error('正在准备官网频道'); }
      }
      if (this.originalBusy || generation !== this.catalogGeneration) { return; }
      let raw = await this.evaluateCatalog(query ? SiteSearch.extractionScript(query) : SiteCatalog.extractionScript(category));
      if (!this.alive || generation !== this.catalogGeneration || this.originalBusy) { return; }
      if (raw.startsWith('"')) { raw = JSON.parse(raw) as string; }
      const payload: CatalogPayload = JSON.parse(raw) as CatalogPayload;
      if (!Array.isArray(payload.items) || (payload.matched !== true || payload.loading === true)) {
        this.searchEmptySince = 0;
        throw new Error('网站搜索仍在载入');
      }
      if (!query && !SiteCatalog.isHomeUrl(this.portalControl.currentUrl())) {
        throw new Error('Catalog route changed');
      }
      const valid = payload.items.filter((item: Wallpaper) =>
        typeof item.id === 'string' && item.id.length > 0 && typeof item.title === 'string' &&
        typeof item.url === 'string' && /^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(item.url) &&
        typeof item.thumbnail === 'string' && /^https:\/\//i.test(item.thumbnail) &&
        (query.length > 0 || item.category === category));
      found = valid.length;
      if (found > 0) {
        const key = this.catalogKey();
        this.catalogSession.get(key, query ? this.searchResults : this.items);
        const state = this.catalogSession.merge(key, valid, payload.hasMore !== false);
        if (query) { this.searchResults = state.items; }
        else {
          this.items = state.items;
          PreferencesStore.saveCachedWallpapers(this.context(), this.catalogSession.cached()).catch(() => {});
        }
        this.searchEmptySince = 0;
        this.catalogError = false;
        this.catalogLoading = false;
        this.hasMore = state.hasMore;
      } else if (payload.empty === true && (query ? this.searchResults.length === 0 : true)) {
        if (this.searchEmptySince === 0) { this.searchEmptySince = Date.now(); }
        if (Date.now() - this.searchEmptySince >= 6000) {
          settledEmpty = true;
          const state = this.catalogSession.merge(this.catalogKey(), [], false);
          if (query) { this.searchResults = state.items; } else { this.items = state.items; }
          this.catalogError = false;
          this.catalogLoading = false;
          this.hasMore = false;
        }
      } else { this.searchEmptySince = 0; }
    } catch (_) {
      // A failed read interrupts the continuous empty-state confirmation window.
      if (generation === this.catalogGeneration) { this.searchEmptySince = 0; }
    } finally { this.collecting = false; }
    if (!this.alive || generation !== this.catalogGeneration || this.originalBusy || this.portalOpen || settledEmpty) { return; }
    if (attempt < (found > 0 ? 2 : 12)) { this.queueCollect(attempt + 1, 1200); }
    else {
      this.catalogLoading = false;
      if (found === 0) { this.catalogError = true; }
    }
  }
  private refreshCatalog(): void {
    if (this.originalBusy || this.portalClosing) { this.toast('原图或网站正在处理中，请稍候'); return; }
    this.toast('正在刷新壁纸…');
    this.catalogSession.reset(this.catalogKey());
    this.catalogGeneration++;
    this.catalogLoading = true;
    this.catalogError = false;
    this.searchEmptySince = 0;
    clearTimeout(this.timer);
    try {
      if (!this.isCatalogRoute()) { this.navigateCatalog(); }
      else { this.portalControl.refresh(); }
      this.queueCollect(0, 1800);
    } catch (_) { this.catalogLoading = false; this.catalogError = true; }
  }
  private loadMore(): void {
    if (this.originalBusy || this.portalClosing) { this.toast('原图或网站正在处理中，请稍候'); return; }
    if (this.catalogLoading || !this.hasMore) { return; }
    this.catalogLoading = true;
    this.catalogError = false;
    const generation = this.catalogGeneration;
    this.evaluateCatalog(SiteCatalog.loadMoreScript())
      .then(() => { if (generation === this.catalogGeneration) { this.queueCollect(0, 1200); } })
      .catch(() => { if (generation === this.catalogGeneration) { this.catalogLoading = false; this.catalogError = true; } });
  }
  private isFavorites(): boolean { return this.favoritesOpen; }
  private catalogKey(): string { return this.searchTerm ? `search:${this.searchTerm}` : this.category; }
  private catalogScroller(): Scroller {
    const key = this.catalogKey();
    let scroller = this.catalogScrollers.get(key);
    if (!scroller) { scroller = new Scroller(); this.catalogScrollers.set(key, scroller); }
    return scroller;
  }
  private discoveryItems(): Wallpaper[] {
    return (this.searchTerm ? this.searchResults : this.items).filter((item: Wallpaper) =>
      this.searchTerm.length > 0 || item.category === this.category);
  }
  private favoriteItems(): Wallpaper[] {
    const query = this.localFavoritesKeyword.trim().toLowerCase();
    return this.favorites.filter((item: Wallpaper) => {
      const textMatch = query.length === 0 || `${item.title} ${item.category}`.toLowerCase().includes(query);
      const shapeMatch = this.localFavoritesFilter === '全部' ||
        (this.localFavoritesFilter === '横屏' && item.width > 0 && item.width >= item.height) ||
        (this.localFavoritesFilter === '竖屏' && item.height > item.width);
      return textMatch && shapeMatch;
    });
  }
  private visibleItems(): Wallpaper[] { return this.isFavorites() ? this.favoriteItems() : this.discoveryItems(); }
  private updateFavoritesData(): void {
    this.favoritesSource.update(this.favoriteItems());
  }
  private updateVisibleData(): void {
    this.syncNavigationOptions();
    this.cardSource.update(this.discoveryItems());
  }
  private resumeDataset(): void {
    if (this.tab === 1) { this.categoryActive = true; this.categoryResumeKey++; return; }
    if (this.tab !== 0) { return; }
    this.navigateCatalog();
    this.onServiceLoaded();
    this.queueCollect(0, 800);
  }
  private syncNavigationOptions(): void {
    // Keep one observed identity: exported builders capture their initial argument.
    const options = this.navigationOptions;
    options.index = this.tab;
    options.dark = this.dark();
    options.accentColor = this.settings.accentColor;
    options.accentInk = this.accentInk();
    options.foreground = this.foreground();
    options.secondary = this.secondary();
    options.safeBottom = this.safeBottom;
    options.width = Math.max(1, this.viewportWidth - this.safeLeft - this.safeRight);
    options.keyboardShown = this.keyboardShown;
  }
  private columns(): string {
    // Always layout-driven: the count follows the usable width and each card's
    // minimum width, so the same page adapts at 390vp and 600vp. No stored
    // gridColumns/manual count is read here any more.
    return waterfallColumnsTemplate(this.usableWidth(), preferredCardWidth(this.category, this.tab));
  }
  private usableWidth(): number {
    return Math.max(1, this.viewportWidth - this.safeLeft - this.safeRight - 32);
  }
  private scrollBottomInset(): number {
    return this.keyboardShown ? 12 : NavigationLayout.scrollInset(this.safeBottom);
  }
  private handleNavTap(index: number): void {
    const now = Date.now();
    const elapsed = now - this.lastNavTapAt;
    if (index === this.tab && index === this.lastNavTapIndex && elapsed >= 0 && elapsed <= 350) {
      this.lastNavTapIndex = -1;
      if (index === 1) { this.categoryScrollTopKey++; return; }
      if (index === 0) { this.setDiscoveryExpanded(true); }
      const scroller = index === 0 ? this.catalogScroller() : index === 2 ? this.downloadsScroller :
        (this.favoritesOpen ? this.favoritesScroller : this.settingsScroller);
      scroller.scrollEdge(Edge.Top);
      return;
    }
    this.lastNavTapIndex = index;
    this.lastNavTapAt = now;
  }

  private selectTab(index: number): void {
    if (index === this.tab) { return; }
    this.catalogGeneration++;
    clearTimeout(this.timer);
    this.favoritesOpen = false;
    this.tab = index;
    this.categoryActive = index === 1;
    if (!this.originalBusy && !this.portalOpen) { this.resumeDataset(); }
    if (index === 2) { this.reloadDownloads(); }
  }

  private setDiscoveryExpanded(expanded: boolean): void {
    this.discoveryScroll.reset();
    if (this.discoveryExpanded === expanded) { return; }
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
      this.discoveryExpanded = expanded;
    });
  }

  private observeDiscoveryScroll(delta: number, source: ScrollSource): void {
    if (this.tab !== 0 || this.keyboardShown ||
      (source !== ScrollSource.DRAG && source !== ScrollSource.OTHER_USER_INPUT)) { return; }
    if (this.discoveryScroll.shouldToggle(delta, source, this.catalogScroller().currentOffset().yOffset,
      this.discoveryExpanded)) {
      this.setDiscoveryExpanded(!this.discoveryExpanded);
    }
  }

  @Builder
  private IconButton(icon: () => Resource, label: string, action: () => void) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(icon()).fontSize(21).fontColor([this.foreground()])
    }.width(44).height(44).backgroundColor(this.surface()).accessibilityText(label).onClick(action)
  }
  @Builder
  private CatalogRefreshButton() {
    Button({ type: ButtonType.Circle }) {
      if (this.catalogLoading) {
        LoadingProgress().width(22).height(22).color(this.settings.accentColor)
          .hitTestBehavior(HitTestMode.None)
      } else {
        SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(21).fontColor([this.foreground()])
      }
    }.width(44).height(44).backgroundColor(this.surface()).accessibilityText('刷新壁纸')
      .onClick(() => this.refreshCatalog())
  }
  @Builder
  private EmptyState(icon: Resource, title: string, description: string) {
    Column({ space: 12 }) {
      SymbolGlyph(icon).fontSize(42).fontColor([this.secondary()]).margin({ bottom: 8 })
      Text(title).fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.foreground())
      Text(description).fontSize(14).fontColor(this.secondary()).textAlign(TextAlign.Center).lineHeight(23)
    }.width('100%').padding(32).layoutWeight(1).justifyContent(FlexAlign.Center)
  }
  @Builder
  private ResolutionBadge(item: Wallpaper) {
    if (Number.isFinite(item.width) && Number.isFinite(item.height) && item.width > 0 && item.height > 0) {
      Text(`${item.width} × ${item.height}`).fontSize(11).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 8, right: 8, top: 4, bottom: 4 }).backgroundColor('#99000000').borderRadius(8)
        .constraintSize({ maxWidth: '80%' }).margin(10)
        .hitTestBehavior(HitTestMode.None).accessibilityText(`图片尺寸 ${item.width} × ${item.height}`)
    }
  }
  @Builder
  private WallpaperCard(item: Wallpaper) {
    Column({ space: 9 }) {
      // The preview owns its size; each Stack explicitly aligns its own children.
      Stack({ alignContent: Alignment.TopEnd }) {
        Stack({ alignContent: Alignment.BottomStart }) {
          PublicThumbnail({ url: item.thumbnail, fit: ImageFit.Cover, decodeWidth: 640, decodeHeight: 960,
            placeholderColor: this.line(), labelColor: this.secondary(),
            onOpen: () => { this.openDetail(item, this.visibleItems(), this.isFavorites() ? 'favorites' : (this.searchTerm ? 'search' : 'discover')); } })
            .width('100%').height('100%')
            .borderRadius(22).clip(true).accessibilityText(`${item.title}，查看壁纸详情`)
          this.ResolutionBadge(item)
        }.width('100%').height('100%')
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.favorite(item) ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
            .fontSize(19).fontColor([this.favorite(item) ? '#E84C66' : '#FFFFFF'])
        }.width(44).height(44).backgroundColor('#66000000').margin(8)
          .accessibilityText(this.favorite(item) ? '取消收藏' : '收藏壁纸')
          .enabled(!this.favoriteBusy).onClick(() => this.toggleFavorite(item))
      }.width('100%').aspectRatio(item.width > 0 && item.height > 0 ?
        Math.max(0.5, Math.min(2.4, item.width / item.height)) : 0.8)
      if (!this.settings.compactMode) {
        Column({ space: 6 }) {
          Text(item.title || '未命名壁纸').fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.foreground()).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Text(item.category || '汽水精选')
            .fontSize(11).fontColor(this.secondary()).width('100%')
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 4, right: 4, bottom: 4 })
          .onClick(() => { this.openDetail(item, this.visibleItems(), this.isFavorites() ? 'favorites' : (this.searchTerm ? 'search' : 'discover')); })
      }
    }.alignItems(HorizontalAlign.Start)
  }
  @Builder
private CollectionHeader() {
    Column({ space: this.isFavorites() || this.discoveryExpanded ? 10 : 0 }) {
      Row({ space: 10 }) {
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(18).fontColor([this.secondary()])
          TextInput({ text: this.isFavorites() ? this.localFavoritesKeyword : this.keyword, placeholder: this.isFavorites() ? '搜索本地收藏' : '搜索全站壁纸', controller: this.searchController })
            .layoutWeight(1).height(46).fontSize(14).fontColor(this.foreground()).placeholderColor(this.secondary())
            .backgroundColor(Color.Transparent).caretColor(this.settings.accentColor)
            .maxLength(100).enterKeyType(EnterKeyType.Search)
            .onChange((value: string) => { if (this.isFavorites()) { this.localFavoritesKeyword = value; } else { this.keyword = value; } })
            .onSubmit((_enterKey: EnterKeyType, event?: SubmitEvent) => this.submitSearch(event?.text))
          if ((this.isFavorites() ? this.localFavoritesKeyword : this.keyword).length > 0 || (!this.isFavorites() && this.searchTerm.length > 0)) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark')).fontSize(12).fontColor([this.secondary()])
            }.width(36).height(36).backgroundColor(Color.Transparent).accessibilityText('清空搜索')
              .onClick(() => this.clearSearch())
          }
        }.layoutWeight(1).padding({ left: 16, right: 4 }).backgroundColor(this.surface()).borderRadius(23)
        if (!this.isFavorites()) {
          Button('搜索').height(44).fontSize(14).padding({ left: 16, right: 16 })
            .backgroundColor(solidAccent(this.settings.accentColor)).fontColor(solidAccentInk(this.settings.accentColor)).borderRadius(22)
            .onClick(() => this.submitSearch())
          this.CatalogRefreshButton()
        }
      }.width('100%').height(46)
      Row({ space: 8 }) {
        ForEach(!this.isFavorites() ? ['手机壁纸', '电脑壁纸', '头像'] : ['全部', '横屏', '竖屏'], (label: string) => {
          Button(label).height(40).fontSize(14).layoutWeight(1).padding({ left: 4, right: 4 })
            .fontWeight((!this.isFavorites() ? (this.searchTerm ? '' : this.category) : this.localFavoritesFilter) === label ? FontWeight.Bold : FontWeight.Normal)
            .backgroundColor((!this.isFavorites() ? (this.searchTerm ? '' : this.category) : this.localFavoritesFilter) === label ? solidAccent(this.settings.accentColor) : this.surface())
            .fontColor((!this.isFavorites() ? (this.searchTerm ? '' : this.category) : this.localFavoritesFilter) === label ? solidAccentInk(this.settings.accentColor) : this.secondary())
            .accessibilityText((this.isFavorites() ? '收藏筛选' : '壁纸频道') + label +
              ((!this.isFavorites() ? (this.searchTerm ? '' : this.category) : this.localFavoritesFilter) === label ? '，已选中' : ''))
            .onClick(() => { if (!this.isFavorites()) { this.chooseCategory(label); } else { this.localFavoritesFilter = label; } })
        })
        Text(`${this.visibleItems().length} 张`).fontSize(12).fontColor(this.secondary())
      }.width('100%').height(this.isFavorites() || this.discoveryExpanded ? 40 : 0).clip(true)
        .enabled(this.isFavorites() || this.discoveryExpanded)
        .hitTestBehavior(this.isFavorites() || this.discoveryExpanded ? HitTestMode.Default : HitTestMode.None)
        .accessibilityLevel(this.isFavorites() || this.discoveryExpanded ? 'auto' : 'no-hide-descendants')
        .animation({ duration: 220, curve: Curve.FastOutSlowIn })
    }.width('100%').height(this.isFavorites() || this.discoveryExpanded ? 96 : 46).clip(true)
      .animation({ duration: 220, curve: Curve.FastOutSlowIn })
  }

  @Builder
  private CollectionPage() {
    Column({ space: 10 }) {
      if (this.isFavorites()) {
        Row() {
          this.IconButton(() => $r('sys.symbol.arrow_left'), '返回我的', () => { this.favoritesOpen = false; })
          Text('本地收藏').fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.foreground())
          Blank()
          Text(`${this.favorites.length} 张 · 保存在本机`).fontSize(12).fontColor(this.secondary())
}.width('100%').padding({ top: 6 })
        this.CollectionHeader()
      } else {
        this.CollectionHeader()
      }
      if (!this.isFavorites() && this.searchTerm.length > 0) {
        Row({ space: 8 }) {
          Text(`全站搜索 · ${this.searchTerm}`).fontSize(12).fontColor(this.secondary()).layoutWeight(1)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Button('返回推荐').fontSize(12).height(32).backgroundColor(Color.Transparent).fontColor(this.foreground())
            .onClick(() => this.clearSearch())
        }.width('100%')
      }
      if (!this.isFavorites() && this.catalogError) {
        Row({ space: 10 }) {
          Text(this.searchTerm ? '搜索暂未完成，请检查网络后重试' : (this.items.length > 0 ? '当前显示缓存，连接恢复后可刷新' : '暂时未获取到壁纸，请刷新或前往网站服务'))
            .fontSize(12).fontColor(this.secondary()).layoutWeight(1)
          Button('重试').fontSize(12).height(36).backgroundColor(this.surface()).fontColor(this.foreground())
            .onClick(() => this.refreshCatalog())
        }.padding(12).backgroundColor(this.surface()).borderRadius(14)
      }
      if (this.visibleItems().length > 0) {
        WaterFlow({ scroller: this.isFavorites() ? this.favoritesScroller : this.catalogScroller(), footer: this.CollectionFooter }) {
          LazyForEach(this.isFavorites() ? this.favoritesSource : this.cardSource, (item: Wallpaper) => {
            FlowItem() { this.WallpaperCard(item) }
          }, (item: Wallpaper) => item.id)
        }.cachedCount(2).columnsTemplate(this.columns()).columnsGap(10).rowsGap(this.settings.compactMode ? 10 : 16)
          .layoutWeight(1).width('100%')
          .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
          .onWillScroll((delta: number, _state: ScrollState, source: ScrollSource) => this.observeDiscoveryScroll(delta, source))
          .onScrollStop(() => { this.discoveryScroll.reset(); })
          .onReachStart(() => { if (this.tab === 0) { this.setDiscoveryExpanded(true); } })
      } else if (this.catalogLoading && !this.isFavorites()) {
        Column({ space: 16 }) {
          LoadingProgress().width(40).height(40).color(this.settings.accentColor)
          Text(this.searchTerm ? '正在搜索全站壁纸…' : '正在发现新鲜壁纸…').fontSize(15).fontColor(this.secondary())
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      } else {
        this.EmptyState($r('sys.symbol.magnifyingglass'), this.isFavorites() ?
          (this.localFavoritesKeyword.trim() ? '收藏中没有匹配结果' : '把喜欢的留在这里') :
          (this.catalogError ? '暂时无法获取结果' : '没有找到相关壁纸'),
          this.isFavorites() ? (this.localFavoritesKeyword.trim() ? '换个关键词，或清空搜索查看全部收藏。' : '在壁纸上轻点爱心，随时回来看看。') :
          (this.catalogError ? '可点击重试，搜索词与收藏会保留。' : '试试更简短的关键词，或返回推荐继续发现。'))
      }
      if (this.visibleItems().length === 0) { this.CollectionFooter() }
    }.padding({ top: 12, left: 16, right: 16 }).width('100%').height('100%')
  }
  @Builder
  private CollectionFooter() {
    Column() {
      if (!this.isFavorites()) {
        Row({ space: 10 }) {
          Button(this.catalogLoading ? '正在载入…' : (this.hasMore ? '载入更多' : '已浏览全部内容'))
            .height(44).layoutWeight(1).fontColor(this.foreground()).backgroundColor(this.surface())
            .enabled(!this.catalogLoading && this.hasMore).onClick(() => this.loadMore())
          Button('网站服务').height(44).fontColor(this.secondary()).backgroundColor(Color.Transparent)
            .onClick(() => this.openPortal(this.catalogUrl()))
        }.width('100%')
      }
    }.width('100%').padding({ top: 12, bottom: this.scrollBottomInset() })
  }
  @Builder
  private DownloadPage() {
    DownloadManager({ scroller: this.downloadsScroller, records: this.downloads, accentColor: this.settings.accentColor, dark: this.dark(),
      bottomInset: this.scrollBottomInset(), originalBusy: this.originalBusy, originalStatus: this.originalStatus,
      onRefresh: () => this.reloadDownloads(), onExport: (record: DownloadRecord) => this.exportFile(record),
      onPreview: (record: DownloadRecord) => this.previewDownload(record), onDeleted: () => {
        this.reloadDownloads();
        if (!this.downloads.some((record: DownloadRecord) => record.path === this.originalSavedPath)) {
          this.originalSavedPath = '';
        }
      } })
  }
  @Builder
  private SettingsHeading(label: string) {
    Text(label).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.secondary())
      .width('100%').margin({ top: 12, bottom: 10 }).padding({ left: 4 })
  }
  @Builder
  private ServiceRow(title: string, subtitle: string, url: string) {
    Row({ space: 12 }) {
      Column({ space: 5 }) {
        Text(title).fontSize(16).fontColor(this.foreground())
        Text(subtitle).fontSize(12).fontColor(this.secondary())
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([this.secondary()])
    }.padding(18).width('100%').backgroundColor(this.surface()).borderRadius(18)
      .onClick(() => this.openPortal(url))
  }
  @Builder
  private SettingsPage() {
    Scroll(this.settingsScroller) {
      Column({ space: 10 }) {
        Column({ space: 4 }) {
          Text('我的空间').fontSize(23).fontWeight(FontWeight.Bold).fontColor(this.foreground())
          Text('把汽水，调成你喜欢的样子').fontSize(12).fontColor(this.secondary())
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ top: 14 })
        Column({ space: 14 }) {
          Row({ space: 14 }) {
            AccountAvatar({ url: this.account.avatar, identity: `${this.account.profileUrl}|${this.account.displayName}`, diameter: 52,
              accentColor: this.settings.accentColor, dark: this.dark() })
            Column({ space: 6 }) {
              Text(this.account.status === 'signedIn' ? (this.account.displayName || '已登录账号') :
                (this.account.status === 'guest' ? '登录汽水账号' : '账号状态待确认'))
                .fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.foreground())
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Text(this.account.status === 'signedIn' ? (this.accountUncertain ? '已登录记录 · 会话待确认' : '已登录 · 与官网共用账号') :
                (this.account.status === 'guest' ? '登录后使用网站账号功能' : '账号状态待确认，可打开官网查看'))
                .fontSize(12).fontColor(this.secondary()).width('100%')
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([this.secondary()])
          }.width('100%').onClick(() => this.openAccount())
          Row({ space: 8 }) {
            Text(this.balanceLabel('图片', this.remainingImages())).fontSize(12)
              .fontColor(this.remainingImages() >= 0 ? this.foreground() : this.secondary())
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              .accessibilityText(this.balanceAccessibility('图片', this.remainingImages()))
            Text(this.balanceLabel('视频', this.remainingVideos())).fontSize(12)
              .fontColor(this.remainingVideos() >= 0 ? this.foreground() : this.secondary())
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              .accessibilityText(this.balanceAccessibility('视频', this.remainingVideos()))
            Button('官网查看').height(32).fontSize(12).padding({ left: 12, right: 12 })
              .backgroundColor(this.pageBackground()).fontColor(this.settings.accentColor)
              .accessibilityText('在官网查看图片与视频余额')
              .onClick(() => this.openPortal(this.account.status === 'signedIn' ?
                (this.account.profileUrl || 'https://qishuibizhi.com/') : SiteAccount.LOGIN_URL))
          }.width('100%').padding({ top: 2, bottom: 2 })
          Row({ space: 10 }) {
            Button(this.account.status === 'signedIn' ? '管理账号' : '官网登录').height(42).layoutWeight(1)
              .fontColor(solidAccentInk(this.settings.accentColor)).backgroundColor(solidAccent(this.settings.accentColor))
              .onClick(() => this.openAccount())
            Button(this.accountRefreshing ? '正在同步…' : '刷新状态').height(42).layoutWeight(1)
              .fontColor(this.foreground()).backgroundColor(this.pageBackground()).enabled(!this.accountRefreshing && !this.originalBusy)
              .onClick(() => this.refreshAccount(true))
          }.width('100%')
          if (this.account.status !== 'signedIn') {
            Row({ space: 8 }) {
              Button('注册账号').height(36).layoutWeight(1).fontSize(13).fontColor(this.secondary())
                .backgroundColor(Color.Transparent).onClick(() => this.openPortal('https://qishuibizhi.com/account/register'))
              Button('重置密码').height(36).layoutWeight(1).fontSize(13).fontColor(this.secondary())
                .backgroundColor(Color.Transparent).onClick(() => this.openPortal('https://qishuibizhi.com/account/reset-password'))
            }.width('100%')
          }
        }.padding(18).backgroundColor(this.surface()).borderRadius(24).width('100%')
        Row({ space: 12 }) {
          SymbolGlyph($r('sys.symbol.heart')).fontSize(24).fontColor([this.settings.accentColor])
          Column({ space: 5 }) {
            Text('本地收藏').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.foreground())
            Text(`${this.favorites.length} 张 · 保存在本机，支持搜索与横竖屏筛选`).fontSize(12).fontColor(this.secondary())
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([this.secondary()])
        }.padding(18).width('100%').backgroundColor(this.surface()).borderRadius(22)
          .accessibilityText(`本地收藏，${this.favorites.length} 张`).onClick(() => { this.favoritesOpen = true; })
        this.SettingsHeading('外观')
        Column({ space: 18 }) {
          Row() {
            Text('主题模式').fontSize(16).fontColor(this.foreground()).layoutWeight(1)
            Text(this.settings.themeMode === 'system' ? '跟随系统' : (this.dark() ? '深色' : '浅色'))
              .fontSize(12).fontColor(this.secondary())
          }
          Row({ space: 8 }) {
            ForEach(['system', 'light', 'dark'], (mode: string) => {
              Button(mode === 'system' ? '跟随系统' : (mode === 'light' ? '浅色' : '深色'))
                .layoutWeight(1).height(42).fontSize(13).padding({ left: 4, right: 4 })
                .backgroundColor(this.settings.themeMode === mode ? solidAccent(this.settings.accentColor) : this.pageBackground())
                .fontColor(this.settings.themeMode === mode ? solidAccentInk(this.settings.accentColor) : this.foreground())
                .onClick(() => { this.settings.themeMode = mode; this.persistSettings(); })
            })
          }
          Divider().color(this.line())
          Text('强调色').fontSize(16).fontColor(this.foreground()).width('100%')
          Row() {
            ForEach(['#FF2442', '#0A59F7', '#087F8C', '#7954CB', '#A65C14', '#417541'], (color: string) => {
              Button({ type: ButtonType.Circle }) {
                if (this.settings.accentColor.toUpperCase() === color.toUpperCase()) {
                  SymbolGlyph($r('sys.symbol.checkmark')).fontSize(18).fontColor([this.accentInk()])
                }
              }.width(40).height(40).backgroundColor(color).accessibilityText(color === '#FF2442' ? '汽水 Logo 红' : (color === '#0A59F7' ? '鸿蒙蓝' : `强调色 ${color}`))
                .onClick(() => this.applyColor(color))
              if (color !== '#417541') { Blank() }
            })
          }.width('100%')
          Row({ space: 10 }) {
            TextInput({ text: this.colorInput, placeholder: '#FF2442' }).layoutWeight(1).height(44)
              .fontColor(this.foreground()).backgroundColor(this.pageBackground()).maxLength(7)
              .onChange((value: string) => { this.colorInput = value; })
            Button('应用').height(44).backgroundColor(solidAccent(this.settings.accentColor)).fontColor(solidAccentInk(this.settings.accentColor))
              .onClick(() => this.applyColor(this.colorInput))
          }
        }.padding(18).backgroundColor(this.surface()).borderRadius(22)
this.SettingsHeading('浏览偏好')
        Column({ space: 18 }) {
          Column({ space: 6 }) {
            Text('自适应瀑布流').fontSize(16).fontColor(this.foreground()).width('100%')
            Text('根据窗口宽度和卡片最小宽度自动排列，适配横屏、分屏与折叠屏；不再提供手动列数。')
              .fontSize(12).fontColor(this.secondary()).width('100%').lineHeight(19)
          }
          Divider().color(this.line())
          Row() {
            Column({ space: 5 }) {
              Text('沉浸浏览').fontSize(16).fontColor(this.foreground())
              Text('隐藏卡片标题，让画面多一点').fontSize(12).fontColor(this.secondary())
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.settings.compactMode }).selectedColor(this.settings.accentColor)
              .onChange((enabled: boolean) => { this.settings.compactMode = enabled; this.persistSettings(); })
          }
        }.padding(18).backgroundColor(this.surface()).borderRadius(22)
        this.SettingsHeading('网站服务')
        this.ServiceRow('账号登录', '使用官网手机号登录、注册或重置密码', 'https://qishuibizhi.com/account/login?tab=1')
        this.ServiceRow('网站收藏', '在官网查看收藏与同步设置', 'https://qishuibizhi.com/favorites')
        this.ServiceRow('壁纸工具', '使用汽水网站提供的工具', 'https://qishuibizhi.com/tools')
        this.ServiceRow('意见反馈', '告诉我们你的想法', 'https://qishuibizhi.com/feedback')
        Text('本地收藏与外观设置保存在本机。账号、原图权限及云端数据由汽水网站提供。')
          .fontSize(12).fontColor(this.secondary()).lineHeight(20).width('100%').padding({ top: 16, bottom: 12 })
        Text('汽水壁纸 · 2.3.11').fontSize(12).fontColor(this.secondary()).width('100%').padding({ bottom: 20 })
      }.padding({ left: 20, right: 20, bottom: this.scrollBottomInset() }).width('100%')
    }.scrollBar(BarState.Off).width('100%').height('100%')
  }
  @Builder
  private DetailRailIcon(icon: Resource, label: string, enabled: boolean, color: string, action: () => void) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(icon).fontSize(22).fontColor([color])
    }.width(44).height(44).backgroundColor(Color.Transparent).enabled(enabled)
      .accessibilityText(label).onClick(action)
  }
  @Builder
  private DetailOverlay() {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersivePreviewPager({ sequence: this.previewSequence, dark: true, safeTop: this.safeTop,
        safeBottom: this.safeBottom, controller: this.previewController,
        busy: this.originalBusy || this.previewBusy,
        onActiveChange: (item: Wallpaper, index: number) => this.onPagerActive(item, index) })
        .width('100%').height('100%')
        .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
          [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      Column()
        .width('100%').height('100%')
        .linearGradient({ angle: 180, colors: [['#A6000000', 0], ['#00000000', 0.22], ['#00000000', 0.7], ['#99000000', 1]] })
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      Column() {
        Row({ space: 8 }) {
          this.IconButton(() => $r('sys.symbol.arrow_left'), '返回壁纸列表', () => { this.closeDetail(); })
          if (this.previewSequence.items.length > 1) {
            Text(`${this.previewSequence.index + 1} / ${this.previewSequence.items.length}`)
              .fontSize(13).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
              .padding({ left: 12, right: 12, top: 6, bottom: 6 }).backgroundColor('#40000000').borderRadius(14)
              .hitTestBehavior(HitTestMode.None).accessibilityText(`第 ${this.previewSequence.index + 1} 张，共 ${this.previewSequence.items.length} 张`)
          }
          Blank()
        }.width('100%').height(44).alignItems(VerticalAlign.Center)
        Blank()
      }.width('100%').height('100%').alignItems(HorizontalAlign.Start)
        .padding({ left: 12 + this.safeLeft, right: 12 + this.safeRight, top: this.safeTop + 8 })
        .hitTestBehavior(HitTestMode.Transparent)
      Column() {
        Blank()
        Row({ space: 10 }) {
          Column({ space: 6 }) {
            Text(this.selected.title || '未命名壁纸').fontSize(17).fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
            if (Number.isFinite(this.selected.width) && Number.isFinite(this.selected.height) &&
              this.selected.width > 0 && this.selected.height > 0) {
              Text(`${this.selected.width} × ${this.selected.height}`).fontSize(12).fontColor('#CCFFFFFF')
            }
            if (this.originalBusy && this.originalItemId === this.selected.id) {
              Row({ space: 6 }) {
                LoadingProgress().width(14).height(14).color('#FFFFFF')
                Text(this.originalStatus || '正在处理…').fontSize(12).fontColor('#E6FFFFFF').layoutWeight(1).maxLines(2)
              }.width('100%').padding({ top: 4 }).hitTestBehavior(HitTestMode.None)
            } else if (this.originalItemId === this.selected.id && this.originalNeedsAction &&
              this.originalStatus.length > 0) {
              Text(this.originalStatus).fontSize(12).fontColor('#E6FFFFFF').width('100%').padding({ top: 4 })
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).hitTestBehavior(HitTestMode.None)
            }
          }.width('100%').alignItems(HorizontalAlign.Start).layoutWeight(1)
            .alignSelf(ItemAlign.End).hitTestBehavior(HitTestMode.None)
          Column({ space: 10 }) {
            this.DetailRailIcon(this.favorite(this.selected) ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'),
              this.favorite(this.selected) ? '取消收藏' : '收藏壁纸', !this.favoriteBusy,
              this.favorite(this.selected) ? '#E84C66' : '#FFFFFF',
              () => this.toggleFavorite(this.selected))
            Column({ space: 4 }) {
              if (this.originalBusy) {
                Column() {
                  LoadingProgress().width(22).height(22).color('#FFFFFF')
                }.width(44).height(44).justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.None)
              } else {
                this.DetailRailIcon($r('sys.symbol.arrow_down_circle'), '下载原图', true, '#FFFFFF',
                  () => this.openOriginal())
              }
              Text('原图').fontSize(11).fontColor('#FFFFFF')
            }.alignItems(HorizontalAlign.Center).hitTestBehavior(HitTestMode.None)
            Column({ space: 4 }) {
              if (this.previewBusy) {
                Column() {
                  LoadingProgress().width(22).height(22).color('#FFFFFF')
                }.width(44).height(44).justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.None)
              } else {
                this.DetailRailIcon($r('sys.symbol.square_and_arrow_down'), '保存预览', true, '#FFFFFF',
                  () => this.savePreview())
              }
              Text('预览').fontSize(11).fontColor('#FFFFFF')
            }.alignItems(HorizontalAlign.Center).hitTestBehavior(HitTestMode.None)
            if (this.originalItemId === this.selected.id && this.originalNeedsAction &&
              this.originalStatus.length > 0) {
              Button('打开官网处理').height(44).fontSize(13)
                .backgroundColor('#33000000').fontColor('#FFFFFF')
                .accessibilityText('打开官网处理原图').onClick(() => this.openOriginalHelp())
            } else if (this.originalItemId === this.selected.id && this.originalSavedPath.length > 0) {
              Button('高清预览原图').height(44).fontSize(13)
                .backgroundColor('#33000000').fontColor('#FFFFFF')
                .accessibilityText('高清预览已下载原图').onClick(() => this.previewOriginal())
            }
          }.alignItems(HorizontalAlign.Center).hitTestBehavior(HitTestMode.None)
        }.width('100%').alignItems(VerticalAlign.Bottom)
      }.width('100%').height('100%').alignItems(HorizontalAlign.Start)
        .padding({ left: 16 + this.safeLeft, right: 12 + this.safeRight, bottom: this.safeBottom + 16 })
        .hitTestBehavior(HitTestMode.Transparent)
    }.width('100%').height('100%').backgroundColor('#000000').hitTestBehavior(HitTestMode.None)
  }
  @Builder
  private NavigationItem(index: number, label: string, icon: Resource) {
    Column({ space: 2 }) {
      if (index < 2) {
        Image(icon).width(20).height(20).fillColor(this.tab === index ? solidAccentInk(this.settings.accentColor) : this.secondary())
          .accessibilityLevel('no')
      } else {
        SymbolGlyph(icon).fontSize(20).fontColor([this.tab === index ? solidAccentInk(this.settings.accentColor) : this.secondary()])
      }
      Text(label).fontSize(10).fontWeight(this.tab === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.tab === index ? solidAccentInk(this.settings.accentColor) : this.secondary())
    }.layoutWeight(1).height(44).justifyContent(FlexAlign.Center).borderRadius(22)
      .backgroundColor(this.tab === index ? solidAccent(this.settings.accentColor) : Color.Transparent).accessibilityText(label)
      .onClick(() => { this.handleNavTap(index); this.selectTab(index); })
  }

  @Builder
  private CurrentPage() {
    if (this.tab === 0) { this.CollectionPage() }
    else if (this.tab === 1) {
      NativeCategoryPage({ bridge: this.portalControl, scrollTopKey: this.categoryScrollTopKey, resumeKey: this.categoryResumeKey, active: this.categoryActive && !this.portalOpen, blocked: this.originalBusy || this.accountRefreshing || this.videoOpen || this.detailOpen,
        accentColor: this.settings.accentColor, dark: this.dark(), bottomInset: this.scrollBottomInset(),
        onSelectWallpaper: (item: Wallpaper, list: Wallpaper[]) => { this.openDetail(item, list, 'category'); },
        onSelectVideo: (item: DiscoveryItem) => {
          this.selectedVideoSource = item.mediaUrl || '';
          this.selectedVideoTitle = item.title;
          this.selectedVideoPoster = item.thumbnail;
          this.selectedVideoPageUrl = item.url;
          this.videoOpen = true;
        },
        onSearch: () => { this.selectTab(0); },
        onOpenOfficial: (url: string) => this.openPortal(url) })
    }
    else if (this.tab === 2) { this.DownloadPage() }
    else if (this.favoritesOpen) { this.CollectionPage() }
    else { this.SettingsPage() }
  }
  @Builder
  private BasicNavigationShell(context: NavigationShellContext, content: () => void) {
    Stack({ alignContent: Alignment.Bottom }) {
      this.CurrentPage()
      if (!this.keyboardShown) {
        Row({ space: 4 }) {
          this.NavigationItem(0, '发现', $r('app.media.nav_compass'))
          this.NavigationItem(1, '分类', $r('app.media.nav_grid'))
          this.NavigationItem(2, '下载', $r('sys.symbol.arrow_down_circle'))
          this.NavigationItem(3, '我的', $r('sys.symbol.person'))
        }.padding(5).width('92%').constraintSize({ maxWidth: 480 }).borderRadius(27)
          .backgroundColor(this.dark() ? '#A61C2026' : '#B3FFFFFF')
          .backgroundBlurStyle(BlurStyle.COMPONENT_THIN, { colorMode: this.dark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT })
          .border({ width: 0.5, color: this.dark() ? '#30FFFFFF' : '#B3FFFFFF' })
          .shadow({ radius: 16, color: this.dark() ? '#44000000' : '#120C2438', offsetY: 4 })
          .margin({ bottom: NavigationLayout.bottomMargin(this.safeBottom) })
      }
    }.width('100%').height('100%')
  }

  build() {
    Stack() {
      // A single official session supplies public catalog data and account/original services.
      WebPortal({ url: this.portalUrl, accentColor: this.settings.accentColor, dark: this.dark(), control: this.portalControl,
        serviceVisible: this.portalOpen,
        onClose: () => this.closePortal(),
        onDownloaded: () => {
          this.reloadDownloads();
          if (this.originalBusy) { this.originalStatus = '文件已保存，正在更新下载列表…'; }
        },
        onAccountChanged: (profile: AccountProfile) => this.receiveAccount(profile),
        onPageLoaded: () => this.onServiceLoaded(),
        onServiceError: () => { if (!this.portalOpen) { this.catalogLoading = false; this.catalogError = true; } } })
        .padding({ top: this.safeTop, bottom: this.safeBottom, left: this.safeLeft, right: this.safeRight })
        .opacity(this.portalOpen ? 1 : 0)
        .hitTestBehavior(this.portalOpen ? HitTestMode.Default : HitTestMode.None)
        .accessibilityLevel(this.portalOpen ? 'auto' : 'no-hide-descendants')
      Column() {
        this.navigationShell(this.navigationContext, () => { this.CurrentPage(); })
      }.width('100%').height('100%').padding({ top: this.safeTop, left: this.safeLeft, right: this.safeRight })
        .backgroundColor(this.pageBackground())
        .linearGradient({ angle: 145, colors: [[this.accentWash(), 0], [this.pageBackground(), 0.38]] })
        .visibility(this.portalOpen ? Visibility.Hidden : Visibility.Visible)
      if (this.detailOpen && !this.portalOpen) { this.DetailOverlay() }
      if (this.videoOpen && !this.portalOpen) {
        NativeVideoPreview({ source: this.selectedVideoSource, title: this.selectedVideoTitle, poster: this.selectedVideoPoster,
          pageUrl: this.selectedVideoPageUrl,
          accentColor: this.settings.accentColor, dark: this.dark(), safeTop: this.safeTop, safeBottom: this.safeBottom,
          bridge: this.portalControl, onSaved: () => this.reloadDownloads(),
          onOpenOfficial: () => { this.portalOpen = true; }, onClose: () => { this.videoOpen = false; } })
          .padding({ left: this.safeLeft, right: this.safeRight })
      }
      if (this.filePreview.length > 0 && !this.portalOpen) {
        HdImagePreview({ path: this.filePreview, name: this.filePreviewName, fileSize: this.filePreviewSize,
          dark: this.dark(), accentColor: this.settings.accentColor,
          safeTop: this.safeTop, safeBottom: this.safeBottom, onClose: () => { this.filePreview = ''; } })
          .padding({ left: this.safeLeft, right: this.safeRight })
      }
    }.width('100%').height('100%').backgroundColor(this.pageBackground())
      .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
        [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      .onAreaChange((_oldArea: Area, area: Area) => { this.viewportWidth = Number(area.width); })
  }
}
// delivery re=#d-12
