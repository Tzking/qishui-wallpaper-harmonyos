import { Home, HomeControl } from '../components/Home';
import { ImmersiveNavigation } from '../components/ImmersiveNavigation';

@Entry
@Component
struct ImmersiveIndex {
  private homeControl: HomeControl = new HomeControl();

  onBackPress(): boolean { return this.homeControl.onBack(); }
  onPageShow(): void { this.homeControl.onShow(); }

  build() {
    Stack() {
      Home({ control: this.homeControl, navigationShell: ImmersiveNavigation })
    }.width('100%').height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
        [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
  }
}
