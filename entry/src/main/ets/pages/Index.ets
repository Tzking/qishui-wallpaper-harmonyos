import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DownloadRecord, DownloadStore } from '../services/DownloadStore';

const HOME_URL: string = 'https://qishuibizhi.com/';

@Entry
@Component
struct Index {
  private controller: webview.WebviewController = new webview.WebviewController();
  private popupController: webview.WebviewController = new webview.WebviewController();
  private popupHandler?: ControllerHandler;
  private downloadDelegate: webview.WebDownloadDelegate = new webview.WebDownloadDelegate();
  private lastBackAt: number = 0;
  @State private progress: number = 0;
  @State private pageError: boolean = false;
  @State private popupOpen: boolean = false;
  @State private showDownloads: boolean = false;
  @State private records: DownloadRecord[] = [];
  @State private downloadStatus: string = '';

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  aboutToAppear(): void {
    this.downloadDelegate.onBeforeDownload((item: webview.WebDownloadItem) => {
      try {
        item.start(`${DownloadStore.createPath(this.context(), item.getSuggestedFileName())}.part`);
        this.downloadStatus = '正在下载壁纸…';
        this.toast('开始下载，可在“下载”中查看');
      } catch (_) {
        item.cancel();
        this.downloadStatus = '下载未能开始';
        this.toast('无法创建下载文件，请重试');
      }
    });
    this.downloadDelegate.onDownloadUpdated((item: webview.WebDownloadItem) => {
      const total = item.getTotalBytes();
      this.downloadStatus = total > 0 ? `正在下载 ${Math.floor(item.getReceivedBytes() * 100 / total)}%` : '正在下载壁纸…';
    });
    this.downloadDelegate.onDownloadFinish((item: webview.WebDownloadItem) => {
      try {
        const temporaryPath = item.getFullPath();
        if (temporaryPath.startsWith(`${DownloadStore.directory(this.context())}/`) && temporaryPath.endsWith('.part')) {
          fs.renameSync(temporaryPath, temporaryPath.slice(0, -5));
        }
        this.downloadStatus = '下载完成，前往“下载”保存到文件';
        this.reloadDownloads();
        this.toast('壁纸已下载，可在“下载”中导出');
      } catch (_) {
        this.downloadStatus = '下载文件整理失败，请重新下载';
        this.toast(this.downloadStatus);
      }
    });
    this.downloadDelegate.onDownloadFailed(() => {
      this.downloadStatus = '下载失败，请返回页面重新下载';
      this.toast(this.downloadStatus);
    });
  }

  private reloadDownloads(): void {
    try {
      this.records = DownloadStore.list(this.context());
    } catch (_) {
      this.toast('读取下载文件失败');
    }
  }

  private closePopup(): void {
    this.popupOpen = false;
    this.popupHandler = undefined;
    this.pageError = false;
    this.progress = 100;
  }

  private back(): boolean {
    if (this.showDownloads) {
      this.showDownloads = false;
      return true;
    }
    if (this.popupOpen) {
      if (this.popupController.accessBackward()) {
        this.popupController.backward();
      } else {
        this.closePopup();
      }
      return true;
    }
    if (this.controller.accessBackward()) {
      this.controller.backward();
      return true;
    }
    return false;
  }

  onBackPress(): boolean {
    if (this.back()) {
      return true;
    }
    const now = Date.now();
    if (now - this.lastBackAt < 2000) {
      return false;
    }
    this.lastBackAt = now;
    this.toast('再按一次返回退出应用');
    return true;
  }

  private navigate(path: string): void {
    this.showDownloads = false;
    if (this.popupOpen) {
      this.closePopup();
    }
    this.pageError = false;
    this.controller.loadUrl(`${HOME_URL}${path}`);
  }

  private retry(): void {
    this.pageError = false;
    if (this.popupOpen) {
      this.popupController.refresh();
    } else {
      this.controller.refresh();
    }
  }

  private blockNavigation(url: string): boolean {
    if (/^https:\/\//i.test(url) || url === 'about:blank' || url.startsWith('blob:https://')) {
      return false;
    }
    this.toast('暂不支持打开此类型链接');
    return true;
  }

  private async save(record: DownloadRecord): Promise<void> {
    try {
      if (await DownloadStore.exportFile(this.context(), record)) {
        this.toast('已保存到所选位置');
      }
    } catch (_) {
      this.toast('保存失败，请重新选择保存位置');
    }
  }

  @Builder
  private Browser(controller: webview.WebviewController, isPopup: boolean) {
    Web({ src: isPopup ? '' : HOME_URL, controller: controller })
      .width('100%')
      .height('100%')
      .javaScriptAccess(true)
      .domStorageAccess(true)
      .databaseAccess(true)
      .fileAccess(false)
      .mixedMode(MixedMode.None)
      .zoomAccess(false)
      .multiWindowAccess(!isPopup)
      .allowWindowOpenMethod(false)
      .onControllerAttached(() => {
        controller.setDownloadDelegate(this.downloadDelegate);
        if (isPopup) {
          this.popupHandler?.setWebController(controller);
        }
      })
      .onWindowNew((event) => {
        if (event) {
          this.popupController = new webview.WebviewController();
          this.popupHandler = event.handler;
          this.popupOpen = true;
        }
      })
      .onWindowExit(() => {
        if (isPopup) {
          this.closePopup();
        }
      })
      .onLoadIntercept((event) => event ? this.blockNavigation(event.data.getRequestUrl()) : false)
      .onPageBegin(() => {
        this.progress = 0;
        this.pageError = false;
      })
      .onProgressChange((event) => {
        if (event) {
          this.progress = event.newProgress;
        }
      })
      .onErrorReceive((event) => {
        if (event?.request.isMainFrame()) {
          this.pageError = true;
          this.progress = 100;
        }
      })
      .onHttpErrorReceive((event) => {
        if (event?.request.isMainFrame() && event.response.getResponseCode() >= 400) {
          this.pageError = true;
          this.progress = 100;
        }
      })
      .onSslErrorEventReceive((event) => {
        event?.handler.handleCancel();
        this.pageError = true;
        this.progress = 100;
      })
      .onRenderExited(() => {
        this.pageError = true;
        this.progress = 100;
      })
  }

  @Builder
  private Downloads() {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 5 }) {
          Text('我的下载').fontSize(25).fontWeight(FontWeight.Bold).fontColor('#152B38')
          Text('下载后保留在应用内，点击保存可导出到文件。')
            .fontSize(13).fontColor('#617580')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Button('刷新').fontSize(13).onClick(() => this.reloadDownloads())
      }.width('100%')
      if (this.downloadStatus.length > 0) {
        Text(this.downloadStatus).fontSize(13).fontColor('#087F8C').width('100%')
      }
      if (this.records.length === 0) {
        Blank()
        Text('还没有下载的壁纸').fontSize(19).fontWeight(FontWeight.Medium)
        Text('返回网站，找到喜欢的图片后点击下载。')
          .fontSize(14).fontColor('#617580').textAlign(TextAlign.Center)
        Button('去发现').onClick(() => this.navigate('discover'))
        Blank()
      } else {
        List({ space: 12 }) {
          ForEach(this.records, (record: DownloadRecord) => {
            ListItem() {
              Row({ space: 12 }) {
                Column({ space: 6 }) {
                  Text(record.name).fontSize(15).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(DownloadStore.sizeLabel(record.size)).fontSize(12).fontColor('#617580')
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Button('保存').fontSize(14).backgroundColor('#087F8C')
                  .onClick(() => this.save(record))
              }.padding(16).borderRadius(16).backgroundColor(Color.White).width('100%')
            }
          }, (record: DownloadRecord) => record.path)
        }.layoutWeight(1).width('100%')
      }
    }.padding(20).width('100%').height('100%').backgroundColor('#F4F8FA')
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        Text('汽水壁纸').fontSize(19).fontWeight(FontWeight.Bold).fontColor('#152B38')
        Text('给屏幕一点新鲜感').fontSize(12).fontColor('#617580').layoutWeight(1)
        if (this.popupOpen) {
          Button('关闭').fontSize(12).onClick(() => this.closePopup())
        }
        Button('更多').fontSize(12).fontColor('#087F8C').backgroundColor('#E5F4F1')
          .bindMenu([
            { value: '发现壁纸', action: () => this.navigate('discover') },
            { value: '我的收藏', action: () => this.navigate('favorites') },
            { value: '壁纸工具', action: () => this.navigate('tools') },
            { value: '账号登录', action: () => this.navigate('account/login?tab=1') },
            { value: '重新加载', action: () => this.retry() },
            { value: '关于应用', action: () => {
              this.getUIContext().getPromptAction().showDialog({
                title: '汽水壁纸 · 鸿蒙版',
                message: '版本 1.0.0\n内容与账号服务由 qishuibizhi.com 提供。\n下载后的文件可在应用“下载”中导出。\n网站的隐私、会员与使用规则以网站公示为准。',
                buttons: [{ text: '知道了', color: '#087F8C' }]
              });
            } }
          ])
      }.width('100%').height(58).padding({ left: 16, right: 12 }).backgroundColor(Color.White)
      Stack({ alignContent: Alignment.Top }) {
        this.Browser(this.controller, false)
        if (this.popupOpen) {
          this.Browser(this.popupController, true)
        }
        if (this.progress < 100 && !this.showDownloads && !this.pageError) {
          Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
            .color('#087F8C').width('100%').height(3)
        }
        if (this.pageError && !this.showDownloads) {
          Column({ space: 18 }) {
            Text('暂时无法打开页面').fontSize(22).fontWeight(FontWeight.Bold).fontColor('#152B38')
            Text('请检查网络连接，或稍后重新加载。').fontSize(14).fontColor('#617580')
            Button('重新加载').backgroundColor('#087F8C').onClick(() => this.retry())
            Button('回到首页').fontColor('#087F8C').backgroundColor('#E5F4F1')
              .onClick(() => this.navigate(''))
          }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor('#F4F8FA')
        }
        if (this.showDownloads) {
          this.Downloads()
        }
      }.layoutWeight(1).width('100%')
      Row() {
        Button('‹ 返回').onClick(() => {
          if (!this.back()) {
            this.toast('已经在首页了');
          }
        }).layoutWeight(1).fontColor('#617580').backgroundColor(Color.Transparent)
        Button('⌂ 首页').onClick(() => this.navigate(''))
          .layoutWeight(1).fontColor('#087F8C').backgroundColor(Color.Transparent)
        Button('↓ 下载').onClick(() => {
          this.reloadDownloads();
          this.showDownloads = true;
        }).layoutWeight(1).fontColor(this.showDownloads ? '#087F8C' : '#617580').backgroundColor(Color.Transparent)
      }.width('100%').height(54).padding({ left: 12, right: 12 }).backgroundColor(Color.White)
    }.width('100%').height('100%').backgroundColor('#F4F8FA')
  }
}
