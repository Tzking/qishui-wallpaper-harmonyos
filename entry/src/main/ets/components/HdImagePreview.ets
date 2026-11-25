import { DownloadStore } from '../services/DownloadStore';

// Native Image reads the local original; no full-resolution PixelMap enters JS.
@Component
export struct HdImagePreview {
  @Prop @Watch('sourceChanged') path: string = '';
  @Prop name: string = '';
  @Prop fileSize: number = 0;
  @Prop dark: boolean = true;
  @Prop accentColor: string = '#FF2442';
  @Prop safeTop: number = 0;
  @Prop safeBottom: number = 0;
  onClose: () => void = () => {};
  @State private zoom: number = 1;
  @State private offsetX: number = 0;
  @State private offsetY: number = 0;
  @State private loaded: boolean = false;
  @State private failed: boolean = false;
  @State private imageWidth: number = 0;
  @State private imageHeight: number = 0;
  @State private viewportWidth: number = 0;
  @State private viewportHeight: number = 0;
  @State private reloadKey: number = 0;
  private pinchStart: number = 1;
  private panStartX: number = 0;
  private panStartY: number = 0;

  private sourceChanged(): void {
    this.reset();
    this.loaded = false;
    this.failed = false;
    this.imageWidth = 0;
    this.imageHeight = 0;
    this.reloadKey++;
  }

  private reset(): void {
    this.zoom = 1;
    this.offsetX = 0;
    this.offsetY = 0;
    this.pinchStart = 1;
    this.panStartX = 0;
    this.panStartY = 0;
  }

  private clampPan(): void {
    if (this.zoom <= 1 || this.imageWidth <= 0 || this.imageHeight <= 0) {
      this.offsetX = 0; this.offsetY = 0; return;
    }
    const fit = Math.min(this.viewportWidth / this.imageWidth, this.viewportHeight / this.imageHeight);
    const limitX = Math.max(0, (this.imageWidth * fit * this.zoom - this.viewportWidth) / 2);
    const limitY = Math.max(0, (this.imageHeight * fit * this.zoom - this.viewportHeight) / 2);
    this.offsetX = limitX === 0 ? 0 : Math.max(-limitX, Math.min(limitX, this.offsetX));
    this.offsetY = limitY === 0 ? 0 : Math.max(-limitY, Math.min(limitY, this.offsetY));
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Column({ space: 5 }) {
          Text(this.name || '高清原图').fontColor(this.dark ? '#FFFFFF' : '#172334').fontSize(16)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Text((this.fileSize > 0 ? DownloadStore.sizeLabel(this.fileSize) : '本地原图') +
            (this.imageWidth > 0 ? ` · ${this.imageWidth} × ${this.imageHeight}` : ''))
            .fontColor(this.dark ? '#A8B4C5' : '#627286').fontSize(12).width('100%')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button('关闭').fontSize(14).fontColor(this.accentColor).backgroundColor(Color.Transparent)
          .height(40).onClick(() => this.onClose())
      }.width('100%').padding({ left: 18, right: 12, top: this.safeTop + 10, bottom: 12 })
      Stack() {
        if (!this.failed) {
          ForEach([this.reloadKey], (key: number) => {
            Image(`file://${this.path}`)
              .width('100%').height('100%').objectFit(ImageFit.Contain)
              .autoResize(false).interpolation(ImageInterpolation.High)
              .scale({ x: this.zoom, y: this.zoom })
              .translate({ x: this.offsetX, y: this.offsetY })
              .onComplete((event) => {
                if (key !== this.reloadKey || !event) { return; }
                this.imageWidth = event.width;
                this.imageHeight = event.height;
                this.loaded = true;
                this.failed = false;
                this.clampPan();
              })
              .onError(() => { if (key === this.reloadKey) { this.loaded = false; this.failed = true; } })
          }, (key: number) => `${key}`)
        }
        if (this.failed) {
          Column({ space: 14 }) {
            Text('原图加载失败').fontColor(this.dark ? '#FFFFFF' : '#172334').fontSize(17)
            Text('文件可能已移动或暂时无法读取').fontColor(this.dark ? '#A8B4C5' : '#627286').fontSize(13)
            Button('重试').fontSize(14).backgroundColor(this.accentColor).onClick(() => this.sourceChanged())
          }
        } else if (!this.loaded) {
          Column({ space: 12 }) {
            LoadingProgress().width(36).height(36).color(this.accentColor)
            Text('正在读取本地原图…').fontColor(this.dark ? '#A8B4C5' : '#627286').fontSize(13)
          }
        }
      }
      .width('100%').layoutWeight(1).clip(true)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.viewportWidth = Number(newArea.width);
        this.viewportHeight = Number(newArea.height);
        this.clampPan();
      })
      .gesture(GestureGroup(GestureMode.Parallel,
        PinchGesture({ fingers: 2 })
          .onActionStart(() => { this.pinchStart = this.zoom; })
          .onActionUpdate((event: GestureEvent) => {
            if (!this.loaded || this.failed) { return; }
            this.zoom = Math.max(1, Math.min(5, this.pinchStart * event.scale));
            this.clampPan();
          }),
        PanGesture({ fingers: 1 })
          .onActionStart(() => { this.panStartX = this.offsetX; this.panStartY = this.offsetY; })
          .onActionUpdate((event: GestureEvent) => {
            if (!this.loaded || this.zoom <= 1) { return; }
            this.offsetX = this.panStartX + event.offsetX;
            this.offsetY = this.panStartY + event.offsetY;
            this.clampPan();
          }),
        TapGesture({ count: 2 })
          .onAction(() => {
            if (!this.loaded || this.failed) { return; }
            if (this.zoom > 1) { this.reset(); } else { this.zoom = 2; }
          })
      ))
      Row({ space: 12 }) {
        Text('双指缩放 · 双击放大/复位 · 放大后拖动')
          .fontSize(12).fontColor(this.dark ? '#A8B4C5' : '#627286').layoutWeight(1)
        Button(`${this.zoom.toFixed(1)}× 复位`).height(32).fontSize(12).fontColor(this.accentColor)
          .backgroundColor(Color.Transparent).onClick(() => this.reset())
      }.width('100%').padding({ left: 18, right: 12, top: 12, bottom: this.safeBottom + 12 })
    }.width('100%').height('100%').backgroundColor(this.dark ? '#080D14' : '#F4F6FA')
  }
}
