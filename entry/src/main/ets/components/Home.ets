import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { Wallpaper, AppSettings } from '../models/Wallpaper';
import { WallpaperDataSource } from '../models/WallpaperDataSource';
import { PreferencesStore } from '../services/PreferencesStore';
import { DownloadStore, DownloadRecord } from '../services/DownloadStore';
import { PreviewDownload } from '../services/PreviewDownload';
import { SiteCatalog } from '../services/SiteCatalog';
import { WebPortal, PortalControl } from '../components/WebPortal';
import { PublicThumbnail } from './PublicThumbnail';
import { NavigationShellOptions, NavigationShellContext } from '../models/NavigationShellOptions';
import { AccountProfile } from '../models/AccountProfile';

interface SectionTitleContent {
  title: string;
  subtitle: string;
}

class CatalogPayload {
  items: Wallpaper[] = [];
  hasMore: boolean = true;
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
  @State @Watch('updateVisibleData') private favorites: Wallpaper[] = [];
  @State private downloads: DownloadRecord[] = [];
  @State @Watch('updateVisibleData') private keyword: string = '';
  @State @Watch('updateVisibleData') private filter: string = '全部';
  @State @Watch('updateVisibleData') private category: string = '手机壁纸';
  @State private catalogLoading: boolean = true;
  @State private catalogError: boolean = false;
  @State private hasMore: boolean = true;
  @State private detailOpen: boolean = false;
  @State private selected: Wallpaper = new Wallpaper();
  @State private portalOpen: boolean = false;
  @State private portalUrl: string = 'https://qishuibizhi.com/';
  @State private previewBusy: boolean = false;
  @State private colorInput: string = '#087F8C';
  @State @Watch('syncNavigationOptions') private viewportWidth: number = 390;
  @State private navigationOptions: NavigationShellOptions = new NavigationShellOptions();
  @State private filePreview: string = '';
  private navigationContext: NavigationShellContext = new NavigationShellContext();
  private portalControl: PortalControl = new PortalControl();
  private cardSource: WallpaperDataSource = new WallpaperDataSource();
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
  private pageBackground(): string { return this.dark() ? '#101317' : '#F3F5F7'; }
  private surface(): string { return this.dark() ? '#1C2026' : '#FFFFFF'; }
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
    this.control.onShow = () => { this.refreshAccount(); };
    this.alive = true;
    this.navigationContext.options = this.navigationOptions;
    this.navigationOptions.onChange = (index: number) => this.selectTab(index);
    this.syncNavigationOptions();
    this.restore();
    this.timer = setTimeout(() => { this.serviceAttached = true; this.collect(0); }, 2500);
  }
  aboutToDisappear(): void {
    this.control.onBack = () => false;
    this.control.onShow = () => {};
    this.alive = false;
    clearTimeout(this.timer);
  }
  private async restore(): Promise<void> {
    this.settings = await PreferencesStore.loadSettings(this.context());
    this.colorInput = this.settings.accentColor;
    this.favorites = await PreferencesStore.loadFavorites(this.context());
    const cache = await PreferencesStore.loadCachedWallpapers(this.context());
    if (this.items.length === 0 && cache.length > 0) { this.items = cache; }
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
  private toggleFavorite(item: Wallpaper): void {
    const added = !this.favorite(item);
    this.favorites = added ? [item, ...this.favorites] : this.favorites.filter((entry: Wallpaper) => entry.id !== item.id);
    PreferencesStore.saveFavorites(this.context(), this.favorites).catch(() => this.toast('收藏保存失败，请重试'));
    this.toast(added ? '已加入本地收藏' : '已取消收藏');
  }
  private reloadDownloads(): void {
    try { this.downloads = DownloadStore.list(this.context()); } catch (_) { this.toast('下载列表读取失败'); }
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
    } catch (_) { this.toast('预览保存失败，可通过网站获取原图'); }
    this.previewBusy = false;
  }
  private onForegroundChanged(): void {
    if (this.alive) { this.refreshAccount(); }
  }
  private receiveAccount(profile: AccountProfile): void {
    if (!this.alive) { return; }
    if (profile.avatar !== this.account.avatar) { this.accountAvatarFailed = false; }
    this.account = profile;
  }
  private async refreshAccount(notify: boolean = false): Promise<void> {
    if (this.accountRefreshing || !this.alive) { return; }
    this.accountRefreshing = true;
    try {
      const profile = await this.portalControl.refreshAccount();
      this.receiveAccount(profile);
      if (notify && this.alive) {
        this.toast(profile.status === 'signedIn' ? '已同步官网账号状态' :
          (profile.status === 'guest' ? '当前尚未登录' : '暂未确认账号状态，请打开官网查看'));
      }
    } catch (_) {
      if (notify && this.alive) { this.toast('账号状态读取失败，请重试'); }
    } finally {
      this.accountRefreshing = false;
    }
  }
  private openAccount(): void {
    if (this.account.status === 'signedIn') {
      this.openPortal(this.account.profileUrl || 'https://qishuibizhi.com/');
    } else {
      this.portalControl.openAccount();
      this.portalOpen = true;
    }
  }
  private openPortal(url: string): void {
    if (!/^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(url)) { return; }
    if (this.portalUrl === url && this.portalControl.currentUrl() !== url) { this.portalControl.navigate(url); }
    this.portalUrl = url;
    this.portalOpen = true;
  }
  private closePortal(): void {
    this.portalControl.dismiss();
    this.portalControl.evaluate(SiteCatalog.closeCardScript()).catch(() => {});
    this.portalOpen = false;
    const home = 'https://qishuibizhi.com/';
    if (this.portalControl.currentUrl().split('#')[0] !== home) {
      if (this.portalUrl === home) { this.portalControl.navigate(home); }
      this.portalUrl = home;
    }
    this.collect(0);
  }
  private async openOriginal(): Promise<void> {
    const item = this.selected;
    try {
      // Open the existing public card in its live session; no private API or ticket access.
      const result = await this.portalControl.evaluate(SiteCatalog.openCardScript(item.thumbnail));
      if (result === 'true') { this.portalOpen = true; return; }
    } catch (_) {}
    this.openPortal(item.url);
    this.toast('请在网站中选择这张壁纸获取原图');
  }

  onBackPress(): boolean {
    if (this.portalOpen) {
      if (!this.portalControl.back()) { this.closePortal(); }
      return true;
    }
    if (this.filePreview.length > 0) { this.filePreview = ''; return true; }
    if (this.detailOpen) { this.detailOpen = false; return true; }
    if (this.tab !== 0) { this.tab = 0; return true; }
    const now = Date.now();
    if (now - this.lastBackAt < 2000) { return false; }
    this.lastBackAt = now;
    this.toast('再按一次返回退出');
    return true;
  }

  private onServiceLoaded(): void {
    this.serviceAttached = true;
    if (this.portalOpen) { return; }
    this.portalControl.evaluate(SiteCatalog.categoryScript(this.category))
      .then(() => { clearTimeout(this.timer); this.timer = setTimeout(() => this.collect(0), 800); })
      .catch(() => this.collect(0));
  }
  private chooseCategory(value: string): void {
    if (this.catalogLoading || this.category === value) { return; }
    this.category = value;
    this.keyword = '';
    this.catalogLoading = true;
    this.catalogError = false;
    this.hasMore = true;
    clearTimeout(this.timer);
    this.portalControl.evaluate(SiteCatalog.categoryScript(value)).then((result: string) => {
      if (result !== 'true') { this.catalogLoading = false; this.catalogError = true; return; }
      this.timer = setTimeout(() => this.collect(0), 1400);
    }).catch(() => { this.catalogLoading = false; this.catalogError = true; });
  }
  private async collect(attempt: number = 0): Promise<void> {
    if (this.collecting || !this.alive || !this.serviceAttached || this.portalOpen) { return; }
    this.collecting = true;
    let found = 0;
    try {
      if (!/^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(this.portalControl.currentUrl())) {
        throw new Error('Unexpected service origin');
      }
      await this.portalControl.evaluate(SiteCatalog.categoryScript(this.category));
      let text = await this.portalControl.evaluate(SiteCatalog.extractionScript());
      if (!this.alive) { this.collecting = false; return; }
      if (text.startsWith('"')) { text = JSON.parse(text) as string; }
      const payload: CatalogPayload = JSON.parse(text) as CatalogPayload;
      if (!Array.isArray(payload.items)) { throw new Error('Invalid catalog'); }
      const valid: Wallpaper[] = payload.items.filter((item: Wallpaper) =>
        typeof item.id === 'string' && item.id.length > 0 && typeof item.title === 'string' &&
        typeof item.url === 'string' && /^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(item.url) &&
        typeof item.thumbnail === 'string' && /^https:\/\//i.test(item.thumbnail) && item.category === this.category);
      found = valid.length;
      if (found > 0) {
        const merged: Wallpaper[] = [...this.items];
        valid.forEach((item: Wallpaper) => {
          const index = merged.findIndex((entry: Wallpaper) => entry.id === item.id);
          if (index >= 0) { merged[index] = item; } else { merged.push(item); }
        });
        this.items = merged.slice(-500);
        this.catalogError = false;
        this.catalogLoading = false;
        this.hasMore = payload.hasMore !== false;
        PreferencesStore.saveCachedWallpapers(this.context(), this.items).catch(() => {});
      }
    } catch (_) { /* Retry while the site's client-rendered content is loading. */ }
    this.collecting = false;
    clearTimeout(this.timer);
    if (this.alive && attempt < (found > 0 ? 3 : 12)) {
      this.timer = setTimeout(() => this.collect(attempt + 1), 1800);
    } else {
      this.catalogLoading = false;
      if (found === 0) { this.catalogError = true; }
    }
  }
  private refreshCatalog(): void {
    this.catalogLoading = true;
    this.catalogError = false;
    clearTimeout(this.timer);
    try {
      this.portalControl.refresh();
      this.timer = setTimeout(() => this.collect(0), 2500);
    } catch (_) { this.catalogLoading = false; this.catalogError = true; }
  }
  private loadMore(): void {
    if (this.catalogLoading) { return; }
    this.catalogLoading = true;
    try {
      clearTimeout(this.timer);
      this.portalControl.evaluate(SiteCatalog.loadMoreScript())
        .then(() => { this.timer = setTimeout(() => this.collect(0), 1200); })
        .catch(() => { this.catalogLoading = false; this.catalogError = true; });
    } catch (_) { this.catalogLoading = false; this.catalogError = true; }
  }
  private visibleItems(): Wallpaper[] {
    const source = this.tab === 1 ? this.favorites : this.items;
    const query = this.keyword.trim().toLowerCase();
    return source.filter((item: Wallpaper) => {
      const textMatch = query.length === 0 || `${item.title} ${item.category}`.toLowerCase().includes(query);
      const shapeMatch = this.filter === '全部' ||
        (this.filter === '横屏' && item.width > 0 && item.width >= item.height) ||
        (this.filter === '竖屏' && item.height > item.width);
      return textMatch && (this.tab === 0 ? item.category === this.category : shapeMatch);
    });
  }
  private updateVisibleData(): void {
    this.syncNavigationOptions();
    this.cardSource.update(this.visibleItems());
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
    const available = Math.max(1, this.viewportWidth - this.safeLeft - this.safeRight - 24);
    const preferredWidth = this.category === '电脑壁纸' && this.tab === 0 ? 216 :
      (this.category === '头像' && this.tab === 0 ? 128 : 156);
    const automatic = Math.max(1, Math.min(8, Math.floor((available + 10) / (preferredWidth + 10))));
    const manualLimit = Math.max(1, Math.floor((available + 10) / 110));
    const count = this.settings.adaptiveGrid ? automatic : Math.min(this.settings.gridColumns, manualLimit);
    return '1fr '.repeat(count).trim();
  }
  private scrollBottomInset(): number {
    return this.keyboardShown ? 12 : this.safeBottom + 76;
  }
  private selectTab(index: number): void {
    if (index === this.tab) { return; }
    this.tab = index;
    this.keyword = '';
    this.filter = '全部';
    if (index === 2) { this.reloadDownloads(); }
  }

  @Builder
  private IconButton(icon: () => Resource, label: string, action: () => void) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(icon()).fontSize(21).fontColor([this.foreground()])
    }.width(44).height(44).backgroundColor(this.surface()).accessibilityText(label).onClick(action)
  }
  @Builder
  private SectionTitle($$: SectionTitleContent) {
    Column({ space: 6 }) {
      Text($$.title).fontSize(32).fontWeight(FontWeight.Bold).fontColor(this.foreground())
      Text($$.subtitle).fontSize(13).fontColor(this.secondary())
    }.alignItems(HorizontalAlign.Start).layoutWeight(1)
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
  private WallpaperCard(item: Wallpaper) {
    Column({ space: 9 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        PublicThumbnail({ url: item.thumbnail, fit: ImageFit.Cover, decodeWidth: 640, decodeHeight: 960,
          placeholderColor: this.line(), labelColor: this.secondary(),
          onOpen: () => { this.selected = item; this.detailOpen = true; } })
          .width('100%').aspectRatio(item.width > 0 && item.height > 0 ?
            Math.max(0.5, Math.min(2.4, item.width / item.height)) : 0.8)
          .borderRadius(18).clip(true).accessibilityText(`${item.title}，查看壁纸详情`)
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.favorite(item) ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
            .fontSize(19).fontColor([this.favorite(item) ? '#E84C66' : '#FFFFFF'])
        }.width(44).height(44).backgroundColor('#66000000').margin(8)
          .accessibilityText(this.favorite(item) ? '取消收藏' : '收藏壁纸')
          .onClick(() => this.toggleFavorite(item))
      }
      if (!this.settings.compactMode) {
        Column({ space: 6 }) {
          Text(item.title || '未命名壁纸').fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.foreground()).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Text(item.category || (item.width > 0 ? `${item.width} × ${item.height}` : '汽水精选'))
            .fontSize(11).fontColor(this.secondary()).width('100%')
        }.width('100%').alignItems(HorizontalAlign.Start)
          .onClick(() => { this.selected = item; this.detailOpen = true; })
      }
    }.alignItems(HorizontalAlign.Start)
  }
  @Builder
  private CollectionPage() {
    Column({ space: 10 }) {
      if (this.tab === 1) {
        Row() {
          Text('我的收藏').fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.foreground())
          Blank()
          Text('保存在本机').fontSize(12).fontColor(this.secondary())
        }.width('100%').padding({ top: 6 })
      }
      Row({ space: 8 }) {
        TextInput({ text: this.keyword, placeholder: this.tab === 1 ? '搜索本地收藏' : '搜索已载入的壁纸' })
          .layoutWeight(1).height(44).fontSize(14).fontColor(this.foreground()).placeholderColor(this.secondary())
          .backgroundColor(this.surface()).borderRadius(16).caretColor(this.settings.accentColor)
          .onChange((value: string) => { this.keyword = value; })
        this.IconButton(() => $r('sys.symbol.arrow_clockwise'), '刷新壁纸', () => this.refreshCatalog())
      }.width('100%')
      Row({ space: 8 }) {
        ForEach(this.tab === 0 ? ['手机壁纸', '电脑壁纸', '头像'] : ['全部', '横屏', '竖屏'], (label: string) => {
          Button(label).height(40).fontSize(14).layoutWeight(1).padding({ left: 4, right: 4 })
            .fontWeight((this.tab === 0 ? this.category : this.filter) === label ? FontWeight.Bold : FontWeight.Normal)
            .backgroundColor((this.tab === 0 ? this.category : this.filter) === label ? this.settings.accentColor : this.surface())
            .fontColor((this.tab === 0 ? this.category : this.filter) === label ? this.accentInk() : this.secondary())
            .enabled(this.tab === 1 || !this.catalogLoading)
            .onClick(() => { if (this.tab === 0) { this.chooseCategory(label); } else { this.filter = label; } })
        })
        Text(`${this.visibleItems().length} 张`).fontSize(12).fontColor(this.secondary())
      }.width('100%')
      if (this.tab === 0 && this.catalogError) {
        Row({ space: 10 }) {
          Text(this.items.length > 0 ? '当前显示缓存，连接恢复后可刷新' : '暂时未获取到壁纸，请刷新或前往网站服务')
            .fontSize(12).fontColor(this.secondary()).layoutWeight(1)
          Button('重试').fontSize(12).height(36).backgroundColor(this.surface()).fontColor(this.foreground())
            .onClick(() => this.refreshCatalog())
        }.padding(12).backgroundColor(this.surface()).borderRadius(14)
      }
      if (this.visibleItems().length > 0) {
        WaterFlow({ footer: this.CollectionFooter }) {
          LazyForEach(this.cardSource, (item: Wallpaper) => {
            FlowItem() { this.WallpaperCard(item) }
          }, (item: Wallpaper) => item.id)
        }.cachedCount(2).columnsTemplate(this.columns()).columnsGap(10).rowsGap(this.settings.compactMode ? 10 : 16)
          .layoutWeight(1).width('100%')
          .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      } else if (this.catalogLoading && this.tab === 0) {
        Column({ space: 16 }) {
          LoadingProgress().width(40).height(40).color(this.settings.accentColor)
          Text('正在发现新鲜壁纸…').fontSize(15).fontColor(this.secondary())
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      } else {
        this.EmptyState($r('sys.symbol.heart'), this.tab === 1 ? '把喜欢的留在这里' : '还没有匹配的壁纸',
          this.tab === 1 ? '在壁纸上轻点爱心，随时回来看看。' : '试试其他关键词，或刷新后重新载入。')
      }
      if (this.visibleItems().length === 0) { this.CollectionFooter() }
    }.padding({ top: 8, left: 12, right: 12 }).width('100%').height('100%')
  }
  @Builder
  private CollectionFooter() {
    Column() {
      if (this.tab === 0) {
        Row({ space: 10 }) {
          Button(this.catalogLoading ? '正在载入…' : (this.hasMore ? '载入更多' : '已浏览全部内容'))
            .height(44).layoutWeight(1).fontColor(this.foreground()).backgroundColor(this.surface())
            .enabled(!this.catalogLoading && this.hasMore).onClick(() => this.loadMore())
          Button('网站服务').height(44).fontColor(this.secondary()).backgroundColor(Color.Transparent)
            .onClick(() => this.openPortal('https://qishuibizhi.com/'))
        }.width('100%')
      }
    }.width('100%').padding({ top: 12, bottom: this.scrollBottomInset() })
  }
  @Builder
  private DownloadPage() {
    Column({ space: 20 }) {
      Row() {
        this.SectionTitle({ title: '下载管理', subtitle: `${this.downloads.length} 个文件 · 导出后随时使用` })
        this.IconButton(() => $r('sys.symbol.arrow_clockwise'), '刷新下载列表', () => this.reloadDownloads())
      }.padding({ top: 18 }).width('100%')
      if (this.downloads.length === 0) {
        this.EmptyState($r('sys.symbol.arrow_down_circle'), '让喜欢的壁纸触手可及',
          '在详情页保存预览，或通过网站获取原图。\n下载后在这里导出到系统文件。')
      } else {
        List({ space: 12 }) {
          ForEach(this.downloads, (record: DownloadRecord) => {
            ListItem() {
              Row({ space: 12 }) {
                Image(`file://${record.path}`).width(64).height(76).objectFit(ImageFit.Cover).borderRadius(12)
                  .backgroundColor(this.line()).onClick(() => { this.filePreview = record.path; })
                Column({ space: 7 }) {
                  Text(record.name).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.foreground())
                    .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(DownloadStore.sizeLabel(record.size)).fontSize(12).fontColor(this.secondary())
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Button('导出').height(40).fontSize(13).backgroundColor(this.settings.accentColor)
                  .fontColor(this.accentInk()).onClick(() => this.exportFile(record))
              }.padding(14).backgroundColor(this.surface()).borderRadius(20)
            }
          }, (record: DownloadRecord) => record.path)
        }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
      }
      Text('未导出的文件保存在应用内，卸载前请先导出。').fontSize(12).fontColor(this.secondary())
        .width('100%').padding({ bottom: 12 })
    }.padding({ left: 20, right: 20, bottom: this.scrollBottomInset() }).width('100%').height('100%')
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
    Scroll() {
      Column({ space: 10 }) {
        Row() { this.SectionTitle({ title: '我的空间', subtitle: '把汽水，调成你喜欢的样子' }) }.padding({ top: 18, bottom: 16 })
        Column({ space: 14 }) {
          Row({ space: 14 }) {
            if (this.account.avatar.length > 0 && !this.accountAvatarFailed) {
              Image(this.account.avatar).width(52).height(52).objectFit(ImageFit.Cover).borderRadius(26)
                .accessibilityText('账号头像').onError(() => { this.accountAvatarFailed = true; })
            } else {
              Stack() {
                SymbolGlyph($r('sys.symbol.person_fill')).fontSize(26).fontColor([this.settings.accentColor])
              }.width(52).height(52).borderRadius(26).backgroundColor(this.pageBackground())
            }
            Column({ space: 6 }) {
              Text(this.account.status === 'signedIn' ? (this.account.displayName || '已登录账号') : '登录汽水账号')
                .fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.foreground())
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Text(this.account.status === 'signedIn' ? '已登录 · 与官网共用账号' :
                (this.account.status === 'guest' ? '登录后使用网站账号功能' : '账号状态待确认，可打开官网查看'))
                .fontSize(12).fontColor(this.secondary()).width('100%')
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([this.secondary()])
          }.width('100%').onClick(() => this.openAccount())
          Row({ space: 10 }) {
            Button(this.account.status === 'signedIn' ? '管理账号' : '官网登录').height(42).layoutWeight(1)
              .fontColor(this.accentInk()).backgroundColor(this.settings.accentColor).onClick(() => this.openAccount())
            Button(this.accountRefreshing ? '正在同步…' : '刷新状态').height(42).layoutWeight(1)
              .fontColor(this.foreground()).backgroundColor(this.pageBackground()).enabled(!this.accountRefreshing)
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
                .layoutWeight(1).height(42).fontSize(13)
                .backgroundColor(this.settings.themeMode === mode ? this.settings.accentColor : this.pageBackground())
                .fontColor(this.settings.themeMode === mode ? this.accentInk() : this.foreground())
                .onClick(() => { this.settings.themeMode = mode; this.persistSettings(); })
            })
          }
          Divider().color(this.line())
          Text('强调色').fontSize(16).fontColor(this.foreground()).width('100%')
          Row() {
            ForEach(['#087F8C', '#3867D6', '#7954CB', '#C34069', '#A65C14', '#417541'], (color: string) => {
              Button({ type: ButtonType.Circle }) {
                if (this.settings.accentColor.toUpperCase() === color.toUpperCase()) {
                  SymbolGlyph($r('sys.symbol.checkmark')).fontSize(18).fontColor([this.accentInk()])
                }
              }.width(40).height(40).backgroundColor(color).accessibilityText(`强调色 ${color}`)
                .onClick(() => this.applyColor(color))
              if (color !== '#417541') { Blank() }
            })
          }.width('100%')
          Row({ space: 10 }) {
            TextInput({ text: this.colorInput, placeholder: '#087F8C' }).layoutWeight(1).height(44)
              .fontColor(this.foreground()).backgroundColor(this.pageBackground()).maxLength(7)
              .onChange((value: string) => { this.colorInput = value; })
            Button('应用').height(44).backgroundColor(this.settings.accentColor).fontColor(this.accentInk())
              .onClick(() => this.applyColor(this.colorInput))
          }
        }.padding(18).backgroundColor(this.surface()).borderRadius(22)
        this.SettingsHeading('浏览偏好')
        Column({ space: 18 }) {
          Column({ space: 12 }) {
            Text('每行壁纸').fontSize(16).fontColor(this.foreground()).width('100%')
            Row({ space: 8 }) {
              ForEach([0, 1, 2, 3], (count: number) => {
                Button(count === 0 ? '自适应' : `${count} 列`).layoutWeight(1).height(40).fontSize(13)
                  .backgroundColor((this.settings.adaptiveGrid ? count === 0 : count === this.settings.gridColumns) ?
                    this.settings.accentColor : this.pageBackground())
                  .fontColor((this.settings.adaptiveGrid ? count === 0 : count === this.settings.gridColumns) ?
                    this.accentInk() : this.foreground())
                  .onClick(() => {
                    this.settings.adaptiveGrid = count === 0;
                    if (count > 0) { this.settings.gridColumns = count; }
                    this.persistSettings();
                  })
              })
            }.width('100%')
            Text('根据窗口宽度和壁纸类型自动排列，适配横屏与分屏。')
              .fontSize(12).fontColor(this.secondary()).width('100%')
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
        Text('汽水壁纸 · 2.1.1').fontSize(12).fontColor(this.secondary()).width('100%').padding({ bottom: 20 })
      }.padding({ left: 20, right: 20, bottom: this.scrollBottomInset() }).width('100%')
    }.scrollBar(BarState.Off).width('100%').height('100%')
  }
  @Builder
  private DetailPage() {
    Column({ space: 16 }) {
      Row({ space: 12 }) {
        this.IconButton(() => $r('sys.symbol.arrow_left'), '返回壁纸列表', () => { this.detailOpen = false; })
        Text('壁纸详情').fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.foreground()).layoutWeight(1)
        this.IconButton(() => this.favorite(this.selected) ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'),
          '切换收藏', () => this.toggleFavorite(this.selected))
      }.padding({ top: 10 }).width('100%')
      PublicThumbnail({ url: this.selected.thumbnail, fit: ImageFit.Contain, decodeWidth: 1024, decodeHeight: 1024,
        placeholderColor: this.surface(), labelColor: this.secondary() }).width('100%').layoutWeight(1)
        .borderRadius(24).clip(true)
      Column({ space: 8 }) {
        Text(this.selected.title || '未命名壁纸').fontSize(24).fontWeight(FontWeight.Bold)
          .fontColor(this.foreground()).maxLines(2)
        Text(`${this.selected.category || '汽水壁纸'}${this.selected.width > 0 ?
          ` · 站点标注 ${this.selected.width} × ${this.selected.height}` : ''}`)
          .fontSize(13).fontColor(this.secondary())
      }.alignItems(HorizontalAlign.Start).width('100%')
      Row({ space: 12 }) {
        Button(this.previewBusy ? '正在保存…' : '保存预览').height(50).layoutWeight(1)
          .backgroundColor(this.surface()).fontColor(this.foreground()).enabled(!this.previewBusy)
          .onClick(() => this.savePreview())
        Button('获取原图').height(50).layoutWeight(1).backgroundColor(this.settings.accentColor)
          .fontColor(this.accentInk()).onClick(() => this.openOriginal())
      }
      Text('预览保存在应用下载中；原图通过网站验证账号与下载权限。').fontSize(11)
        .fontColor(this.secondary()).width('100%').padding({ bottom: 16 })
    }.padding({ left: 20 + this.safeLeft, right: 20 + this.safeRight, top: this.safeTop, bottom: this.safeBottom })
      .width('100%').height('100%').backgroundColor(this.pageBackground())
  }
  @Builder
  private NavigationItem(index: number, label: string, icon: Resource) {
    Column({ space: 2 }) {
      SymbolGlyph(icon).fontSize(20).fontColor([this.tab === index ? this.accentInk() : this.secondary()])
      Text(label).fontSize(10).fontWeight(this.tab === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.tab === index ? this.accentInk() : this.secondary())
    }.layoutWeight(1).height(46).justifyContent(FlexAlign.Center).borderRadius(23)
      .backgroundColor(this.tab === index ? this.settings.accentColor : Color.Transparent).accessibilityText(label)
      .onClick(() => this.selectTab(index))
  }

  @Builder
  private CurrentPage() {
    if (this.tab === 0 || this.tab === 1) { this.CollectionPage() }
    else if (this.tab === 2) { this.DownloadPage() }
    else { this.SettingsPage() }
  }
  @Builder
  private BasicNavigationShell(context: NavigationShellContext, content: () => void) {
    Stack({ alignContent: Alignment.Bottom }) {
      this.CurrentPage()
      if (!this.keyboardShown) {
        Row({ space: 4 }) {
          this.NavigationItem(0, '发现', $r('sys.symbol.square_grid_2x2'))
          this.NavigationItem(1, '收藏', $r('sys.symbol.heart'))
          this.NavigationItem(2, '下载', $r('sys.symbol.arrow_down_circle'))
          this.NavigationItem(3, '我的', $r('sys.symbol.person'))
        }.padding(4).width('92%').constraintSize({ maxWidth: 480 }).borderRadius(27)
          .backgroundColor(this.dark() ? '#A61C2026' : '#B3FFFFFF')
          .backgroundBlurStyle(BlurStyle.COMPONENT_THIN, { colorMode: this.dark() ? ThemeColorMode.DARK : ThemeColorMode.LIGHT })
          .border({ width: 0.5, color: this.dark() ? '#30FFFFFF' : '#B3FFFFFF' })
          .shadow({ radius: 16, color: this.dark() ? '#44000000' : '#120C2438', offsetY: 4 })
          .margin({ bottom: this.safeBottom + 5 })
      }
    }.width('100%').height('100%')
  }

  build() {
    Stack() {
      // A single official session supplies public catalog data and account/original services.
      WebPortal({ url: this.portalUrl, accentColor: this.settings.accentColor, dark: this.dark(), control: this.portalControl,
        onClose: () => this.closePortal(),
        onDownloaded: () => { this.reloadDownloads(); },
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
        .visibility(this.portalOpen ? Visibility.Hidden : Visibility.Visible)
      if (this.detailOpen && !this.portalOpen) { this.DetailPage() }
      if (this.filePreview.length > 0 && !this.portalOpen) {
        Column({ space: 12 }) {
          Row() {
            this.IconButton(() => $r('sys.symbol.arrow_left'), '关闭预览', () => { this.filePreview = ''; })
            Text('已下载的壁纸').fontSize(18).fontColor(this.foreground()).margin({ left: 12 })
          }.width('100%').padding(12)
          Image(`file://${this.filePreview}`).objectFit(ImageFit.Contain).width('100%').layoutWeight(1)
        }.width('100%').height('100%')
          .padding({ top: this.safeTop, bottom: this.safeBottom, left: this.safeLeft, right: this.safeRight })
          .backgroundColor(this.pageBackground())
      }
    }.width('100%').height('100%').backgroundColor(this.pageBackground())
      .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
        [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      .onAreaChange((_oldArea: Area, area: Area) => { this.viewportWidth = Number(area.width); })
  }
}
