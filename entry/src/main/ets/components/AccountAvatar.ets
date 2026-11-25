import { image } from '@kit.ImageKit';
import { PublicImageLoader, PublicImageTicket } from '../services/PublicImageLoader';
import { SiteAccount } from '../services/SiteAccount';

// A consumer-owned PixelMap. Never persist account images or read site sessions.
@Component
export struct AccountAvatar {
  @Prop @Watch('sourceChanged') url: string = '';
  @Prop @Watch('sourceChanged') identity: string = '';
  @Prop diameter: number = 52;
  @Prop accentColor: string = '#FF2442';
  @Prop dark: boolean = false;
  @State private pixels: image.PixelMap | undefined = undefined;
  private ticket: PublicImageTicket | undefined = undefined;
  private alive: boolean = false;
  private generation: number = 0;

  aboutToAppear(): void {
    this.alive = true;
    this.sourceChanged();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.dispose();
  }

  private dispose(): void {
    this.generation++;
    if (this.ticket) { this.ticket.cancel(); this.ticket = undefined; }
    const previous = this.pixels;
    this.pixels = undefined;
    if (previous) { previous.release().catch(() => {}); }
  }

  private sourceChanged(): void {
    this.dispose();
    if (this.alive && this.identity.length > 0 && SiteAccount.isTrustedAvatarUrl(this.url)) {
      this.load();
    }
  }

  private async load(): Promise<void> {
    const generation = this.generation;
    const identity = this.identity;
    const url = this.url;
    const ticket = new PublicImageTicket();
    this.ticket = ticket;
    try {
      const pixels = await PublicImageLoader.load(url, 156, 156, ticket);
      if (!this.alive || ticket.cancelled || generation !== this.generation ||
        identity !== this.identity || url !== this.url) {
        await pixels.release();
        return;
      }
      this.pixels = pixels;
    } catch (_) {
      // Empty, blocked or failed avatars retain the neutral person fallback.
    } finally {
      if (this.ticket === ticket) { this.ticket = undefined; }
    }
  }

  build() {
    Stack() {
      if (this.pixels) {
        Image(this.pixels).width('100%').height('100%').objectFit(ImageFit.Cover)
          .onError(() => this.dispose())
      } else {
        SymbolGlyph($r('sys.symbol.person_fill'))
          .fontSize(this.diameter * 0.5).fontColor([this.accentColor])
      }
    }
    .width(this.diameter).height(this.diameter).borderRadius(this.diameter / 2)
    .backgroundColor(this.dark ? '#29313B' : '#F1F3F6').clip(true)
    .accessibilityText('账号头像')
  }
}
