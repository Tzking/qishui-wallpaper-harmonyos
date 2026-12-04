import { Wallpaper } from '../models/Wallpaper';
import { PreviewSequence } from '../models/PreviewSequence';
import { PublicThumbnail } from './PublicThumbnail';

class PagerSlide {
  index: number = 0;
  item: Wallpaper = new Wallpaper();
}

// One screen per image with native vertical snapping. The Swiper owns its own
// settled index: it opens on the frozen `sequence.index`, never mutates the
// shared sequence, and reports only the settled page through `onActiveChange`.
// `cachedCount(1)` keeps just the current page and its two immediate neighbours
// decoded, each at the bounded detail budget via PublicThumbnail.highResolution.
// Sharpness is still bounded by the public thumbnail's own resolution: this
// screen never substitutes an originalUrl and never starts authorization.
@Component
export struct ImmersivePreviewPager {
  @Prop sequence: PreviewSequence = new PreviewSequence();
  @Prop dark: boolean = true;
  @Prop busy: boolean = false;
  @Prop safeTop: number = 0;
  @Prop safeBottom: number = 0;
  controller: SwiperController = new SwiperController();
  onActiveChange: (item: Wallpaper, index: number) => void = () => {};
  @State private current: number = 0;
  private lastEmitted: string = '';

  aboutToAppear(): void {
    const items = this.sequence.items;
    const settled = items.length > 0 ?
      Math.max(0, Math.min(this.sequence.index, items.length - 1)) : 0;
    this.current = settled;
  }

  @Builder
  private Slide(slide: PagerSlide) {
    Column() {
      PublicThumbnail({ url: slide.item.thumbnail, fit: ImageFit.Contain, decodeWidth: 2048, decodeHeight: 2048,
        highResolution: true, placeholderColor: this.dark ? '#0E1220' : '#E7EBEF',
        labelColor: this.dark ? '#A8B4C5' : '#606B78' })
        .width('100%').height('100%')
        .accessibilityText(`${slide.item.title || '壁纸'}，第 ${slide.index + 1} 张，共 ${this.sequence.items.length} 张`)
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
  }

  private emit(index: number): void {
    const items = this.sequence.items;
    if (index < 0 || index >= items.length) { return; }
    const key = `${index}\u0000${items[index].id}`;
    if (key === this.lastEmitted) { return; }
    this.lastEmitted = key;
    this.onActiveChange(items[index], index);
  }

  build() {
    Swiper(this.controller) {
      ForEach(this.sequence.items, (item: Wallpaper, index: number) => {
        this.Slide({ index: index, item: item })
      }, (item: Wallpaper, index: number) => `${this.sequence.generation}:${index}:${item.id}`)
    }
    .width('100%').height('100%')
    .vertical(true).loop(false).cachedCount(1)
    .index(this.current).indicator(false)
    .disableSwipe(this.busy)
    .onChange((index: number) => {
      this.current = index;
      this.emit(index);
    })
  }
}