import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DownloadStore } from '../services/DownloadStore';

const HOME_URL: string = 'https://qishuibizhi.com/';

export class PortalControl {
  onBack: () => boolean = () => false;
  evaluate: (script: string) => Promise<string> = (script: string) => Promise.resolve('');
  currentUrl: () => string = () => '';
  refresh: () => void = () => {};
  dismiss: () => void = () => {};
  navigate: (url: string) => void = (url: string) => {};

  back(): boolean {
    return this.onBack();
  }
}

@Component
export struct WebPortal {
  @Prop @Watch('updateUrl') url: string = HOME_URL;
  @Prop accentColor: string = '#087F8C';
  @Prop dark: boolean = false;
  control: PortalControl = new PortalControl();
  onClose: () => void = () => {};
  onDownloaded: () => void = () => {};
  onPageLoaded: () => void = () => {};
  onServiceError: () => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  private popupController: webview.WebviewController = new webview.WebviewController();
  private popupHandler?: ControllerHandler;
  private downloadDelegate: webview.WebDownloadDelegate = new webview.WebDownloadDelegate();
  private controllerReady: boolean = false;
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
    this.control.dismiss = () => this.closePopup();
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
          this.controller.refresh();
        } catch (_) {
          this.pageError = true;
          this.progress = 100;
        }
      }
    };
    this.control.navigate = (url: string): void => {
      if (!this.controllerReady || !this.allowedUrl(url)) { return; }
      try {
        this.closePopup();
        this.pageError = false;
        this.progress = 0;
        this.controller.loadUrl(url);
      } catch (_) { this.pageError = true; }
    };
    this.downloadDelegate.onBeforeDownload((item: webview.WebDownloadItem) => {
      try {
        item.start(`${DownloadStore.createPath(this.context(), item.getSuggestedFileName())}.part`);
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
    this.downloadDelegate.onDownloadFailed(() => {
      this.downloadStatus = '下载失败，请在网站中重新下载';
      this.toast(this.downloadStatus);
    });
  }

  aboutToDisappear(): void {
    this.control.onBack = () => false;
    this.control.dismiss = () => {};
    this.control.evaluate = (script: string): Promise<string> => Promise.resolve('');
    this.control.currentUrl = () => '';
    this.control.refresh = () => {};
    this.control.navigate = (url: string) => {};
    this.controllerReady = false;
    this.popupHandler = undefined;
  }

  private allowedUrl(value: string): boolean {
    return /^https:\/\//i.test(value) || value === 'about:blank' || /^blob:https:\/\//i.test(value);
  }

  private initialUrl(): string {
    return this.allowedUrl(this.url) ? this.url : HOME_URL;
  }

  private updateUrl(): void {
    if (!this.controllerReady) {
      return;
    }
    if (!this.allowedUrl(this.url)) {
      this.toast('暂不支持打开此类型链接');
      return;
    }
    if (this.popupOpen) {
      this.closePopup();
    }
    this.pageError = false;
    try {
      this.controller.loadUrl(this.url);
    } catch (_) {
      this.pageError = true;
      this.progress = 100;
    }
  }

  private closePopup(): void {
    this.popupOpen = false;
    this.popupHandler = undefined;
    this.pageError = false;
    this.progress = 100;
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
    try {
      if (this.popupOpen) {
        this.popupController.refresh();
      } else if (this.controllerReady) {
        this.controller.refresh();
      }
    } catch (_) {
      this.pageError = true;
      this.progress = 100;
    }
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
      .onControllerAttached(() => {
        controller.setDownloadDelegate(this.downloadDelegate);
        if (isPopup) {
          this.popupHandler?.setWebController(controller);
        } else {
          this.controllerReady = true;
        }
      })
      .onWindowNew((event) => {
        if (event && !isPopup) {
          this.popupController = new webview.WebviewController();
          this.popupHandler = event.handler;
          this.pageError = false;
          this.progress = 0;
          this.popupOpen = true;
        }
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
          this.progress = 0;
          this.pageError = false;
        }
      })
      .onPageEnd(() => {
        if (!isPopup) {
          this.onPageLoaded();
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
              this.onClose();
            }
          })
        Column({ space: 2 }) {
          Text('网站服务').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.textColor())
          Text(this.popupOpen ? '登录或网站子窗口' : 'qishuibizhi.com')
            .fontSize(11).fontColor(this.dark ? '#A4B0BE' : '#657786')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button('完成', { type: ButtonType.Normal })
          .fontSize(14).fontColor(this.textColor()).backgroundColor(Color.Transparent)
          .height(40).borderRadius(10).onClick(() => this.onClose())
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
