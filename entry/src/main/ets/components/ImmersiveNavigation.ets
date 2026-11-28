import { HdsTabs, hdsMaterial } from '@kit.UIDesignKit';
import { NavigationLayout, NavigationShellOptions, NavigationShellContext } from '../models/NavigationShellOptions';
import { solidAccent, solidAccentInk } from '../models/BrowseHeader';

@Component
struct ImmersiveNavigationView {
  @ObjectLink options: NavigationShellOptions;
  @State private immersiveMaterial: boolean = false;
  @BuilderParam pageContent: () => void = this.EmptyContent;

  @Builder
  private EmptyContent() {}

  aboutToAppear(): void {
    try {
      this.immersiveMaterial = hdsMaterial.getSystemMaterialTypes()
        .includes(hdsMaterial.MaterialType.IMMERSIVE);
    } catch (_) {
      this.immersiveMaterial = false;
    }
  }

  @Builder
  private NavigationItem(index: number, label: string, icon: Resource) {
    Column({ space: 2 }) {
      if (index < 2) {
        Image(icon).width(20).height(20)
          .fillColor(this.options.index === index ? solidAccentInk(this.options.accentColor) : this.options.secondary)
          .accessibilityLevel('no')
      } else {
        SymbolGlyph(icon).fontSize(20)
          .fontColor([this.options.index === index ? solidAccentInk(this.options.accentColor) : this.options.secondary])
      }
      Text(label).fontSize(10)
        .fontWeight(this.options.index === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.options.index === index ? solidAccentInk(this.options.accentColor) : this.options.secondary)
    }.width('100%').height(this.options.keyboardShown ? 0 : 44)
      .justifyContent(FlexAlign.Center).borderRadius(22)
      .backgroundColor(this.options.index === index ? solidAccent(this.options.accentColor) : Color.Transparent)
      .accessibilityText(label)
      .visibility(this.options.keyboardShown ? Visibility.Hidden : Visibility.Visible)
  }

  build() {
    HdsTabs({ index: this.options.index, barPosition: BarPosition.End }) {
      TabContent() {
        if (this.options.index === 0) { this.pageContent() }
      }.tabBar(this.NavigationItem(0, '发现', $r('app.media.nav_compass')))
      TabContent() {
        if (this.options.index === 1) { this.pageContent() }
      }.tabBar(this.NavigationItem(1, '分类', $r('app.media.nav_grid')))
      TabContent() {
        if (this.options.index === 2) { this.pageContent() }
      }.tabBar(this.NavigationItem(2, '下载', $r('sys.symbol.arrow_down_circle')))
      TabContent() {
        if (this.options.index === 3) { this.pageContent() }
      }.tabBar(this.NavigationItem(3, '我的', $r('sys.symbol.person')))
    }.width(LayoutPolicy.matchParent).height(LayoutPolicy.matchParent)
      // Unlike expandSafeArea, this extends measured layout to the window bottom.
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.BOTTOM])
      .vertical(false).barMode(BarMode.Fixed).scrollable(false)
      .animationDuration(0).barOverlap(true)
      // Keep the Tabs and focused page alive while collapsing only its tab bar.
      .barHeight(this.options.keyboardShown ? 0 : NavigationLayout.barHeight)
      .barBackgroundColor(this.immersiveMaterial ? Color.Transparent :
        (this.options.dark ? '#A61C2026' : '#B3FFFFFF'))
      .barBackgroundBlurStyle(this.immersiveMaterial ? BlurStyle.NONE : BlurStyle.COMPONENT_THIN,
        { colorMode: this.options.dark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT })
      .barFloatingStyle({
        barWidth: {
          smallWidth: Math.min(480, this.options.width * 0.92),
          mediumWidth: Math.min(480, this.options.width * 0.92),
          largeWidth: Math.min(480, this.options.width * 0.92)
        },
        barSideMargin: this.options.keyboardShown ? 0 : 16,
        barBottomMargin: this.options.keyboardShown ? 0 : NavigationLayout.bottomMargin(this.options.safeBottom),
        barOpacity: this.options.keyboardShown ? 0 : 1,
        lightColor: this.options.dark ? '#66FFFFFF' : '#CCFFFFFF',
        systemMaterialEffect: {
          materialType: this.immersiveMaterial ? hdsMaterial.MaterialType.IMMERSIVE : hdsMaterial.MaterialType.NONE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      })
      .onTabBarClick((index: number) => { this.options.onTabTap(index); })
      .onChange((index: number) => {
        this.options.onChange(index);
      })
  }
}

@Builder
export function ImmersiveNavigation(context: NavigationShellContext, content: () => void) {
  ImmersiveNavigationView({ options: context.options, pageContent: content })
}
