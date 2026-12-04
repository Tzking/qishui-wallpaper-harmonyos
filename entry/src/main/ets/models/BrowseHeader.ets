export class BrowseHeaderScroll {
  private distance: number = 0;

  reset(): void { this.distance = 0; }

  shouldToggle(delta: number, source: ScrollSource, position: number, expanded: boolean): boolean {
    if (source !== ScrollSource.DRAG && source !== ScrollSource.OTHER_USER_INPUT) { return false; }
    if (expanded ? delta <= 0 : delta >= 0) {
      this.reset();
      return false;
    }
    this.distance += Math.abs(delta);
    return expanded ? this.distance >= 40 && position >= 40 : this.distance >= 24;
  }
}

export function solidAccent(color: string): string {
  return color.toUpperCase() === '#FF2442' ? '#C91D36' : color;
}

// Adaptive waterfall column count: driven purely by the usable width and the
// minimum card width, never by a stored manual column preference.
export function waterfallColumnCount(available: number, preferredWidth: number): number {
  const gap = 10;
  if (!Number.isFinite(available) || !Number.isFinite(preferredWidth) || preferredWidth <= 0) { return 1; }
  return Math.max(1, Math.min(8, Math.floor((Math.max(1, available) + gap) / (preferredWidth + gap))));
}

export function waterfallColumnsTemplate(available: number, preferredWidth: number): string {
  return '1fr '.repeat(waterfallColumnCount(available, preferredWidth)).trim();
}

export function preferredCardWidth(category: string, tab: number): number {
  if (tab === 0 && category === '电脑壁纸') { return 216; }
  if (tab === 0 && category === '头像') { return 128; }
  return 156;
}

export function solidAccentInk(color: string): string {
  const hex = solidAccent(color).slice(1);
  const red = linearChannel(parseInt(hex.slice(0, 2), 16));
  const green = linearChannel(parseInt(hex.slice(2, 4), 16));
  const blue = linearChannel(parseInt(hex.slice(4, 6), 16));
  return red * 0.2126 + green * 0.7152 + blue * 0.0722 > 0.179 ? '#000000' : '#FFFFFF';
}

function linearChannel(channel: number): number {
  const value = channel / 255;
  return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
}
