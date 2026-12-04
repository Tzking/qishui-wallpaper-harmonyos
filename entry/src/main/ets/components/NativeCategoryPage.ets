import { OriginalBridge } from '../services/OriginalSource';
import { SiteDiscovery } from '../services/SiteDiscovery';
import { SiteCatalog } from '../services/SiteCatalog';
import { Wallpaper } from '../models/Wallpaper';
import { toWallpaper } from '../models/PreviewSequence';
import { DiscoveryControl, DiscoveryGroup, DiscoveryItem, DiscoverySnapshot } from '../models/SiteDiscoveryData';
import { PublicThumbnail } from './PublicThumbnail';
import { solidAccent, solidAccentInk } from '../models/BrowseHeader';
import { CategoryCatalog } from '../models/CategoryCatalog';

// Retain the visitor's last category route when the navigation shell remounts pages.
let categorySessionRoute: string = SiteDiscovery.OVERVIEW_URL;
// Seed from the packaged catalog so the entry renders its four groups before any
// network response; a live snapshot (if reachable) replaces this in the background.
let categorySessionSnapshot: DiscoverySnapshot = CategoryCatalog.overview();
let categorySessionItems: DiscoveryItem[] = [];
let categorySessionResultUrl: string = '';
let categorySessionOffset: number = 0;

interface DiscoveryBridge extends OriginalBridge {
  readonly currentUrl?: () => string;
}

class EmptyDiscoveryBridge implements DiscoveryBridge {
  evaluate(script: string): Promise<string> { return Promise.resolve(''); }
  navigate(url: string): void {}
}

@Component
export struct NativeCategoryPage {
  bridge: DiscoveryBridge = new EmptyDiscoveryBridge();
  @Prop @Watch('activationChanged') active: boolean = false;
  @Prop @Watch('resumeChanged') blocked: boolean = false;
  @Prop @Watch('resumeChanged') resumeKey: number = 0;
  @Prop @Watch('scrollTopChanged') scrollTopKey: number = 0;
  @Prop accentColor: string = '#FF2442';
  @Prop dark: boolean = false;
  @Prop bottomInset: number = 0;
  onSelectWallpaper: (item: Wallpaper, list: Wallpaper[]) => void = (item: Wallpaper, list: Wallpaper[]) => {};
  onSelectVideo: (item: DiscoveryItem) => void = (item: DiscoveryItem) => {};
  onOpenOfficial: (url: string) => void = (url: string) => {};
  onSearch: () => void = () => {};
  @State private snapshot: DiscoverySnapshot = categorySessionSnapshot;
  @State private items: DiscoveryItem[] = categorySessionItems;
  @State private loading: boolean = !categorySessionSnapshot.ready;
  @State private working: boolean = false;
  @State private error: string = '';
  @State private notice: string = '';
  private timer: number = -1;
  private alive: boolean = false;
  private collecting: boolean = false;
  private epoch: number = 0;
  private route: string = categorySessionRoute;
  @State private batchDownloadPending: boolean = false;
  private batchBaseline: number = 0;
  private batchBaselineAttempt: number = 0;
  private batchLastSerial: number = 0;
  private batchQuietUntil: number = 0;
  private batchDeadline: number = 0;
  private batchStartDeadline: number = 0;
  private previousSignature: string = '';
  private sameSamples: number = 0;
  private actionUntil: number = 0;
  private loadDeadline: number = 0;
  private resultUrl: string = categorySessionResultUrl;
  private appliedSignature: string = '';
  private restoreScroll: boolean = true;
  private readonly scroller: Scroller = new Scroller();
  private readonly overviewScroller: Scroller = new Scroller();

  private categoryScroller(): Scroller {
    return this.snapshot.mode === 'overview' ? this.overviewScroller : this.scroller;
  }

  private scrollTopChanged(): void {
    if (!this.active) { return; }
    categorySessionOffset = 0;
    this.categoryScroller().scrollTo({ xOffset: 0, yOffset: 0 });
  }

  private restoreCategoryScroll(): void {
    if (!this.restoreScroll) { return; }
    this.restoreScroll = false;
    this.categoryScroller().scrollTo({ xOffset: 0, yOffset: categorySessionOffset });
  }

  // Previews keep the source image's aspect ratio (clamped) so both portrait and
  // landscape cards render proportional; the card clips to its own image bounds.
  private previewRatio(item: DiscoveryItem): number {
    if (!(item.width > 0) || !(item.height > 0)) { return 0.8; }
    return Math.max(0.5, Math.min(2.4, item.width / item.height));
  }

  aboutToAppear(): void { this.alive = true; this.activationChanged(); }
  aboutToDisappear(): void {
    categorySessionRoute = this.route;
    categorySessionSnapshot = this.snapshot;
    categorySessionItems = this.items.slice(0, 2000);
    categorySessionResultUrl = this.resultUrl;
    try { categorySessionOffset = this.categoryScroller().currentOffset().yOffset; } catch (_) {}
    this.alive = false;
    this.stop();
  }

  private stop(): void {
    this.epoch++;
    if (this.timer >= 0) { clearInterval(this.timer); this.timer = -1; }
  }

  private resumeChanged(): void {
    if (this.blocked) { try { categorySessionOffset = this.categoryScroller().currentOffset().yOffset; } catch (_) {} }
    if (!this.alive || !this.active || this.blocked || this.batchDownloadPending) { return; }
    this.activationChanged();
  }

  private activationChanged(): void {
    this.stop();
    if (!this.alive || !this.active || this.blocked) { return; }
    this.loading = !this.snapshot.ready;
    this.restoreScroll = true;
    this.loadDeadline = Date.now() + 30000;
    this.previousSignature = '';
    this.sameSamples = 0;
    const current = this.bridge.currentUrl ? this.bridge.currentUrl().split('#')[0] : '';
    if (current !== this.route.split('#')[0]) { this.bridge.navigate(this.route); }
    else { this.bridge.evaluate(SiteCatalog.closeCardScript()).catch(() => {}); }
    this.appliedSignature = '';
    this.timer = setInterval(() => { this.collect(); }, 650);
  }

  private foreground(): string { return this.dark ? '#F4F5F7' : '#18212D'; }
  private secondary(): string { return this.dark ? '#A9B2C0' : '#697585'; }
  private surface(): string { return this.dark ? '#242A35' : '#F0F2F5'; }

  private observeBatchDownload(): void {
    if (!this.batchDownloadPending) { return; }
    const status = this.bridge.downloadSnapshot ? this.bridge.downloadSnapshot() : undefined;
    if (status && (status.serial > this.batchBaseline || status.attempt > this.batchBaselineAttempt)) {
      if (status.state === 'downloading') {
        this.notice = status.total > 0 ? `官网当前文件下载 ${status.percent}%` : '官网当前文件下载中…';
        this.batchQuietUntil = 0;
      } else if (status.state === 'failed') {
        this.batchDownloadPending = false;
        this.notice = status.failure || '下载失败，请到官网处理';
      } else if (status.state === 'completed') {
        if (this.batchLastSerial !== status.serial || !this.batchQuietUntil) {
          this.batchLastSerial = status.serial;
          this.batchQuietUntil = Date.now() + 4000;
        }
        this.notice = '官网已保存文件，可在下载页查看；正在等待后续任务';
        if (Date.now() > this.batchQuietUntil) {
          this.batchDownloadPending = false;
          this.notice = '官网已保存文件，可在下载页查看；批量任务详情请在官网确认';
        }
      }
    }
    if (this.batchDownloadPending && (Date.now() > this.batchDeadline || ((!status || status.attempt <= this.batchBaselineAttempt) && Date.now() > this.batchStartDeadline))) {
      this.batchDownloadPending = false;
      this.notice = '官网尚未开始保存，请打开官网查看登录、额度或授权提示';
    }
  }

  private async collect(): Promise<void> {
    this.observeBatchDownload();
    if (!this.alive || !this.active || this.blocked || this.working || this.collecting) { return; }
    this.collecting = true;
    const epoch = this.epoch;
    try {
      const next = SiteDiscovery.parse(await this.bridge.evaluate(SiteDiscovery.extractionScript()));
      if (!this.alive || !this.active || this.blocked || epoch !== this.epoch) { return; }
      if (!next.ready || Date.now() < this.actionUntil) {
        if (this.loading && Date.now() > this.loadDeadline) { this.loading = false; this.error = '分类暂未加载完成，请重试'; }
        return;
      }
      this.sameSamples = next.signature === this.previousSignature ? this.sameSamples + 1 : 1;
      this.previousSignature = next.signature;
      if (this.sameSamples < 2) { return; }
      if (this.appliedSignature === next.signature) { return; }
      this.appliedSignature = next.signature;
      const scrollerWasMounted = !this.loading && this.snapshot.mode === next.mode &&
        (next.mode === 'overview' || this.items.length > 0);
      if (next.mode === 'results') {
        // A changed channel/tag URL replaces results; pagination on the same URL
        // appends in visitor order and updates selection/favorite state in place.
        if (this.resultUrl !== next.url) { this.items = []; this.resultUrl = next.url; }
        const merged: DiscoveryItem[] = [];
        for (const item of this.items) {
          const current = next.items.find((value: DiscoveryItem) => value.thumbnail === item.thumbnail);
          merged.push(current || item);
        }
        for (const item of next.items) {
          if (!merged.some((value: DiscoveryItem) => value.thumbnail === item.thumbnail)) { merged.push(item); }
        }
        this.items = merged.slice(0, 2000);
      }
      this.snapshot = next;
      this.route = next.url;
      categorySessionRoute = next.url;
      this.loading = false;
      this.error = '';
      if (next.notice) { this.notice = next.notice; }
      if (scrollerWasMounted) { this.restoreCategoryScroll(); }
    } catch (_) {
      if (epoch === this.epoch && this.loading && Date.now() > this.loadDeadline) { this.loading = false; this.error = '读取分类失败，请重试'; }
    } finally { this.collecting = false; }
  }

  private navigate(url: string): void {
    if (this.blocked || this.working || this.batchDownloadPending) { return; }
    this.epoch++;
    this.route = url;
    categorySessionRoute = url;
    categorySessionOffset = 0;
    this.restoreScroll = false;
    this.appliedSignature = '';
    this.loading = true;
    this.error = '';
    this.notice = '';
    this.previousSignature = '';
    this.sameSamples = 0;
    this.loadDeadline = Date.now() + 30000;
    this.actionUntil = Date.now() + 800;
    this.items = [];
    this.resultUrl = '';
    this.bridge.navigate(url);
    this.categoryScroller().scrollTo({ xOffset: 0, yOffset: 0 });
  }

  // Remote DOM snapshots omit `route` (JSON objects, not class instances), so
  // only the bundled catalog supplies an immediate navigation target.
  private bundledRoute(control: DiscoveryControl): string {
    return typeof control.route === 'string' ? control.route : '';
  }

  private async choose(control: DiscoveryControl): Promise<void> {
    if (this.blocked || this.working || this.batchDownloadPending) { return; }
    // Bundled catalog cards and "查看全部" already carry their official route, so
    // they open results immediately even before any live DOM is available.
    const bundled = this.bundledRoute(control);
    if (bundled.length > 0) {
      this.navigate(bundled);
      return;
    }
    if (control.disabled || this.loading) { return; }
    this.working = true;
    const download = control.key.startsWith('batch:') && /下载/.test(control.label);
    if (download) {
      this.batchBaseline = this.bridge.downloadSerial ? this.bridge.downloadSerial() : 0;
      this.batchBaselineAttempt = this.bridge.downloadSnapshot ? this.bridge.downloadSnapshot().attempt : 0;
      this.batchLastSerial = this.batchBaseline;
      this.batchQuietUntil = 0;
      this.batchDownloadPending = true;
      this.batchDeadline = Date.now() + 180000;
      this.batchStartDeadline = Date.now() + 15000;
    }
    try {
      const result = SiteDiscovery.parseAction(await this.bridge.evaluate(SiteDiscovery.actionScript(control.key, control.label, this.snapshot.url)));
      if (!result.ok) { this.batchDownloadPending = false; this.notice = '页面已更新，请刷新后重试'; return; }
      if (result.url) {
        this.working = false;
        this.navigate(result.url);
        return;
      }
      this.previousSignature = '';
      this.appliedSignature = '';
      this.sameSamples = 0;
      this.actionUntil = Date.now() + 900;
      this.loadDeadline = Date.now() + 30000;
      if (control.key.startsWith('channel:')) {
        this.loading = true;
        this.items = [];
        this.resultUrl = '';
        categorySessionOffset = 0;
        this.restoreScroll = false;
        this.categoryScroller().scrollTo({ xOffset: 0, yOffset: 0 });
      }
      if (control.key.startsWith('batch:') && /下载/.test(control.label)) {
        this.notice = '已提交官网批量下载；请留意下载进度与官网授权提示';
      }
    } catch (_) { this.notice = '操作暂未完成，请重试'; }
    finally { this.working = false; }
  }

  private batchEntry(): void {
    const control = new DiscoveryControl();
    control.key = 'batch-entry:0';
    control.label = this.snapshot.batch ? '取消' : '下载';
    this.choose(control);
  }

  private async cardAction(item: DiscoveryItem, action: string): Promise<void> {
    if (this.blocked || this.working || this.batchDownloadPending || this.loading) { return; }
    this.working = true;
    try {
      const result = await this.bridge.evaluate(SiteDiscovery.cardActionScript(item.thumbnail, action, this.snapshot.url));
      if (result !== 'true') { this.notice = '此项已不在当前页面，请刷新后重试'; }
      this.previousSignature = '';
    } catch (_) { this.notice = '操作暂未完成，请重试'; }
    finally { this.working = false; }
  }

  private orderedImageItems(): Wallpaper[] {
    const result: Wallpaper[] = [];
    for (const entry of this.items) {
      if (entry.mediaKind === 'image') { result.push(toWallpaper(entry)); }
    }
    return result;
  }

  private openItem(item: DiscoveryItem): void {
    if (this.blocked || this.working || this.batchDownloadPending || this.loading) { return; }
    if (this.snapshot.batch) { this.cardAction(item, 'select'); return; }
    if (item.mediaKind === 'video') { this.onSelectVideo(item); }
    else if (item.mediaKind === 'image') { this.onSelectWallpaper(item, this.orderedImageItems()); }
    else { this.onOpenOfficial(this.snapshot.url); }
  }

  private async loadMore(): Promise<void> {
    if (!this.snapshot.hasMore || this.loading || this.working || this.blocked || this.batchDownloadPending || this.items.length >= 2000) { return; }
    this.working = true;
    try {
      await this.bridge.evaluate(SiteCatalog.loadMoreScript());
      this.previousSignature = '';
      this.actionUntil = Date.now() + 900;
    } catch (_) { this.notice = '加载更多失败，请重试'; }
    finally { this.working = false; }
  }

  @Builder
  private Chip(control: DiscoveryControl) {
    Button(control.label).fontSize(13).height(36).padding({ left: 14, right: 14 }).borderRadius(18)
      .backgroundColor(control.selected ? solidAccent(this.accentColor) : this.surface())
      .fontColor(control.selected ? solidAccentInk(this.accentColor) : this.foreground())
      .enabled(!control.disabled && !this.blocked && !this.working && !this.batchDownloadPending && !this.loading)
      .accessibilityText(control.selected ? `${control.label}，已选中` : control.label)
      .onClick(() => this.choose(control))
  }

  @Builder
  private Group(group: DiscoveryGroup) {
    Column({ space: 12 }) {
      Row() {
        Text(group.label).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.foreground()).layoutWeight(1)
        Button(group.all.label || '查看全部').fontSize(13).height(34).backgroundColor(this.surface()).fontColor(this.foreground())
          .enabled(!this.loading && !this.working && !this.blocked).onClick(() => this.choose(group.all))
      }.width('100%')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
        ForEach(group.cards, (control: DiscoveryControl) => {
          Column({ space: 6 }) {
            Button({ type: ButtonType.Normal }) {
              Stack({ alignContent: Alignment.BottomStart }) {
                Image(CategoryCatalog.cover(group.key, control.key)).width('100%').height('100%').objectFit(ImageFit.Cover)
                  .accessibilityLevel('no')
                Text(control.label).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
                  .padding(10).width('100%').backgroundColor('#B3000000').maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }.width('100%').height('100%')
            }.height(104).width('100%').padding(0).backgroundColor(this.surface()).borderRadius(14).clip(true)
              .enabled(!control.disabled && !this.blocked && !this.working)
              .accessibilityText(control.label).onClick(() => this.choose(control))
          }.width('48%').margin({ bottom: 12 })
        }, (control: DiscoveryControl) => control.key)
      }.width('100%')
    }.width('100%').margin({ bottom: 12 })
  }

  @Builder
  private Card(item: DiscoveryItem) {
    Stack({ alignContent: Alignment.BottomStart }) {
      PublicThumbnail({ url: item.thumbnail, decodeWidth: 600, decodeHeight: 900, onOpen: () => this.openItem(item) })
        .width('100%').height('100%')
      Text(item.title || (item.mediaKind === 'video' ? '视频壁纸' : '壁纸'))
        .fontSize(12).fontColor('#FFFFFF').maxLines(1).width('100%')
        .padding({ left: 10, right: 10, top: 14, bottom: 40 })
        .linearGradient({ angle: 180, colors: [['#00000000', 0.0], ['#99000000', 1.0]] })
        .textOverflow({ overflow: TextOverflow.Ellipsis }).onClick(() => this.openItem(item))
      // Media kind and resolution are separate pills. Each pill sizes to its own
      // intrinsic text width, so a long resolution never shrinks or ellipsizes and
      // never needs a shared background that the video badge could crowd out.
      Row({ space: 6 }) {
        if (item.mediaKind === 'video') {
          Text('▶ 视频').fontSize(10).fontColor('#FFFFFF').maxLines(1)
            .padding({ left: 7, right: 7, top: 4, bottom: 4 })
            .borderRadius(7).backgroundColor('#77000000')
        }
        if (item.width > 0 && item.height > 0) {
          Text(`${item.width} × ${item.height}`).fontSize(10).fontColor('#FFFFFF').maxLines(1)
            .padding({ left: 7, right: 7, top: 4, bottom: 4 })
            .borderRadius(7).backgroundColor('#77000000')
        }
      }.margin(8).alignItems(VerticalAlign.Center).hitTestBehavior(HitTestMode.None)
        .position({ left: 0, bottom: 0 })
      if (this.snapshot.batch) {
        Text(item.selected ? '✓' : '○').fontSize(24).fontColor('#FFFFFF').padding(8)
          .position({ right: 0, top: 0 }).onClick(() => this.cardAction(item, 'select'))
      } else {
        Button({ type: ButtonType.Circle }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph(item.saved ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
              .fontSize(20).fontColor([item.saved ? this.accentColor : '#FFFFFF'])
          }.width('100%').height('100%')
        }.width(44).height(44).backgroundColor('#66000000')
          .accessibilityText(item.saved ? '取消收藏' : '收藏壁纸')
          .position({ right: 8, top: 8 }).onClick(() => this.cardAction(item, 'save'))
      }
    }.width('100%').height('100%').borderRadius(14).clip(true)
  }

  @Builder
  private Footer() {
    Column({ space: 10 }) {
      if (this.items.length >= 2000) {
        Text('本次已载入 2000 项，请切换分类继续浏览').fontSize(12).fontColor(this.secondary())
      } else if (this.snapshot.hasMore) {
        Button(this.working ? '正在加载…' : '加载更多').height(40).fontSize(13).fontColor(this.foreground()).backgroundColor(this.surface())
          .enabled(!this.working && !this.blocked).onClick(() => this.loadMore())
      } else if (this.items.length > 0) {
        Text('已经浏览完当前结果').fontSize(12).fontColor(this.secondary())
      }
    }.width('100%').padding({ top: 16, bottom: 20 + this.bottomInset })
  }

  build() {
    Column({ space: 10 }) {
      if (this.snapshot.mode === 'results') {
        // Results keep a single toolbar row: back to the category entry, the item
        // count, search and the batch-download toggle. Result filtering was removed
        // entirely, so no filter rows, clear action or expand/collapse control remain.
        Row({ space: 8 }) {
          Button('‹ 分类').fontSize(14).height(38).backgroundColor(this.surface()).fontColor(this.foreground())
            .accessibilityText('返回分类')
            .enabled(!this.blocked && !this.working).onClick(() => this.navigate(SiteDiscovery.OVERVIEW_URL))
          Text(`${this.items.length} 项`).fontSize(12).fontColor(this.secondary()).layoutWeight(1)
          Button('搜索').fontSize(13).height(38).backgroundColor(this.surface()).fontColor(this.foreground())
            .accessibilityText('搜索壁纸').onClick(() => this.onSearch())
          Button(this.snapshot.batch ? '取消' : '批量下载').fontSize(13).height(38)
            .backgroundColor(this.surface()).fontColor(this.foreground())
            .accessibilityText(this.snapshot.batch ? '退出批量下载' : '批量下载')
            .enabled(!this.blocked && !this.working && !this.batchDownloadPending && !this.loading)
            .onClick(() => this.batchEntry())
        }.width('100%').height(38)
      } else {
        Row({ space: 8 }) {
          Text('分类').fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.foreground())
          Blank()
          Button('搜索').fontSize(13).height(36).backgroundColor(this.surface()).fontColor(this.foreground()).onClick(() => this.onSearch())
          Button('刷新').fontSize(13).height(36).backgroundColor(this.surface()).fontColor(this.foreground())
            .enabled(!this.blocked && !this.working).onClick(() => this.navigate(this.route))
        }.width('100%')
      }
      if (this.notice || this.error) {
        Row({ space: 8 }) {
          Text(this.error || this.notice).fontSize(12).fontColor(this.secondary()).layoutWeight(1).maxLines(3)
          Button('官网处理').fontSize(12).height(32).backgroundColor(this.surface()).fontColor(this.foreground())
            .onClick(() => this.onOpenOfficial(this.snapshot.url || this.route))
        }.width('100%').padding(10).backgroundColor(this.surface()).borderRadius(12)
      }
      if (this.loading) {
        Column({ space: 12 }) {
          LoadingProgress().width(34).height(34).color(this.accentColor)
          Text('正在加载分类…').fontSize(14).fontColor(this.secondary())
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      } else if (this.snapshot.mode === 'overview') {
        Scroll(this.overviewScroller) {
          Column() {
            ForEach(this.snapshot.groups, (group: DiscoveryGroup) => { this.Group(group) }, (group: DiscoveryGroup) => group.key)
          }.padding({ bottom: 20 + this.bottomInset })
        }.layoutWeight(1).width('100%').scrollBar(BarState.Off).onAppear(() => this.restoreCategoryScroll())
      } else if (this.items.length > 0) {
        WaterFlow({ scroller: this.scroller, footer: this.Footer }) {
          ForEach(this.items, (item: DiscoveryItem) => {
            FlowItem() { this.Card(item) }.width('100%').aspectRatio(this.previewRatio(item))
          }, (item: DiscoveryItem) => item.thumbnail)
        }.columnsTemplate('1fr 1fr').columnsGap(10).rowsGap(14).cachedCount(2).width('100%').layoutWeight(1).scrollBar(BarState.Off)
          .onAppear(() => this.restoreCategoryScroll())
      } else {
        Column({ space: 12 }) {
          Text(this.error ? '分类暂不可用' : '暂无相关内容').fontSize(16).fontColor(this.secondary())
          Button('重新加载').height(38).backgroundColor(solidAccent(this.accentColor)).fontColor(solidAccentInk(this.accentColor))
            .onClick(() => this.navigate(this.route))
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      }
      if (this.snapshot.batch && !this.loading) {
        Row({ space: 8 }) {
          Text(this.snapshot.batchCount || `已选 ${this.items.filter((item: DiscoveryItem) => item.selected).length} 项`).fontSize(12).fontColor(this.foreground()).layoutWeight(1)
          ForEach(this.snapshot.batchActions, (control: DiscoveryControl) => { this.Chip(control) }, (control: DiscoveryControl) => control.key)
        }.width('100%').padding({ top: 10, bottom: 10 + this.bottomInset })
      }
    }.padding({ left: 16, right: 16, top: 12 }).width('100%').height('100%').backgroundColor(Color.Transparent)
  }
}
