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
  // Main red sampled from the official /logo.png (RGB 255, 36, 66).
  accentColor: string = '#FF2442';
  // A one-time migration distinguishes the old default from a later chosen blue.
  defaultAccentVersion: number = 1;
  themeMode: string = 'system';
  gridColumns: number = 2;
  adaptiveGrid: boolean = true;
  compactMode: boolean = false;
}
