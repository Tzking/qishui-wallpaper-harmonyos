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
