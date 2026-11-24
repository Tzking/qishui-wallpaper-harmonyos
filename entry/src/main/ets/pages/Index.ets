import { Home, HomeControl } from '../components/Home';

// API 12 compatible entry. Huawei-only HDS modules are loaded by the separate
// ImmersiveIndex route only after EntryAbility checks runtime API/capabilities.
@Entry
@Component
struct Index {
  private homeControl: HomeControl = new HomeControl();

  onBackPress(): boolean { return this.homeControl.onBack(); }
  onPageShow(): void { this.homeControl.onShow(); }

  build() {
    Stack() {
      Home({ control: this.homeControl })
    }.width('100%').height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
        [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
  }
}
