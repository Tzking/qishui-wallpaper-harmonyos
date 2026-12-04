import { Wallpaper } from './Wallpaper';
import { DiscoveryItem } from './SiteDiscoveryData';

// Freezes the list order at the moment a detail opens. Navigation only moves
// inside this array, so a background feed refresh cannot reorder the images the
// visitor is swiping and the first/last entries never wrap around.
export class PreviewSequence {
  items: Wallpaper[] = [];
  index: number = -1;
  source: string = '';
  // A monotonically increasing generation; a late high-resolution result for an
  // older generation is discarded instead of replacing the current entry.
  generation: number = 0;
  total: number = 0;
  truncated: boolean = false;
}

export class PreviewSequenceState {
  items: Wallpaper[] = [];
  index: number = -1;
  total: number = 0;
  truncated: boolean = false;
}

export const PREVIEW_SEQUENCE_LIMIT: number = 200;

export function previewItemKey(item: Wallpaper): string {
  return `${item.id}\u0000${item.thumbnail}`;
}

export function cloneWallpaper(item: Wallpaper): Wallpaper {
  const copy = new Wallpaper();
  copy.id = item.id;
  copy.title = item.title;
  copy.thumbnail = item.thumbnail;
  copy.url = item.url;
  copy.originalUrl = item.originalUrl;
  copy.category = item.category;
  copy.width = item.width;
  copy.height = item.height;
  return copy;
}

export function toWallpaper(item: DiscoveryItem): Wallpaper {
  const copy = new Wallpaper();
  copy.id = item.id;
  copy.title = item.title;
  copy.thumbnail = item.thumbnail;
  copy.url = item.url;
  copy.originalUrl = item.originalUrl;
  copy.category = item.category;
  copy.width = item.width;
  copy.height = item.height;
  return copy;
}

export function previewItemMatches(candidate: Wallpaper, selected: Wallpaper): boolean {
  if (previewItemKey(candidate) === previewItemKey(selected)) { return true; }
  // Only fall back to thumbnail equality when one side has no stable id, so two
  // distinct entries that merely share a placeholder thumbnail stay distinct.
  return candidate.thumbnail.length > 0 && candidate.thumbnail === selected.thumbnail &&
    (candidate.id.length === 0 || selected.id.length === 0);
}

// Copies the ordered snapshot and resolves the entry the visitor tapped. Only
// entries that are valid wallpapers (a public HTTPS thumbnail and identity) keep
// their place; the selected item wins even if the same image appeared twice.
// The full list is deduped first and only then is a bounded window cut around
// the tapped entry, so a tap past the cap still keeps its neighbours on both
// sides instead of becoming an isolated item.
export function buildPreviewSequence(list: Wallpaper[], selected: Wallpaper,
  source: string): PreviewSequenceState {
  const seen: Set<string> = new Set<string>();
  const ordered: Wallpaper[] = [];
  let total = 0;
  let selectedSeen = false;
  for (const entry of list) {
    if (!entry || entry.thumbnail.length === 0) { continue; }
    total++;
    const key = previewItemKey(entry);
    if (seen.has(key)) { continue; }
    seen.add(key);
    const copy = cloneWallpaper(entry);
    if (!selectedSeen && previewItemMatches(entry, selected)) {
      copy.id = selected.id;
      copy.title = selected.title;
      copy.url = selected.url;
      copy.originalUrl = selected.originalUrl;
      copy.category = selected.category;
      copy.width = selected.width;
      copy.height = selected.height;
      copy.thumbnail = selected.thumbnail;
      selectedSeen = true;
    }
    ordered.push(copy);
  }
  let index = -1;
  if (selectedSeen) {
    for (let i = 0; i < ordered.length; i++) {
      if (previewItemMatches(ordered[i], selected) && ordered[i].id === selected.id &&
        ordered[i].thumbnail === selected.thumbnail) { index = i; break; }
    }
    if (index < 0) {
      for (let i = 0; i < ordered.length; i++) {
        if (previewItemMatches(ordered[i], selected)) { index = i; break; }
      }
    }
  }
  const state = new PreviewSequenceState();
  if (index < 0) {
    // The selected image is not in the current window (e.g. it was filtered out
    // of a favourites/search list). Keep it as the only entry so the detail still
    // renders the tapped image without inventing neighbours.
    state.items.push(cloneWallpaper(selected));
    state.index = 0;
  } else if (ordered.length <= PREVIEW_SEQUENCE_LIMIT) {
    state.items = ordered;
    state.index = index;
  } else {
    // Centre the bounded window on the tapped entry, clamped to the list ends so
    // neighbours are preserved in both directions at every position.
    const half: number = Math.floor(PREVIEW_SEQUENCE_LIMIT / 2);
    let start: number = index - half;
    if (start < 0) { start = 0; }
    const maxStart: number = ordered.length - PREVIEW_SEQUENCE_LIMIT;
    if (start > maxStart) { start = maxStart; }
    state.items = ordered.slice(start, start + PREVIEW_SEQUENCE_LIMIT);
    state.index = index - start;
  }
  state.total = total;
  state.truncated = total > state.items.length;
  return state;
}

// Clamped neighbour; returns -1 at either boundary so paging never wraps.
export function previewNeighbour(index: number, delta: number, length: number): number {
  if (!Number.isInteger(index) || !Number.isInteger(delta) || length <= 0) { return -1; }
  const next = index + delta;
  if (next < 0 || next >= length) { return -1; }
  return next;
}
