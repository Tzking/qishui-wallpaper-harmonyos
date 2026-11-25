import { Wallpaper } from './Wallpaper';

export class CatalogState {
  items: Wallpaper[] = [];
  live: boolean = false;
  loading: boolean = true;
  error: boolean = false;
  hasMore: boolean = true;
  empty: boolean = false;
}

// Each channel owns its order. A live snapshot replaces a persisted seed once;
// subsequent DOM windows update existing IDs in place and append unseen IDs.
export class CatalogSession {
  private keys: string[] = [];
  private states: CatalogState[] = [];
  currentKey: string = '';
  private capacity: number = 2000;

  get(key: string, seed: Wallpaper[] = []): CatalogState {
    const index = this.keys.indexOf(key);
    if (index >= 0) { return this.states[index]; }
    const state = new CatalogState();
    seed.forEach((item: Wallpaper) => {
      if ((key.startsWith('search:') || item.category === key) && !state.items.some((entry: Wallpaper) => entry.id === item.id)) {
        state.items.push(item);
      }
    });
    this.keys.push(key);
    this.states.push(state);
    return state;
  }

  switch(key: string, seed: Wallpaper[] = []): CatalogState {
    this.currentKey = key;
    return this.get(key, seed);
  }

  merge(key: string, incoming: Wallpaper[], hasMore: boolean = true): CatalogState {
    const state = this.get(key);
    const previous = state.items;
    const merged: Wallpaper[] = state.live ? previous.slice() : [];
    incoming.forEach((item: Wallpaper) => {
      if (!item.id) { return; }
      const cached = previous.find((entry: Wallpaper) => entry.id === item.id);
      const next = new Wallpaper();
      next.id = item.id;
      next.title = item.title;
      next.thumbnail = item.thumbnail;
      next.url = item.url;
      next.category = item.category;
      next.width = item.width;
      next.height = item.height;
      next.originalUrl = item.originalUrl || (cached ? cached.originalUrl : '') || '';
      const index = merged.findIndex((entry: Wallpaper) => entry.id === next.id);
      if (index >= 0) { merged[index] = next; }
      else if (merged.length < this.capacity) { merged.push(next); }
    });
    state.items = merged;
    state.live = true;
    state.loading = false;
    state.error = false;
    state.empty = merged.length === 0;
    state.hasMore = hasMore && merged.length < this.capacity;
    return state;
  }

  reset(key: string): CatalogState {
    const index = this.keys.indexOf(key);
    const state = new CatalogState();
    if (index < 0) { this.keys.push(key); this.states.push(state); }
    else { this.states[index] = state; }
    return state;
  }

  cached(limit: number = 500): Wallpaper[] {
    const items: Wallpaper[] = [];
    this.states.forEach((state: CatalogState) => {
      state.items.forEach((item: Wallpaper) => {
        const index = items.findIndex((entry: Wallpaper) => entry.id === item.id && entry.category === item.category);
        if (index >= 0) { items[index] = item; }
        else { items.push(item); }
      });
    });
    return limit > 0 ? items.slice(-limit) : [];
  }
}
