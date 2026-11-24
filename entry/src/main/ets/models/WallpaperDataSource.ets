import { Wallpaper } from './Wallpaper';

// LazyForEach creates only the WaterFlow viewport and its small preload window.
// Keep append notifications granular so loading another page preserves scroll position.
export class WallpaperDataSource implements IDataSource {
  private data: Wallpaper[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return this.data.length; }
  getData(index: number): Wallpaper { return this.data[index]; }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) { this.listeners.push(listener); }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) { this.listeners.splice(index, 1); }
  }

  update(items: Wallpaper[]): void {
    const previous = this.data;
    const common = Math.min(previous.length, items.length);
    for (let i = 0; i < common; i++) {
      if (previous[i].id !== items[i].id) {
        this.data = items.slice();
        this.listeners.forEach((listener: DataChangeListener) => listener.onDataReloaded());
        return;
      }
    }
    this.data = previous.slice();
    for (let i = 0; i < common; i++) {
      const before = previous[i];
      const after = items[i];
      this.data[i] = after;
      if (before.thumbnail !== after.thumbnail || before.title !== after.title || before.url !== after.url ||
        before.width !== after.width || before.height !== after.height || before.category !== after.category) {
        this.listeners.forEach((listener: DataChangeListener) => listener.onDataChange(i));
      }
    }
    for (let i = previous.length; i < items.length; i++) {
      this.data.push(items[i]);
      this.listeners.forEach((listener: DataChangeListener) => listener.onDataAdd(i));
    }
    for (let i = previous.length - 1; i >= items.length; i--) {
      this.data.pop();
      this.listeners.forEach((listener: DataChangeListener) => listener.onDataDelete(i));
    }
  }
}
