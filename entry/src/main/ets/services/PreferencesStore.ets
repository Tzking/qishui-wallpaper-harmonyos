import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { AppSettings, Wallpaper } from '../models/Wallpaper';

const SETTINGS_STORE: string = 'qishui_v2_settings';
const FAVORITES_STORE: string = 'qishui_v2_favorites';
const CACHE_STORE: string = 'qishui_v2_cache';
const CHUNK_SIZE: number = 2048;
const MAX_CHUNKS: number = 2048;
const CACHE_LIMIT: number = 500;

export class PreferencesStore {
  // Serialize saves, including those from different UI components. A failed save
  // rejects its caller without blocking subsequent operations.
  private static pendingSave: Promise<void> = Promise.resolve();

  static async loadSettings(context: common.UIAbilityContext): Promise<AppSettings> {
    await PreferencesStore.pendingSave;
    try {
      const text = await PreferencesStore.readText(context, SETTINGS_STORE);
      if (text.length === 0) {
        return new AppSettings();
      }
      const parsed: AppSettings = JSON.parse(text) as AppSettings;
      const settings = PreferencesStore.normalizeSettings(parsed);
      if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed) &&
        parsed.defaultAccentVersion !== 1) {
        // Persist once; a subsequent explicit choice of the old blue must survive.
        // A storage failure must not discard the user's other valid settings.
        await PreferencesStore.queueSave(context, SETTINGS_STORE, JSON.stringify(settings)).catch(() => {});
      }
      return settings;
    } catch (_) {
      return new AppSettings();
    }
  }

  static async saveSettings(context: common.UIAbilityContext, settings: AppSettings): Promise<void> {
    const text = JSON.stringify(PreferencesStore.normalizeSettings(settings));
    return PreferencesStore.queueSave(context, SETTINGS_STORE, text);
  }

  static async loadFavorites(context: common.UIAbilityContext): Promise<Wallpaper[]> {
    await PreferencesStore.pendingSave;
    return PreferencesStore.loadItems(context, FAVORITES_STORE, false);
  }

  static async saveFavorites(context: common.UIAbilityContext, items: Wallpaper[]): Promise<void> {
    const text = JSON.stringify(PreferencesStore.normalizeItems(items, false));
    return PreferencesStore.queueSave(context, FAVORITES_STORE, text);
  }

  static async loadCachedWallpapers(context: common.UIAbilityContext): Promise<Wallpaper[]> {
    await PreferencesStore.pendingSave;
    return PreferencesStore.loadItems(context, CACHE_STORE, true);
  }

  static async saveCachedWallpapers(context: common.UIAbilityContext, items: Wallpaper[]): Promise<void> {
    const text = JSON.stringify(PreferencesStore.normalizeItems(items, true));
    return PreferencesStore.queueSave(context, CACHE_STORE, text);
  }

  private static normalizeSettings(source: AppSettings): AppSettings {
    const settings = new AppSettings();
    if (source === null || typeof source !== 'object' || Array.isArray(source)) {
      return settings;
    }
    if (typeof source.accentColor === 'string' && /^#[0-9a-fA-F]{6}$/.test(source.accentColor)) {
      settings.accentColor = source.defaultAccentVersion !== 1 && source.accentColor.toUpperCase() === '#0A59F7' ?
        settings.accentColor : source.accentColor;
    }
    if (source.themeMode === 'system' || source.themeMode === 'light' || source.themeMode === 'dark') {
      settings.themeMode = source.themeMode;
    }
    if (typeof source.gridColumns === 'number' && Number.isInteger(source.gridColumns) &&
      source.gridColumns >= 1 && source.gridColumns <= 4) {
      settings.gridColumns = source.gridColumns;
    }
    if (typeof source.adaptiveGrid === 'boolean') {
      settings.adaptiveGrid = source.adaptiveGrid;
    }
    if (typeof source.compactMode === 'boolean') {
      settings.compactMode = source.compactMode;
    }
    return settings;
  }

  private static normalizeItems(source: Wallpaper[], limited: boolean): Wallpaper[] {
    const result: Wallpaper[] = [];
    const seen: Set<string> = new Set<string>();
    if (!Array.isArray(source)) {
      return result;
    }
    for (let index = 0; index < source.length; index++) {
      if (limited && result.length >= CACHE_LIMIT) {
        break;
      }
      const item: Wallpaper = source[index];
      if (item === null || typeof item !== 'object' || Array.isArray(item) ||
        typeof item.url !== 'string' ||
        !/^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/i.test(item.url) ||
        item.url.length > 4096) {
        continue;
      }
      const normalized = new Wallpaper();
      normalized.url = item.url;
      normalized.id = typeof item.id === 'string' ? item.id.slice(0, 256) : '';
      normalized.title = typeof item.title === 'string' ? item.title.slice(0, 512) : '';
      normalized.category = typeof item.category === 'string' ? item.category.slice(0, 128) : '';
      normalized.thumbnail = typeof item.thumbnail === 'string' && /^https:\/\//i.test(item.thumbnail) &&
        item.thumbnail.length <= 4096 ? item.thumbnail : '';
      // Old favorites remain valid; only public, query-free media locations persist.
      normalized.originalUrl = typeof item.originalUrl === 'string' && item.originalUrl.length <= 4096 &&
        /^https:\/\/[a-z0-9.-]+(?::443)?\/[^?#]*$/i.test(item.originalUrl) ? item.originalUrl : '';
      normalized.width = PreferencesStore.dimension(item.width);
      normalized.height = PreferencesStore.dimension(item.height);
      const identity = normalized.id.length > 0 ? `id:${normalized.id}` : `url:${normalized.url}`;
      if (!seen.has(identity)) {
        seen.add(identity);
        result.push(normalized);
      }
    }
    return result;
  }

  private static dimension(value: number): number {
    return typeof value === 'number' && Number.isFinite(value) && value > 0 ? Math.floor(value) : 0;
  }

  private static async loadItems(context: common.UIAbilityContext, name: string,
    limited: boolean): Promise<Wallpaper[]> {
    try {
      const text = await PreferencesStore.readText(context, name);
      if (text.length === 0) {
        return [];
      }
      const parsed: Wallpaper[] = JSON.parse(text) as Wallpaper[];
      return PreferencesStore.normalizeItems(parsed, limited);
    } catch (_) {
      return [];
    }
  }

  private static queueSave(context: common.UIAbilityContext, name: string, text: string): Promise<void> {
    const operation: Promise<void> = PreferencesStore.pendingSave.then(() => {
      return PreferencesStore.writeText(context, name, text);
    });
    PreferencesStore.pendingSave = operation.catch(() => {});
    return operation;
  }

  // Avoid the Preferences per-value string limit: JSON is split into small
  // chunks. Two banks retain the previous snapshot until the new one is flushed.
  private static async writeText(context: common.UIAbilityContext, name: string, text: string): Promise<void> {
    if (text.length > CHUNK_SIZE * MAX_CHUNKS) {
      throw new Error('持久化数据过大，请减少收藏或缓存内容');
    }
    try {
      const store = await preferences.getPreferences(context, { name: name });
      const active = await store.get('active', 0);
      const target: number = active === 1 ? 0 : 1;
      const chunks: string[] = [];
      let offset = 0;
      while (offset < text.length) {
        let end = Math.min(offset + CHUNK_SIZE, text.length);
        const last = text.charCodeAt(end - 1);
        // Keep UTF-16 surrogate pairs together when Preferences encodes each
        // independent value as UTF-8 (wallpaper titles commonly include emoji).
        if (end < text.length && last >= 0xD800 && last <= 0xDBFF) { end--; }
        chunks.push(text.slice(offset, end));
        offset = end;
      }
      const count = chunks.length;
      if (count > MAX_CHUNKS) { throw new Error('持久化数据过大'); }
      const previousCountValue = await store.get(`bank_${target}_count`, 0);
      const previousCount = PreferencesStore.validCount(previousCountValue);
      for (let index = 0; index < count; index++) {
        await store.put(`bank_${target}_${index}`, chunks[index]);
      }
      for (let index = count; index < previousCount; index++) {
        await store.delete(`bank_${target}_${index}`);
      }
      await store.put(`bank_${target}_count`, count);
      await store.flush();
      await store.put('active', target);
      await store.flush();
    } catch (_) {
      throw new Error('本地数据保存失败，请稍后重试');
    }
  }

  private static validCount(value: preferences.ValueType): number {
    return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= MAX_CHUNKS ? value : 0;
  }

  private static async readText(context: common.UIAbilityContext, name: string): Promise<string> {
    const store = await preferences.getPreferences(context, { name: name });
    const active = await store.get('active', 0);
    if (active !== 0 && active !== 1) {
      return '';
    }
    const count = PreferencesStore.validCount(await store.get(`bank_${active}_count`, 0));
    let text: string = '';
    for (let index = 0; index < count; index++) {
      const chunk = await store.get(`bank_${active}_${index}`, '');
      if (typeof chunk !== 'string' || chunk.length === 0 || chunk.length > CHUNK_SIZE) {
        return '';
      }
      text += chunk;
    }
    return text;
  }
}
