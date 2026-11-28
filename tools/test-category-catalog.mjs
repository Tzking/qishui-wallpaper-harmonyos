import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
const read = p => readFileSync(new URL(`../entry/src/main/ets/${p}`, import.meta.url), 'utf8');
const plain = s => stripTypeScriptTypes(s.replace(/^import .*;\s*$/gm, '').replace(/export /g, ''), { mode: 'transform' });
function catalog() {
  const code = plain(read('models/Wallpaper.ets')) + plain(read('models/SiteDiscoveryData.ets')) + plain(read('models/CategoryCatalog.ets'));
  const r = n => ({ media: n });
  return new Function('$r', code + '; return CategoryCatalog;')(r);
}
test('bundled catalog exposes four groups, all official tags and per-tag local covers', () => {
  const C = catalog();
  const overview = C.overview();
  assert.deepEqual(overview.groups.map(g => g.label), ['视频', '手机壁纸', '厂商', '电脑壁纸']);
  assert.deepEqual(overview.groups.map(g => g.cards.length), [4, 12, 11, 9]);
  assert.equal(overview.ready, true);
  assert.equal(overview.mode, 'overview');
  // Every packaged card resolves to its own bundled cover resource, never remote.
  const covers = new Set();
  overview.groups.forEach((g) => g.cards.forEach((c) => {
    const cover = C.cover(g.key, c.key);
    assert.match(cover.media, /^app\.media\.category_tag_\d\d$/);
    covers.add(cover.media);
    // Routes use the official /category query the site's own buttons open.
    assert.match(c.route, /^https:\/\/qishuibizhi\.com\/category\?kind=(video|image|brand|wide)&channel=(phone|desktop)&sort=recommend(&tag=[^&]+)?$/);
  }));
  assert.equal(covers.size, 36, 'each tag has a distinct local cover asset');
  // Brand tags beyond the six licensed official thumbnails fall back to packaged placeholders.
  assert.deepEqual(overview.groups[2].cards.map(c => c.label),
    ['苹果', '小米', '华为', 'Oppo', 'Vivo', '一加', 'Realme', '魅族', '索尼', '三星', '安卓']);
  assert.deepEqual(C.cover('group:2', 'category:2:6'), { media: 'app.media.category_tag_22' });
  assert.deepEqual(C.cover('group:3', 'category:3:8'), { media: 'app.media.category_tag_35' });
});
test('routeFor resolves a bundled tag label to the official category route', () => {
  const C = catalog();
  assert.equal(C.routeFor('手机壁纸', 'image', 'phone', '星空'),
    'https://qishuibizhi.com/category?kind=image&channel=phone&sort=recommend&tag=%E6%B5%A9%E7%80%9A%E6%98%9F%E7%A9%BA');
  assert.equal(C.routeFor('', 'brand', 'phone', 'APPLE'),
    'https://qishuibizhi.com/category?kind=brand&channel=phone&sort=recommend&tag=APPLE');
});
