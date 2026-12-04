import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DownloadStore } from '../services/DownloadStore';
import { SiteAccount } from '../services/SiteAccount';
import { AccountProfile } from '../models/AccountProfile';
import { OriginalBridge, OriginalDownloadSnapshot, DownloadTaskRef } from '../services/OriginalSource';

class PortalDownload {
  snapshot: OriginalDownloadSnapshot = new OriginalDownloadSnapshot();
  temporaryPath: string = '';
  finalPath: string = '';
  renamedPath: string = '';
}

// Delegate tasks registered in this session, guid -> attempt, newest last. Kept
// independently of the visible snapshot so authorization can bind to an exact
// GUID without borrowing a concurrent download.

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
  downloadSnapshot: () => OriginalDownloadSnapshot = () => new OriginalDownloadSnapshot();
  downloadGuid: () => string = () => '';
  downloadTask: (baselineAttempt: number) => DownloadTaskRef = (baselineAttempt: number) => new DownloadTaskRef();

  back(): boolean {
    return this.onBack();
  }
}

@Component
export struct WebPortal {
  @Prop @Watch('updateUrl') url: string = HOME_URL;
  @Prop accentColor: string = '#FF2442';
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
  private downloadAttempt: number = 0;
  private downloads: Map<string, PortalDownload> = new Map<string, PortalDownload>();
  private latestDownload: OriginalDownloadSnapshot = new OriginalDownloadSnapshot();
  private controllerReady: boolean = false;
  private pendingNavigation: string = '';
  @State private popupOpen: boolean = false;
  @State private pageError: boolean = false;
  @State private progress: number = 0;
  @State private downloadStatus: string = '';

  private tasks: Map<string, number> = new Map<string, number>();

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_) {}
  }

  aboutToAppear(): void {
    this.tasks = new Map<string, number>();
    this.control.onBack = () => this.back();
    this.control.downloadSerial = () => this.startedDownloadSerial;
    this.control.downloadSnapshot = () => this.copyDownload(this.latestDownload);
    this.control.downloadGuid = () => {
      let latest: string = '';
      let latestAttempt: number = -1;
      this.tasks.forEach((attempt: number, guid: string) => {
        if (attempt >= latestAttempt) { latest = guid; latestAttempt = attempt; }
      });
      return latest;
    };
    this.control.downloadTask = (baselineAttempt: number): DownloadTaskRef => {
      const task = new DownloadTaskRef();
      this.tasks.forEach((attempt: number, guid: string) => {
        if (attempt > baselineAttempt) { task.guid = guid; task.attempt = attempt; }
      });
      return task;
    };
    this.control.dismiss = () => this.closing ? Promise.resolve() : this.dismiss();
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
      const download = new PortalDownload();
      download.snapshot.attempt = ++this.downloadAttempt;
      download.snapshot.serial = this.startedDownloadSerial;
      try { download.snapshot.guid = item.getGuid(); } catch (_) { download.snapshot.guid = ''; }
      this.latestDownload = download.snapshot;
      // Record the GUID before any start so a completion for this exact task can
      // be bound to the click that created it, regardless of arrival order.
      if (download.snapshot.guid.length > 0) {
        this.tasks.set(download.snapshot.guid, download.snapshot.attempt);
        if (this.tasks.size > 32) {
          // Drop only the oldest entry; older GUIDs are never needed again.
          let trimmed: boolean = false;
          this.tasks.forEach((_attempt: number, guid: string) => {
            if (!trimmed) { this.tasks.delete(guid); trimmed = true; }
          });
        }
      }
      try {
        this.downloads.set(item.getGuid(), download);
        const destination = DownloadStore.createPath(this.context(), item.getSuggestedFileName());
        const separator = destination.lastIndexOf('/');
        const finalPath = `${destination.slice(0, separator + 1)}${download.snapshot.attempt}${destination.slice(separator + 1)}`;
        const stamp = destination.slice(separator + 1).split('_', 1)[0];
        const temporaryPath = `${destination.slice(0, separator + 1)}.web-${download.snapshot.attempt}-${stamp}.part`;
        if (fs.accessSync(temporaryPath) || fs.accessSync(finalPath)) { throw new Error('Destination exists'); }
        // Record ownership before start: a throwing start may still create this file.
        download.temporaryPath = temporaryPath;
        download.finalPath = finalPath;
        item.start(temporaryPath);
        download.snapshot.serial = ++this.startedDownloadSerial;
        download.snapshot.state = 'downloading';
        console.info('[QishuiDiag] download.delegate.started');
        this.downloadStatus = '正在下载壁纸…';
        this.toast('开始下载，完成后可在下载页查看');
      } catch (_) {
        console.warn('[QishuiDiag] download.delegate.startFailed');
        try { item.cancel(); } catch (_) {}
        this.failDownload(download, '下载未能开始，请打开官网处理');
        try { this.downloads.delete(item.getGuid()); } catch (_) {}
      }
    });
    this.downloadDelegate.onDownloadUpdated((item: webview.WebDownloadItem) => {
      const download = this.downloads.get(item.getGuid());
      if (!download || download.snapshot.state !== 'downloading') { return; }
      this.updateDownloadBytes(download, item);
      this.downloadStatus = download.snapshot.total > 0 ? `正在下载 ${download.snapshot.percent}%` : '正在下载壁纸…';
    });
    this.downloadDelegate.onDownloadFinish((item: webview.WebDownloadItem) => {
      const download = this.downloads.get(item.getGuid());
      if (!download || download.snapshot.state !== 'downloading') { return; }
      try {
        const temporaryPath = item.getFullPath();
        if (!download.temporaryPath || temporaryPath !== download.temporaryPath) {
          throw new Error('Unexpected download destination');
        }
        const stat = fs.lstatSync(temporaryPath);
        const finalPath = download.finalPath;
        if (!finalPath || !stat.isFile() || stat.isSymbolicLink() || stat.size <= 0 || fs.accessSync(finalPath)) {
          throw new Error('Invalid download file');
        }
        fs.renameSync(temporaryPath, finalPath);
        // Ownership transfers only after a successful rename of our verified
        // ordinary file into a destination confirmed absent above.
        download.renamedPath = finalPath;
        const completed = fs.lstatSync(finalPath);
        if (!completed.isFile() || completed.isSymbolicLink() || completed.size !== stat.size) {
          throw new Error('Download verification failed');
        }
        download.snapshot.received = completed.size;
        download.snapshot.total = completed.size;
        download.snapshot.percent = 100;
        download.snapshot.path = finalPath;
        download.snapshot.state = 'completed';
        download.temporaryPath = '';
        download.finalPath = '';
        download.renamedPath = '';
      } catch (_) {
        console.warn('[QishuiDiag] download.delegate.publishFailed');
        this.failDownload(download, '下载文件整理失败，请打开官网处理');
        this.downloads.delete(item.getGuid());
        return;
      }
      this.downloads.delete(item.getGuid());
      console.info('[QishuiDiag] download.delegate.completed');
      this.downloadStatus = '下载完成，可在下载页导出到文件';
      this.toast('壁纸已下载');
      this.onDownloaded();
    });
    this.downloadDelegate.onDownloadFailed((item: webview.WebDownloadItem) => {
      const download = this.downloads.get(item.getGuid());
      if (!download || download.snapshot.state === 'completed') { return; }
      console.warn('[QishuiDiag] download.delegate.failed');
      this.failDownload(download, '下载失败，请打开官网处理');
      this.downloads.delete(item.getGuid());
    });
    this.serviceVisibilityChanged();
  }

  private copyDownload(source: OriginalDownloadSnapshot): OriginalDownloadSnapshot {
    const snapshot = new OriginalDownloadSnapshot();
    snapshot.state = source.state;
    snapshot.attempt = source.attempt;
    snapshot.serial = source.serial;
    snapshot.received = source.received;
    snapshot.total = source.total;
    snapshot.percent = source.percent;
    snapshot.failure = source.failure;
    snapshot.path = source.path;
    snapshot.guid = source.guid;
    return snapshot;
  }

  private updateDownloadBytes(download: PortalDownload, item: webview.WebDownloadItem): void {
    try {
      download.snapshot.received = Math.max(0, item.getReceivedBytes());
      download.snapshot.total = Math.max(0, item.getTotalBytes());
      download.snapshot.percent = download.snapshot.total > 0 ?
        Math.min(99, Math.floor(download.snapshot.received * 100 / download.snapshot.total)) : 0;
    } catch (_) {}
  }

  private failDownload(download: PortalDownload, message: string): void {
    download.snapshot.state = 'failed';
    download.snapshot.failure = message;
    download.snapshot.path = '';
    // Never trust the callback's destination for deletion; only our owned path.
    const temporaryPath = download.temporaryPath;
    if (temporaryPath && temporaryPath.endsWith('.part')) {
      try {
        const stat = fs.lstatSync(temporaryPath);
        if (stat.isFile() && !stat.isSymbolicLink()) { fs.unlinkSync(temporaryPath); }
      } catch (_) {}
    }
    // A post-rename stat may itself fail. The successful rename above already
    // proves this exact path came from our checked ordinary .part file, so do
    // not depend on another stat to remove an unverified final file.
    if (download.renamedPath && download.renamedPath === download.finalPath) {
      try { fs.unlinkSync(download.renamedPath); } catch (_) {}
    }
    download.temporaryPath = '';
    download.finalPath = '';
    download.renamedPath = '';
    this.downloadStatus = message;
    this.toast(message);
  }

  aboutToDisappear(): void {
    this.stopAccountObservation();
    this.control.onBack = () => false;
    this.control.downloadSerial = () => 0;
    this.control.downloadSnapshot = () => new OriginalDownloadSnapshot();
    this.control.downloadGuid = () => '';
    this.control.downloadTask = (baselineAttempt: number) => new DownloadTaskRef();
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
    this.stopAccountObservation();
    this.invalidateAccount();
    const controller = this.activeController();
    const generation = this.accountGeneration;
    await this.checkAccount(controller, generation);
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
