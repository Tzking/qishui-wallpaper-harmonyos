import { UIAbility, Configuration, ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | undefined = undefined;
  private avoidAreaListener: (event: window.AvoidAreaOptions) => void = (event: window.AvoidAreaOptions) => {
    if (event.type === window.AvoidAreaType.TYPE_KEYBOARD) {
      AppStorage.setOrCreate('keyboardShown', event.area.bottomRect.height > 0);
    } else {
      this.updateSafeArea();
    }
  };

  private updateSafeArea(): void {
    const win = this.mainWindow;
    if (!win) { return; }
    try {
      const uiContext = win.getUIContext();
      const system = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const indicator = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const cutout = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      AppStorage.setOrCreate('safeTop', uiContext.px2vp(Math.max(system.topRect.height, cutout.topRect.height)));
      AppStorage.setOrCreate('safeBottom', uiContext.px2vp(Math.max(system.bottomRect.height, indicator.bottomRect.height, cutout.bottomRect.height)));
      AppStorage.setOrCreate('safeLeft', uiContext.px2vp(Math.max(system.leftRect.width, indicator.leftRect.width, cutout.leftRect.width)));
      AppStorage.setOrCreate('safeRight', uiContext.px2vp(Math.max(system.rightRect.width, indicator.rightRect.width, cutout.rightRect.width)));
    } catch (_) {}
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Enable inspection only for debug-signed builds on an authorized debug device.
    webview.WebviewController.setWebDebuggingAccess(this.context.applicationInfo.debug);
    const dark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate('systemDark', dark);
    AppStorage.setOrCreate('safeTop', 0);
    AppStorage.setOrCreate('safeBottom', 0);
    AppStorage.setOrCreate('safeLeft', 0);
    AppStorage.setOrCreate('safeRight', 0);
    AppStorage.setOrCreate('keyboardShown', false);
    try {
      this.mainWindow = windowStage.getMainWindowSync();
      this.mainWindow.setWindowBackgroundColor(dark ? '#101317' : '#F3F5F7');
      this.mainWindow.on('avoidAreaChange', this.avoidAreaListener);
      this.mainWindow.setWindowLayoutFullScreen(true).catch(() => {});
    } catch (_) {}
    // Load the UIDesignKit page only on systems that expose its actual component capability.
    const immersiveNavigation = deviceInfo.sdkApiVersion >= 23 &&
      canIUse('SystemCapability.UIDesign.HDSComponent.Core');
    const page = immersiveNavigation ? 'pages/ImmersiveIndex' : 'pages/Index';
    windowStage.loadContent(page).then(() => this.updateSafeArea()).catch(() => {
      if (immersiveNavigation) {
        windowStage.loadContent('pages/Index').then(() => this.updateSafeArea()).catch(() => {});
      }
    });
  }

  onForeground(): void {
    AppStorage.setOrCreate('foregroundTick', Date.now());
  }

  onWindowStageDestroy(): void {
    try { this.mainWindow?.off('avoidAreaChange', this.avoidAreaListener); } catch (_) {}
    this.mainWindow = undefined;
  }

  onConfigurationUpdate(configuration: Configuration): void {
    if (configuration.colorMode !== undefined) {
      AppStorage.setOrCreate('systemDark', configuration.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    }
    this.updateSafeArea();
  }
}
