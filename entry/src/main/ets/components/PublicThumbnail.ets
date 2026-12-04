import { image } from '@kit.ImageKit';
import { PublicImageLoader, PublicImageTicket } from '../services/PublicImageLoader';

@Component
export struct PublicThumbnail {
  @Prop @Watch('sourceChanged') url: string = '';
  @Prop fit: ImageFit = ImageFit.Cover;
  @Prop decodeWidth: number = 640;
  @Prop decodeHeight: number = 960;
  @Prop placeholderColor: string = '#E7EBEF';
  @Prop labelColor: string = '#606B78';
  @Prop highResolution: boolean = false;
  onOpen: () => void = () => {};
  @State private pixels: image.PixelMap | undefined = undefined;
  @State private status: string = 'idle';
  @State private failure: string = '';
  private ticket: PublicImageTicket | undefined = undefined;
  private visible: boolean = false;
  private alive: boolean = false;
  private generation: number = 0;

  aboutToAppear(): void { this.alive = true; }

  aboutToDisappear(): void {
    this.alive = false;
    this.visible = false;
    this.dispose();
  }

  private dispose(): void {
    this.generation++;
    if (this.ticket) { this.ticket.cancel(); this.ticket = undefined; }
    const previous = this.pixels;
    this.pixels = undefined;
    if (previous) { previous.release().catch(() => {}); }
    this.status = 'idle';
  }

  private sourceChanged(): void {
    this.dispose();
    if (this.alive && this.visible) { this.load(); }
  }

  private async load(): Promise<void> {
    if (!this.alive || !this.visible || this.status === 'loading' || this.pixels) { return; }
    const generation = ++this.generation;
    const ticket = new PublicImageTicket();
    this.ticket = ticket;
    this.status = 'loading';
    this.failure = '';
    try {
      const pixels = await PublicImageLoader.load(this.url, this.decodeWidth, this.decodeHeight, ticket, this.highResolution);
      if (!this.alive || !this.visible || generation !== this.generation) {
        await pixels.release();
        return;
      }
      this.pixels = pixels;
      this.status = 'ready';
    } catch (error) {
      if (this.alive && this.visible && generation === this.generation && !ticket.cancelled) {
        const message = (error as Error).message;
        this.failure = message.startsWith('图片') || message.startsWith('仅支持') ? message : '图片加载失败';
        this.status = 'error';
      }
    } finally {
      if (this.ticket === ticket) { this.ticket = undefined; }
    }
  }

  private retry(): void {
    try { PublicImageLoader.forget(this.url); } catch (_) {}
    this.dispose();
    this.load();
  }

  build() {
    Stack() {
      if (this.pixels) {
        Image(this.pixels)
          .width('100%').height('100%').objectFit(this.fit)
          .onClick(() => this.onOpen())
          .onError(() => {
            this.dispose();
            this.failure = '图片显示失败';
            this.status = 'error';
          })
      } else if (this.status === 'error') {
        Column({ space: 6 }) {
          Text(this.failure).fontSize(11).fontColor(this.labelColor).maxLines(2).textAlign(TextAlign.Center)
          Button('点按重试').fontSize(12).height(30)
            .onClick(() => this.retry())
        }.padding(8).width('100%')
      } else {
        Column({ space: 6 }) {
          LoadingProgress().width(24).height(24).color(this.labelColor)
          Text('图片加载中').fontSize(11).fontColor(this.labelColor)
        }
      }
    }
    .width('100%').height('100%').backgroundColor(this.placeholderColor).clip(true)
    .onVisibleAreaChange([0, 0.01], (_visible: boolean, ratio: number) => {
      const visible = ratio > 0;
      if (this.visible === visible) { return; }
      this.visible = visible;
      if (visible) { this.load(); } else { this.dispose(); }
    })
  }
}
