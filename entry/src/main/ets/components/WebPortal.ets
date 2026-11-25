import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DownloadStore } from '../services/DownloadStore';
import { SiteAccount } from '../services/SiteAccount';
import { AccountProfile } from '../models/AccountProfile';
import { OriginalBridge } from '../services/OriginalSource';

const HOME_URL: string = 'https://qishuibizhi.com/';

export class PortalControl implements OriginalBridge {
  onBack: () => boolean = () => false;
  evaluate: (script: string) => Promise<string> = (script: string) => Promise.resolve('');
  currentUrl: () => string = () => '';
  refresh: () => void = () => {};
  dismiss: () => Promise<void> = () => Promise.resolve();
  refreshAccount: (reload?: boolean) => Promise<AccountProfile> = (reload?: boolean) => Promise.resolve(new AccountProfile());
  openAccount: () => void = () => {};
  navigate: (url: string) => void = (url: string) => {};
  downloadSerial: () => number = () => 0;

  back(): boolean {
    return this.onBack();
  }
}

@Component
export struct WebPortal {
  @Prop @Watch('updateUrl') url: string = HOME_URL;
  @Prop accentColor: string = '#0A59F7';
  @Prop dark: boolean = false;
  @Prop @Watch('serviceVisibilityChanged') serviceVisible: boolean = false;
  private accountPollTimer: number = -1;
  private accountPollEpoch: number = 0;
  private accountPollUntil: number = 0;
  control: PortalControl = new PortalControl();
  onClose: () => void = () => {};
  onDownloaded: () => void = () => {};
  onPageLoaded: () => void = () => {};
  onServiceError: () => void = () => {};
  onAccountChanged: (profile: AccountProfile) => void = (profile: AccountProfile) => {};
  private accountGeneration: number = 0;
  private accountTask: Promise<AccountProfile> | undefined = undefined;
  private closing: boolean = false;
  private accountLoading: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();
  private popupController: webview.WebviewController = new webview.WebviewController();
  private popupHandler?: ControllerHandler;
  private downloadDelegate: webview.WebDownloadDelegate = new webview.WebDownloadDelegate();
  private startedDownloadSerial: number = 0;
  private controllerReady: boolean = false;
  private pendingNavigation: string = '';
  @State private popupOpen: boolean = false;
  @State private pageError: boolean = false;
  @State private progress: number = 0;
  @State private downloadStatus: string = '';

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_) {}
  }

  aboutToAppear(): void {
    this.control.onBack = () => this.back();
    this.control.downloadSerial = () => this.startedDownloadSerial;
    this.control.dismiss = () => this.dismiss();
    this.control.refreshAccount = (reload?: boolean) => reload ? this.reloadAccount() : this.refreshAccount();
    this.control.openAccount = () => {
      this.control.navigate(SiteAccount.LOGIN_URL);
    };
    this.control.evaluate = (script: string): Promise<string> => {
      if (!this.controllerReady) {
        return Promise.resolve('');
      }
      return this.controller.runJavaScript(script);
    };
    this.control.currentUrl = (): string => {
      if (!this.controllerReady) {
        return '';
      }
      try {
        return this.controller.getUrl();
      } catch (_) {
        return '';
      }
    };
    this.control.refresh = (): void => {
      if (this.controllerReady) {
        try {
          this.reloadAccount();
        } catch (_) {
          this.pageError = true;
          this.progress = 100;
        }
      }
    };
    this.control.navigate = (url: string): void => { this.requestNavigation(url); };
    this.downloadDelegate.onBeforeDownload((item: webview.WebDownloadItem) => {
      try {
        item.start(`${DownloadStore.createPath(this.context(), item.getSuggestedFileName())}.part`);
        this.startedDownloadSerial++;
        console.info('[QishuiDiag] download.delegate.started');
        this.downloadStatus = '正在下载壁纸…';
        this.toast('开始下载，完成后可在下载页查看');
      } catch (_) {
        try {
          item.cancel();
        } catch (_) {}
        this.downloadStatus = '下载未能开始，请重试';
        this.toast(this.downloadStatus);
      }
    });
    this.downloadDelegate.onDownloadUpdated((item: webview.WebDownloadItem) => {
      const total = item.getTotalBytes();
      const percent = total > 0 ? Math.min(100, Math.floor(item.getReceivedBytes() * 100 / total)) : 0;
      this.downloadStatus = total > 0 ? `正在下载 ${percent}%` : '正在下载壁纸…';
    });
    this.downloadDelegate.onDownloadFinish((item: webview.WebDownloadItem) => {
      try {
        const temporaryPath = item.getFullPath();
        if (!temporaryPath.startsWith(`${DownloadStore.directory(this.context())}/`) ||
          !temporaryPath.endsWith('.part')) {
          throw new Error('Unexpected download destination');
        }
        fs.renameSync(temporaryPath, temporaryPath.slice(0, -5));
      } catch (_) {
        this.downloadStatus = '下载文件整理失败，请重新下载';
        this.toast(this.downloadStatus);
        return;
      }
      this.downloadStatus = '下载完成，可在下载页导出到文件';
      this.toast('壁纸已下载');
      this.onDownloaded();
    });
    this.downloadDelegate.onDownloadFailed((item: webview.WebDownloadItem) => {
      console.warn(`[QishuiDiag] download.delegate.failed code=${item.getLastErrorCode()}`);
      this.downloadStatus = '下载失败，请在网站中重新下载';
      this.toast(this.downloadStatus);
    });
    this.serviceVisibilityChanged();
  }

  aboutToDisappear(): void {
    this.stopAccountObservation();
    this.control.onBack = () => false;
    this.control.downloadSerial = () => 0;
    this.control.dismiss = () => Promise.resolve();
    this.control.evaluate = (script: string): Promise<string> => Promise.resolve('');
    this.control.currentUrl = () => '';
    this.control.refresh = () => {};
    this.control.navigate = (url: string) => {};
    this.control.openAccount = () => {};
    this.control.refreshAccount = () => Promise.resolve(new AccountProfile());
    this.invalidateAccount();
    this.controllerReady = false;
    this.pendingNavigation = '';
    this.popupHandler = undefined;
  }

  private allowedUrl(value: string): boolean {
    return /^https:\/\//i.test(value) || value === 'about:blank' || /^blob:https:\/\//i.test(value);
  }

  private initialUrl(): string {
    return this.allowedUrl(this.url) ? this.url : HOME_URL;
  }

  private updateUrl(): void {
    if (!this.allowedUrl(this.url)) {
      this.toast('暂不支持打开此类型链接');
      return;
    }
    this.requestNavigation(this.url);
  }

  private requestNavigation(url: string): void {
    if (!this.allowedUrl(url)) { return; }
    if (!this.controllerReady) {
      this.pendingNavigation = url;
      return;
    }
    this.pendingNavigation = '';
    this.clearPopup();
    this.invalidateAccount();
    this.accountLoading = true;
    this.pageError = false;
    this.progress = 0;
    try {
      this.controller.loadUrl(url);
    } catch (_) {
      this.pageError = true;
      this.progress = 100;
    }
  }

  private attachController(controller: webview.WebviewController, isPopup: boolean): void {
    controller.setDownloadDelegate(this.downloadDelegate);
    if (isPopup) {
      this.popupHandler?.setWebController(controller);
      return;
    }
    this.controllerReady = true;
    if (this.pendingNavigation) { this.requestNavigation(this.pendingNavigation); }
  }

  private activeController(): webview.WebviewController {
    return this.popupOpen ? this.popupController : this.controller;
  }

  private stopAccountObservation(): void {
    this.accountPollEpoch++;
    if (this.accountPollTimer !== -1) { clearTimeout(this.accountPollTimer); }
    this.accountPollTimer = -1;
  }

  private serviceVisibilityChanged(): void {
    this.stopAccountObservation();
    this.invalidateAccount();
    if (!this.serviceVisible || this.closing) { return; }
    this.accountPollUntil = Date.now() + 120000;
    this.scheduleAccountObservation(this.accountPollEpoch);
  }

  private scheduleAccountObservation(epoch: number): void {
    if (!this.serviceVisible || this.closing || epoch !== this.accountPollEpoch ||
      Date.now() >= this.accountPollUntil) { return; }
    this.accountPollTimer = setTimeout(async () => {
      this.accountPollTimer = -1;
      if (!this.serviceVisible || this.closing || epoch !== this.accountPollEpoch ||
        Date.now() >= this.accountPollUntil) { return; }
      if (this.controllerReady && !this.accountLoading) { await this.refreshAccount(); }
      if (epoch === this.accountPollEpoch) { this.scheduleAccountObservation(epoch); }
    }, 2000);
  }

  private openPopup(handler: ControllerHandler, isPopup: boolean): void {
    if (isPopup || this.popupOpen || this.popupHandler) {
      handler.setWebController(null);
      return;
    }
    this.popupController = new webview.WebviewController();
    this.popupHandler = handler;
    this.pageError = false;
    this.progress = 0;
    this.popupOpen = true;
    this.invalidateAccount();
  }

  private historyChanged(isPopup: boolean): void {
    if (!this.serviceVisible || this.closing || isPopup !== this.popupOpen) { return; }
    // A same-document navigation does not fire pageEnd. Discard reads started
    // before the route change, then observe late React account hydration too.
    this.serviceVisibilityChanged();
  }

  private invalidateAccount(): void {
    this.accountGeneration++;
    this.accountTask = undefined;
  }

  private async readAccount(controller: webview.WebviewController): Promise<AccountProfile> {
    try {
      if (!SiteAccount.isTrustedUrl(controller.getUrl())) { return new AccountProfile(); }
      return await new Promise<AccountProfile>((resolve) => {
        const timer = setTimeout(() => {
          console.warn('[QishuiDiag] account.read.timeout');
          resolve(new AccountProfile());
        }, 500);
        controller.runJavaScript(SiteAccount.buildAccountScript()).then((raw: string) => {
          clearTimeout(timer);
          const profile = SiteAccount.normalize(raw);
          console.info(`[QishuiDiag] account.read status=${profile.status} type=${typeof raw}`);
          resolve(profile);
        }).catch(() => {
          clearTimeout(timer);
          console.warn('[QishuiDiag] account.read.rejected');
          resolve(new AccountProfile());
        });
      });
    } catch (_) { return new AccountProfile(); }
  }

  private async persistSession(): Promise<void> {
    await new Promise<void>((resolve) => {
      const timer = setTimeout(resolve, 500);
      try {
        webview.WebCookieManager.saveCookieAsync().then(() => {
          clearTimeout(timer);
          resolve();
        }).catch(() => { clearTimeout(timer); resolve(); });
      } catch (_) { clearTimeout(timer); resolve(); }
    });
  }

  private async dismiss(): Promise<void> {
    // Home must await this before replacing the login document with the catalog.
    await this.refreshAccount();
    await this.persistSession();
    await this.closePopup();
  }

  private async reloadAccount(): Promise<AccountProfile> {
    if (!this.controllerReady) { return new AccountProfile(); }
    const controller = this.activeController();
    this.invalidateAccount();
    this.accountLoading = true;
    try { controller.refresh(); } catch (_) {
      this.accountLoading = false;
      this.pageError = true;
      this.progress = 100;
      return new AccountProfile();
    }
    // Do not inspect the previous guest DOM between refresh() and pageBegin.
    // Navigation end starts its own check with the current generation.
    for (let attempt = 0; attempt < 60 && this.accountLoading; attempt++) {
      await new Promise<void>((resolve) => { setTimeout(resolve, 100); });
      if (!this.controllerReady || controller !== this.activeController()) { return new AccountProfile(); }
    }
    if (this.accountLoading) { return new AccountProfile(); }
    return this.refreshAccount();
  }

  private refreshAccount(): Promise<AccountProfile> {
    if (this.accountTask) { return this.accountTask; }
    const generation = this.accountGeneration;
    const controller = this.activeController();
    const task = this.checkAccount(controller, generation);
    this.accountTask = task;
    task.then(() => {
      if (generation === this.accountGeneration) { this.accountTask = undefined; }
    });
    return task;
  }

  private async checkAccount(controller: webview.WebviewController, generation: number): Promise<AccountProfile> {
    let profile = new AccountProfile();
    // pageEnd precedes client hydration on this site. Retry explicit guest and
    // unknown states as well; absence of the login link never proves login.
    for (let attempt = 0; attempt < 4; attempt++) {
      if (!this.controllerReady || generation !== this.accountGeneration || this.accountLoading) {
        return new AccountProfile();
      }
      profile = await this.readAccount(controller);
      if (generation !== this.accountGeneration) { return new AccountProfile(); }
      if (profile.status === 'signedIn') { break; }
      if (attempt < 3) { await new Promise<void>((resolve) => { setTimeout(resolve, 250); }); }
    }
    if (generation === this.accountGeneration) { this.onAccountChanged(profile); }
    return profile;
  }

  private clearPopup(): void {
    this.popupOpen = false;
    this.popupHandler = undefined;
    this.pageError = false;
    this.progress = 100;
  }

  private async closePopup(): Promise<void> {
    if (!this.popupOpen) { return; }
    const controller = this.popupController;
    // Read the active window before removing it, then rehydrate the main header
    // with the same ArkWeb session rather than retaining its old guest DOM.
    await this.refreshAccount();
    if (!this.popupOpen || this.popupController !== controller) { return; }
    await this.persistSession();
    if (!this.popupOpen || this.popupController !== controller) { return; }
    this.clearPopup();
    // The main document can still contain its pre-login guest header. Wait for
    // the actual reload before accepting any negative account evidence.
    await this.reloadAccount();
  }

  private async finish(): Promise<void> {
    if (this.closing) { return; }
    this.closing = true;
    try {
      // Keep the active login window until dismiss has read it, persisted the
      // session and reloaded the main document. Home may then dismiss again.
      await this.dismiss();
      this.onClose();
    } finally { this.closing = false; }
  }

  private back(): boolean {
    if (this.popupOpen) {
      try {
        if (this.popupController.accessBackward()) {
          this.popupController.backward();
          return true;
        }
      } catch (_) {}
      this.closePopup();
      return true;
    }
    try {
      if (this.controllerReady && this.controller.accessBackward()) {
        this.controller.backward();
        return true;
      }
    } catch (_) {}
    return false;
  }

  private retry(): void {
    this.pageError = false;
    this.progress = 0;
    this.reloadAccount();
  }

  private accentInk(): string {
    const hex = this.accentColor.slice(1);
    const rgb: number[] = [parseInt(hex.slice(0, 2), 16), parseInt(hex.slice(2, 4), 16), parseInt(hex.slice(4, 6), 16)];
    const linear = rgb.map((value: number) => value / 255 <= 0.04045 ? value / 3294.6 : Math.pow((value / 255 + 0.055) / 1.055, 2.4));
    return linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722 > 0.179 ? '#000000' : '#FFFFFF';
  }

  private textColor(): string {
    return this.dark ? '#E7EDF4' : '#152B38';
  }

  private surfaceColor(): string {
    return this.dark ? '#19212B' : '#FFFFFF';
  }

  @Builder
  private Browser(controller: webview.WebviewController, isPopup: boolean) {
    Web({ src: isPopup ? '' : this.initialUrl(), controller: controller })
      .width('100%')
      .height('100%')
      .javaScriptAccess(true)
      .domStorageAccess(true)
      .databaseAccess(true)
      .fileAccess(false)
      .mixedMode(MixedMode.None)
      .zoomAccess(false)
      .darkMode(this.dark ? WebDarkMode.On : WebDarkMode.Off)
      .forceDarkAccess(this.dark)
      .multiWindowAccess(!isPopup)
      .allowWindowOpenMethod(false)
      .onControllerAttached(() => { this.attachController(controller, isPopup); })
      .onRefreshAccessedHistory(() => { this.historyChanged(isPopup); })
      .onWindowNew((event) => {
        if (event) { this.openPopup(event.handler, isPopup); }
      })
      .onWindowExit(() => {
        if (isPopup) {
          this.closePopup();
        }
      })
      .onLoadIntercept((event) => {
        if (event && !this.allowedUrl(event.data.getRequestUrl())) {
          this.toast('暂不支持打开此类型链接');
          return true;
        }
        return false;
      })
      .onPageBegin(() => {
        if (isPopup === this.popupOpen) {
          this.invalidateAccount();
          this.accountLoading = true;
          this.progress = 0;
          this.pageError = false;
        }
      })
      .onPageEnd(() => {
        if (!isPopup) {
          this.onPageLoaded();
        }
        if (isPopup === this.popupOpen) {
          this.accountLoading = false;
          this.refreshAccount();
          this.persistSession();
        }
      })
      .onProgressChange((event) => {
        if (event && isPopup === this.popupOpen) {
          this.progress = event.newProgress;
        }
      })
      .onErrorReceive((event) => {
        if (event?.request.isMainFrame() && !isPopup) { this.onServiceError(); }
        if (event?.request.isMainFrame() && isPopup === this.popupOpen) {
          this.pageError = true;
          this.progress = 100;
        }
      })
      .onHttpErrorReceive((event) => {
        if (event?.request.isMainFrame() && event.response.getResponseCode() >= 400 && !isPopup) { this.onServiceError(); }
        if (event?.request.isMainFrame() && event.response.getResponseCode() >= 400 &&
          isPopup === this.popupOpen) {
          this.pageError = true;
          this.progress = 100;
        }
      })
      .onSslErrorEventReceive((event) => {
        event?.handler.handleCancel();
        if (!isPopup) { this.onServiceError(); }
        if (isPopup === this.popupOpen) {
          this.pageError = true;
          this.progress = 100;
        }
      })
      .onRenderExited(() => {
        if (!isPopup) { this.onServiceError(); }
        if (isPopup === this.popupOpen) {
          this.pageError = true;
          this.progress = 100;
        }
      })
  }

  build() {
    Column({ space: 0 }) {
      Row({ space: 12 }) {
        Button('返回', { type: ButtonType.Normal })
          .fontSize(14).fontColor(this.textColor()).backgroundColor(Color.Transparent)
          .height(40).borderRadius(10)
          .onClick(() => {
            if (!this.back()) {
              this.finish();
            }
          })
        Column({ space: 2 }) {
          Text('网站服务').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.textColor())
          Text(this.popupOpen ? '登录或网站子窗口' : 'qishuibizhi.com')
            .fontSize(11).fontColor(this.dark ? '#A4B0BE' : '#657786')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button('完成', { type: ButtonType.Normal })
          .fontSize(14).fontColor(this.textColor()).backgroundColor(Color.Transparent)
          .height(40).borderRadius(10).onClick(() => { this.finish(); })
      }.width('100%').padding({ left: 8, right: 8, top: 6, bottom: 4 })
      Row({ space: 8 }) {
        if (this.popupOpen) {
          Button('关闭子窗口', { type: ButtonType.Normal })
            .fontSize(12).fontColor(this.textColor()).backgroundColor(Color.Transparent)
            .height(32).onClick(() => this.closePopup())
        }
        Text(this.downloadStatus.length > 0 ? this.downloadStatus : '账号与下载由网站提供')
          .fontSize(11).fontColor(this.dark ? '#A4B0BE' : '#657786')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Button('刷新', { type: ButtonType.Normal })
          .fontSize(12).fontColor(this.textColor()).backgroundColor(Color.Transparent)
          .height(32).onClick(() => this.retry())
      }.width('100%').padding({ left: 16, right: 12, bottom: 4 })
      Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
        .color(this.accentColor).backgroundColor(this.dark ? '#303D4B' : '#E6EEF1')
        .width('100%').height(2).visibility(this.progress < 100 ? Visibility.Visible : Visibility.Hidden)
      Stack({ alignContent: Alignment.Center }) {
        this.Browser(this.controller, false)
        if (this.popupOpen) {
          this.Browser(this.popupController, true)
        }
        if (this.pageError) {
          Column({ space: 16 }) {
            Text('页面暂时无法加载').fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.textColor())
            Text('请检查网络后重试，或返回继续浏览。')
              .fontSize(13).fontColor(this.dark ? '#A4B0BE' : '#657786').textAlign(TextAlign.Center)
            Button('重新加载').backgroundColor(this.accentColor).fontColor(this.accentInk())
              .onClick(() => this.retry())
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
            .padding(24).backgroundColor(this.surfaceColor())
        }
      }.width('100%').layoutWeight(1).clip(true)
    }.width('100%').height('100%').backgroundColor(this.surfaceColor())
  }
}
