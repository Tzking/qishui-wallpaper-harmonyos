// Both navigation shells and page footers share the same window-bottom geometry.
export class NavigationLayout {
  static readonly barHeight: number = 54;
  static readonly bottomGap: number = 35;
  static readonly contentGap: number = 17;

  static bottomMargin(safeBottom: number): number {
    return safeBottom + NavigationLayout.bottomGap;
  }

  static scrollInset(safeBottom: number): number {
    return NavigationLayout.bottomMargin(safeBottom) + NavigationLayout.barHeight + NavigationLayout.contentGap;
  }
}

@Observed
export class NavigationShellOptions {
  index: number = 0;
  dark: boolean = false;
  accentColor: string = '#FF2442';
  accentInk: string = '#FFFFFF';
  foreground: string = '#17212B';
  secondary: string = '#606B78';
  safeBottom: number = 0;
  width: number = 390;
  keyboardShown: boolean = false;
  onChange: (index: number) => void = () => {};
  onTabTap: (index: number) => void = () => {};
}

// Exported @Builder arguments are unwrapped by ArkUI's compiler. Keep the
// observed model nested in a plain holder so @ObjectLink receives its proxy.
export class NavigationShellContext {
  options: NavigationShellOptions = new NavigationShellOptions();
}
