@Observed
export class NavigationShellOptions {
  index: number = 0;
  dark: boolean = false;
  accentColor: string = '#087F8C';
  accentInk: string = '#FFFFFF';
  foreground: string = '#17212B';
  secondary: string = '#606B78';
  safeBottom: number = 0;
  width: number = 390;
  keyboardShown: boolean = false;
  onChange: (index: number) => void = () => {};
}

// Exported @Builder arguments are unwrapped by ArkUI's compiler. Keep the
// observed model nested in a plain holder so @ObjectLink receives its proxy.
export class NavigationShellContext {
  options: NavigationShellOptions = new NavigationShellOptions();
}
