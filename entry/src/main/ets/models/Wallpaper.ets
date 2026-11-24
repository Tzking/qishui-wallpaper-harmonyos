export class Wallpaper {
  id: string = '';
  title: string = '';
  thumbnail: string = '';
  // Canonical HTTPS detail-page URL on qishuibizhi.com, not a media ticket.
  url: string = '';
  // Exact publicly rendered full-size URL, retained only when it contains no query credentials.
  originalUrl: string = '';
  category: string = '';
  width: number = 0;
  height: number = 0;
}

export class AppSettings {
  accentColor: string = '#087F8C';
  themeMode: string = 'system';
  gridColumns: number = 2;
  adaptiveGrid: boolean = true;
  compactMode: boolean = false;
}
