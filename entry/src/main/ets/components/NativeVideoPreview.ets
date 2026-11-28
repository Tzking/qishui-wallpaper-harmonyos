import { OriginalBridge, OriginalSource, OriginalDownloadSnapshot, DownloadBinding, DownloadTaskRef } from '../services/OriginalSource';
import { SiteVideo } from '../services/SiteVideo';

class EmptyVideoBridge implements OriginalBridge {
  async evaluate(_script: string): Promise<string> { return ''; }
  navigate(_url: string): void {}
}

@Component
export struct NativeVideoPreview {
  @Prop @Watch('sourceChanged') source: string = '';
  @Prop title: string = '';
  @Prop @Watch('sourceChanged') pageUrl: string = '';
  // The real card thumbnail also identifies the matching official video dialog.
  @Prop @Watch('sourceChanged') poster: string = '';
  @Prop accentColor: string = '#FF2442';
  @Prop dark: boolean = true;
  @Prop safeTop: number = 0;
  @Prop safeBottom: number = 0;
  bridge: OriginalBridge = new EmptyVideoBridge();
  onClose: () => void = () => {};
  onSaved: () => void = () => {};
  onOpenOfficial: () => void = () => {};
  @State private playbackSource: string = '';
  @State private prepared: boolean = false;
  @State private failed: boolean = false;
  @State private busy: boolean = false;
  @State private status: string = '';
  @State private help: boolean = false;
  @State private reloadKey: number = 0;
  private controller: VideoController = new VideoController();
  private service: SiteVideo = new SiteVideo();
  private observer: OriginalSource = new OriginalSource();
  private generation: number = 0;
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.disposed = false;
    this.load();
  }

  aboutToDisappear(): void { this.dispose(); }

  private stopPlayback(): void {
    try { this.controller.pause(); } catch (_) {}
    try { this.controller.stop(); } catch (_) {}
  }

  private dispose(): void {
    this.disposed = true;
    this.generation++;
    this.service.cancel();
    this.observer.cancel();
    this.stopPlayback();
  }

  private sourceChanged(): void {
    if (!this.disposed) { this.load(); }
  }

  private isLocalPlayback(): boolean { return /^file:\/\//i.test(this.source); }

  private websiteActions(): boolean { return !this.isLocalPlayback() && this.poster.length > 0; }

  private async load(): Promise<void> {
    const generation = ++this.generation;
    this.reloadKey++;
    this.service.cancel();
    this.observer.cancel();
    this.stopPlayback();
    this.busy = false;
    this.prepared = false;
    this.failed = false;
    this.help = false;
    this.playbackSource = '';
    this.status = this.isLocalPlayback() ? '正在读取本地视频…' : '正在读取官网视频…';
    try {
      // Local files are playback-only; network sources must be observed public CDN media.
      let source = this.source;
      if (!source) { source = (await this.service.resolve(this.bridge, this.poster, this.pageUrl)).url; }
      if (generation !== this.generation || this.disposed) { return; }
      if (!SiteVideo.isPublicSource(source) && !/^file:\/\/[^\s]+\.mp4$/i.test(source)) {
        throw new Error('视频来源暂不可用，请打开官网查看');
      }
      this.playbackSource = source;
      this.status = this.isLocalPlayback() ? '正在加载本地视频…' : '正在加载视频…';
    } catch (error) {
      if (generation !== this.generation || this.disposed) { return; }
      this.failed = true;
      this.help = true;
      this.status = this.isLocalPlayback() ? '本地视频无法读取，文件可能已移动，请重试' :
        ((error as Error).message || '视频加载失败，请重试');
    }
  }

  private async download(): Promise<void> {
    if (this.busy || !this.playbackSource || !this.websiteActions() || this.disposed) { return; }
    const generation = this.generation;
    const active = (): boolean => !this.disposed && generation === this.generation;
    if (!this.bridge.downloadSnapshot) {
      this.status = '下载状态不可用，请打开官网处理'; this.help = true; return;
    }
    const baseline: OriginalDownloadSnapshot = this.bridge.downloadSnapshot();
    this.busy = true;
    this.help = false;
    this.status = '正在请求官网下载视频…';
    try {
      // Resolving never submits downloads; recheck the current card before the user's one primary action.
      await this.service.resolve(this.bridge, this.poster, this.pageUrl);
      if (!active()) { return; }
      let submitted: boolean = false;
      let uncertain: boolean = false;
      try { submitted = await this.service.requestDownload(this.bridge, this.poster); }
      catch (error) {
        if ((error as Error).message.includes('官网响应超时')) { uncertain = true; }
        else { throw new Error((error as Error).message || '官网下载视频失败，请打开官网查看'); }
      }
      if (!active()) { return; }
      if (!submitted && !uncertain) { throw new Error('视频下载未开始，请打开官网查看'); }
      this.status = uncertain ? '官网响应较慢，正在确认下载状态…' : '正在等待官网视频下载…';
      // Bind the completion to the exact ArkWeb task this click registered. A
      // concurrent or older task is never adopted, even with the same file name.
      const binding = new DownloadBinding();
      binding.started = submitted;
      const bindUntil = Date.now() + 4000;
      while (Date.now() < bindUntil && active()) {
        const task: DownloadTaskRef | undefined = this.bridge.downloadTask ? this.bridge.downloadTask(baseline.attempt) : undefined;
        if (task && task.attempt > baseline.attempt && task.guid.length > 0) { binding.guid = task.guid; break; }
        await new Promise<void>((resolve) => { setTimeout(resolve, 200); });
      }
      if (!active()) { return; }
      if (!binding.guid) { throw new Error('无法确认视频下载归属，请打开官网查看下载列表'); }
      const result = await this.observer.waitBoundDownload(this.bridge, binding, () => !active(),
        (snapshot: OriginalDownloadSnapshot) => {
          if (!active()) { return; }
          this.status = snapshot.state === 'downloading' ?
            (snapshot.total > 0 ? `正在下载视频 ${snapshot.percent}%` : '正在下载视频…') : this.status;
        });
      if (!active()) { return; }
      if (result.state !== 'completed') { throw new Error(result.failure || '视频下载未完成，请打开官网查看'); }
      this.status = '视频已保存，可在下载页查看';
      this.onSaved();
    } catch (error) {
      if (!active()) { return; }
      this.status = (error as Error).message || '视频下载暂不可用';
      this.help = true;
    } finally { if (active()) { this.busy = false; } }
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Text(this.title || '视频预览').fontSize(16).fontColor(this.dark ? '#FFFFFF' : '#172334')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Button('关闭').fontSize(14).fontColor(this.accentColor).backgroundColor(Color.Transparent)
          .height(40).onClick(() => { this.dispose(); this.onClose(); })
      }.width('100%').padding({ left: 18, right: 12, top: this.safeTop + 10, bottom: 12 })
      Stack() {
        if (this.playbackSource && !this.failed) {
          ForEach([this.reloadKey], (key: number) => {
            Video({ src: this.playbackSource, previewUri: this.poster, controller: this.controller })
              .width('100%').height('100%').controls(true).autoPlay(false).loop(false).objectFit(ImageFit.Contain)
              .onPrepared(() => {
                if (key !== this.reloadKey || this.disposed) { return; }
                this.prepared = true;
                if (!this.busy) {
                  this.status = this.isLocalPlayback() ? '本地视频 · 点击播放，可暂停和拖动进度' :
                    '点击播放，可使用原生控件暂停和拖动进度';
                }
              })
              .onError(() => {
                if (key !== this.reloadKey || this.disposed) { return; }
                this.failed = true;
                this.help = !this.isLocalPlayback();
                this.status = this.isLocalPlayback() ? '本地视频播放失败，请重试' : '视频播放失败，请重试或打开官网';
              })
              .onDisAppear(() => this.stopPlayback())
              .onVisibleAreaChange([0], (_visible: boolean, ratio: number) => {
                if (ratio <= 0) { try { this.controller.pause(); } catch (_) {} }
              })
          }, (key: number) => `${key}`)
        }
        if (this.failed) {
          Button('重新加载视频').fontSize(14).backgroundColor(this.accentColor).onClick(() => this.load())
        } else if (!this.prepared) {
          LoadingProgress().width(36).height(36).color(this.accentColor).hitTestBehavior(HitTestMode.None)
        }
      }.width('100%').layoutWeight(1).backgroundColor('#000000')
      Column({ space: 10 }) {
        Text(this.status).fontSize(12).fontColor(this.dark ? '#B8C3D2' : '#627286').width('100%')
        if (this.websiteActions()) {
          Row({ space: 12 }) {
            Button(this.busy ? '正在下载…' : '下载视频').fontSize(14).backgroundColor(this.accentColor)
              .enabled(!this.busy && !!this.playbackSource)
              .onClick(() => this.download())
            if (this.help) {
              Button('打开官网').fontSize(14).fontColor(this.accentColor).backgroundColor(Color.Transparent)
                .onClick(() => { this.stopPlayback(); this.onOpenOfficial(); })
            }
          }.width('100%')
        }
      }.width('100%').padding({ left: 18, right: 18, top: 14, bottom: this.safeBottom + 14 })
    }.width('100%').height('100%').backgroundColor(this.dark ? '#080D14' : '#F4F6FA')
  }
}
