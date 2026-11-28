import { DiscoveryControl, DiscoveryGroup, DiscoverySnapshot } from './SiteDiscoveryData';

// Bundled fallback for the public /discover category entry. Labels, groups and
// the official tag codes below are copied from the site's public DOM capture
// (tools/research-v2/site-discovery-live-227.json and classify-complete-227.json),
// so the entry renders before any network response. Remote metadata may replace
// the route list in the background, but the packaged cover files stay local.
class BundledTag {
  label: string = '';
  tag: string = '';
  coverIndex: number = 0;

  constructor(label: string, tag: string, coverIndex: number) {
    this.label = label;
    this.tag = tag;
    this.coverIndex = coverIndex;
  }
}

class BundledGroup {
  label: string = '';
  kind: string = '';
  channel: string = '';
  tags: BundledTag[] = [];

  constructor(label: string, kind: string, channel: string, tags: BundledTag[]) {
    this.label = label;
    this.kind = kind;
    this.channel = channel;
    this.tags = tags;
  }
}

export class CategoryCatalog {
  static readonly ORIGIN: string = 'https://qishuibizhi.com';

  static route(kind: string, channel: string, tag: string): string {
    const base = `${CategoryCatalog.ORIGIN}/category?kind=${kind}&channel=${channel}&sort=recommend`;
    return tag.length > 0 ? `${base}&tag=${encodeURIComponent(tag)}` : base;
  }

  private static groups(): BundledGroup[] {
    const result: BundledGroup[] = [];
    result.push(new BundledGroup('视频', 'video', 'phone', [
      new BundledTag('二次元', '二次元', 0),
      new BundledTag('美女', '美女', 1),
      new BundledTag('风景', '风景', 2),
      new BundledTag('治愈', '治愈', 3)
    ]));
    result.push(new BundledGroup('手机壁纸', 'image', 'phone', [
      new BundledTag('二次元', '二次元', 4),
      new BundledTag('风景', '自然风光', 5),
      new BundledTag('游戏', '游戏', 6),
      new BundledTag('明星美女', '人物', 7),
      new BundledTag('插画', '插画', 8),
      new BundledTag('星空', '浩瀚星空', 9),
      new BundledTag('创意设计', '创意设计', 10),
      new BundledTag('影视', '影视', 11),
      new BundledTag('城市', '城市', 12),
      new BundledTag('生活', '生活', 13),
      new BundledTag('车', '车', 14),
      new BundledTag('体育', '体育运动', 15)
    ]));
    // The official /category brand row lists 11 tags (see classify-complete-227.json).
    // The first six have licensed official thumbnails; the rest (31-35) use our own
    // generated abstract placeholders because the official images stay unreused.
    result.push(new BundledGroup('厂商', 'brand', 'phone', [
      new BundledTag('苹果', 'APPLE', 16),
      new BundledTag('小米', 'XIAOMI', 17),
      new BundledTag('华为', 'HUAWEI', 18),
      new BundledTag('Oppo', 'OPPO', 19),
      new BundledTag('Vivo', 'VIVO', 20),
      new BundledTag('一加', 'ONEPLUS', 21),
      new BundledTag('Realme', 'REALME', 22),
      new BundledTag('魅族', 'MEIZU', 23),
      new BundledTag('索尼', 'SONY', 24),
      new BundledTag('三星', 'SAMSUNG', 25),
      new BundledTag('安卓', 'ANDROID', 26)
    ]));
    result.push(new BundledGroup('电脑壁纸', 'wide', 'desktop', [
      new BundledTag('二次元', '二次元', 27),
      new BundledTag('风景', '自然风光', 28),
      new BundledTag('游戏', '游戏', 29),
      new BundledTag('明星美女', '人物', 30),
      new BundledTag('插画', '插画', 31),
      new BundledTag('星空', '浩瀚星空', 32),
      new BundledTag('创意设计', '创意设计', 33),
      new BundledTag('影视', '影视', 34),
      new BundledTag('城市', '城市', 35)
    ]));
    return result;
  }

  static routeFor(label: string, kind: string, channel: string, tag: string): string {
    if (label.length === 0) { return CategoryCatalog.route(kind, channel, tag); }
    const groups = CategoryCatalog.groups();
    for (let index = 0; index < groups.length; index++) {
      const group = groups[index];
      if (group.label !== label) { continue; }
      for (let sub = 0; sub < group.tags.length; sub++) {
        if (group.tags[sub].label === tag) {
          return CategoryCatalog.route(group.kind, group.channel, group.tags[sub].tag);
        }
      }
      return CategoryCatalog.route(kind || group.kind, channel || group.channel, tag);
    }
    return CategoryCatalog.route(kind, channel, tag);
  }

  // Keys keep the same shape the remote DOM extractor emits, so merged snapshots
  // keep stable ForEach identities across a background refresh.
  static overview(): DiscoverySnapshot {
    const snapshot = new DiscoverySnapshot();
    const groups = CategoryCatalog.groups();
    snapshot.mode = 'overview';
    snapshot.ready = true;
    snapshot.url = `${CategoryCatalog.ORIGIN}/discover?discover=category`;
    snapshot.signature = `bundled:${groups.length}`;
    for (let index = 0; index < groups.length; index++) {
      const group = groups[index];
      const built = new DiscoveryGroup();
      built.key = `group:${index}`;
      built.label = group.label;
      built.all.key = `all:${index}`;
      built.all.label = '查看全部';
      built.all.route = CategoryCatalog.route(group.kind, group.channel, '');
      for (let sub = 0; sub < group.tags.length; sub++) {
        const tag = group.tags[sub];
        const control = new DiscoveryControl();
        control.key = `category:${index}:${sub}`;
        control.label = tag.label;
        control.route = CategoryCatalog.route(group.kind, group.channel, tag.tag);
        built.cards.push(control);
      }
      snapshot.groups.push(built);
    }
    return snapshot;
  }

  static cover(groupKey: string, cardKey: string): Resource {
    const cover = CategoryCatalog.coverIndex(cardKey);
    switch (cover) {
      case 0: return $r('app.media.category_tag_00');
      case 1: return $r('app.media.category_tag_01');
      case 2: return $r('app.media.category_tag_02');
      case 3: return $r('app.media.category_tag_03');
      case 4: return $r('app.media.category_tag_04');
      case 5: return $r('app.media.category_tag_05');
      case 6: return $r('app.media.category_tag_06');
      case 7: return $r('app.media.category_tag_07');
      case 8: return $r('app.media.category_tag_08');
      case 9: return $r('app.media.category_tag_09');
      case 10: return $r('app.media.category_tag_10');
      case 11: return $r('app.media.category_tag_11');
      case 12: return $r('app.media.category_tag_12');
      case 13: return $r('app.media.category_tag_13');
      case 14: return $r('app.media.category_tag_14');
      case 15: return $r('app.media.category_tag_15');
      case 16: return $r('app.media.category_tag_16');
      case 17: return $r('app.media.category_tag_17');
      case 18: return $r('app.media.category_tag_18');
      case 19: return $r('app.media.category_tag_19');
      case 20: return $r('app.media.category_tag_20');
      case 21: return $r('app.media.category_tag_21');
      case 22: return $r('app.media.category_tag_22');
      case 23: return $r('app.media.category_tag_23');
      case 24: return $r('app.media.category_tag_24');
      case 25: return $r('app.media.category_tag_25');
      case 26: return $r('app.media.category_tag_26');
      case 27: return $r('app.media.category_tag_27');
      case 28: return $r('app.media.category_tag_28');
      case 29: return $r('app.media.category_tag_29');
      case 30: return $r('app.media.category_tag_30');
      case 31: return $r('app.media.category_tag_31');
      case 32: return $r('app.media.category_tag_32');
      case 33: return $r('app.media.category_tag_33');
      case 34: return $r('app.media.category_tag_34');
      case 35: return $r('app.media.category_tag_35');
      default: return groupKey === 'group:3' ? $r('app.media.category_prism') : $r('app.media.category_tag_00');
    }
  }

  private static coverIndex(cardKey: string): number {
    const parts = cardKey.split(':');
    if (parts.length !== 3) { return -1; }
    const group = Number(parts[1]);
    const sub = Number(parts[2]);
    if (!Number.isInteger(group) || !Number.isInteger(sub) || group < 0 || sub < 0) { return -1; }
    let offset: number = 0;
    const sizes: number[] = [4, 12, 11, 9];
    for (let index = 0; index < group && index < sizes.length; index++) { offset += sizes[index]; }
    return sub < sizes[group] ? offset + sub : -1;
  }
}