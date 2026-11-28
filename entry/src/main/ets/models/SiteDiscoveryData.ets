import { Wallpaper } from './Wallpaper';

export class DiscoveryControl {
  key: string = '';
  label: string = '';
  selected: boolean = false;
  disabled: boolean = false;
  thumbnail: string = '';
  // Bundled catalog controls carry the official /category route so the entry can
  // open results without depending on a live discover DOM.
  route: string = '';
}

export class DiscoveryGroup {
  key: string = '';
  label: string = '';
  all: DiscoveryControl = new DiscoveryControl();
  cards: DiscoveryControl[] = [];
}

export class DiscoveryFilter {
  key: string = '';
  label: string = '';
  options: DiscoveryControl[] = [];
}

export class DiscoveryItem extends Wallpaper {
  mediaKind: string = 'image';
  selected: boolean = false;
  saved: boolean = false;
  mediaUrl: string = '';
}

export class DiscoverySnapshot {
  ready: boolean = false;
  url: string = '';
  mode: string = '';
  signature: string = '';
  groups: DiscoveryGroup[] = [];
  channels: DiscoveryControl[] = [];
  filters: DiscoveryFilter[] = [];
  items: DiscoveryItem[] = [];
  hasMore: boolean = false;
  loading: boolean = false;
  empty: boolean = false;
  batch: boolean = false;
  batchCount: string = '';
  batchActions: DiscoveryControl[] = [];
  notice: string = '';
}

export class DiscoveryActionResult {
  ok: boolean = false;
  url: string = '';
  message: string = '';
}
