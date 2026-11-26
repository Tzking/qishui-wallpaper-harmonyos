import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const read = path => readFileSync(new URL(`../entry/src/main/ets/${path}`, import.meta.url), 'utf8');
const plain = source => stripTypeScriptTypes(source.replace(/^import .*;\s*$/gm, '').replace(/export /g, ''), { mode: 'transform' });
function harness() {
  let clock = 1000;
  const intervals = new Map(); let nextInterval = 0;
  class Scroller {
    offset = 0;
    currentOffset() { return { xOffset: 0, yOffset: this.offset }; }
    scrollTo({ yOffset }) { this.offset = yOffset; }
  }
  const prefix = read('components/NativeCategoryPage.ets').split('  @Builder')[0]
    .replace(/^import .*;\s*$/gm, '').replace(/@\w+(?:\('[^']*'\))?\s*/g, '')
    .replace('export struct NativeCategoryPage', 'class NativeCategoryPage') + '\n}';
  const code = plain(read('models/Wallpaper.ets')) + plain(read('models/SiteDiscoveryData.ets')) +
    plain(read('services/SiteCatalog.ets')) + plain(read('services/SiteDiscovery.ets')) + plain(prefix);
  const ScrollSource = { DRAG: 0, FLING: 1, OTHER_USER_INPUT: 3, SCROLLER: 6 };
  const Page = new Function('Scroller', 'ScrollSource', 'Date', 'setInterval', 'clearInterval', `${code};return NativeCategoryPage;`)(
    Scroller, ScrollSource, { now: () => clock }, callback => { const id = ++nextInterval; intervals.set(id, callback); return id; }, id => intervals.delete(id));
  const page = new Page(); const routes = []; const scripts = [];
  let snapshot = { ready: true, url: 'https://qishuibizhi.com/category?kind=image&channel=phone&sort=recommend', mode: 'results', signature: 'a', items: [], groups: [], channels: [], filters: [], batch: false, batchActions: [], hasMore: true, notice: '' };
  page.bridge = { currentUrl: () => snapshot.url, navigate: url => routes.push(url), evaluate: async script => { scripts.push(script); return JSON.stringify(snapshot); } };
  return { page, Page, routes, scripts, intervals, tick: value => { clock += value; }, setSnapshot: value => { snapshot = value; }, snapshot: () => snapshot };
}
const item = id => ({ id, thumbnail: `https://cdn.example/${id}.jpg`, title: id, url: 'https://qishuibizhi.com/category?kind=image&channel=phone&sort=recommend', width: 1000, height: 2000, mediaKind: 'image', selected: false, saved: false });

test('resuming the same category keeps its live DOM and loaded pages instead of navigating again', async () => {
  const h = harness(); const { page } = h;
  page.route = h.snapshot().url; page.active = true; page.alive = true;
  page.activationChanged(); await Promise.resolve();
  assert.deepEqual(h.routes, []); assert.equal(h.scripts.length, 1, 'only closes a public detail dialog');
  assert.equal(h.intervals.size, 1);
  page.blocked = true; page.resumeChanged(); assert.equal(h.routes.length, 0);
  page.blocked = false; page.resumeChanged(); await Promise.resolve();
  assert.equal(h.routes.length, 0); assert.equal(h.intervals.size, 1, 'replaces the observer rather than duplicating it');
  page.aboutToDisappear(); assert.equal(h.intervals.size, 0);
});

test('category remount restores the loaded prefix and saved scroll position', () => {
  const h = harness(); const { page } = h;
  page.route = h.snapshot().url; page.resultUrl = page.route; page.items = [item('first'), item('later')];
  page.snapshot = h.snapshot(); page.scroller.offset = 1800; page.aboutToDisappear();
  const remounted = new h.Page();
  assert.equal(remounted.route, page.route); assert.deepEqual(remounted.items.map(value => value.id), ['first', 'later']);
  assert.equal(remounted.resultUrl, page.route);
});

test('same-result overlapping DOM windows append without moving the first item and apply checkbox state changes', async () => {
  const h = harness(); const { page } = h; page.active = true; page.alive = true;
  page.loading = false; page.resultUrl = h.snapshot().url; page.items = [item('a'), item('b')];
  h.setSnapshot({ ...h.snapshot(), signature: 'new-page', items: [item('b'), item('c')] });
  await page.collect(); await page.collect();
  assert.deepEqual(page.items.map(value => value.id), ['a', 'b', 'c']);
  h.setSnapshot({ ...h.snapshot(), signature: 'checkbox-change', batch: true, items: [{ ...item('b'), selected: true }, item('c')] });
  await page.collect(); await page.collect();
  assert.equal(page.items[1].selected, true); assert.equal(page.snapshot.batch, true);
  assert.deepEqual(page.items.map(value => value.id), ['a', 'b', 'c']);
});

test('active category capacity retains its first 2000 items and does not recycle the visible head', async () => {
  const h = harness(); const { page } = h; page.active = true; page.alive = true; page.loading = false;
  page.resultUrl = h.snapshot().url; page.items = Array.from({ length: 2000 }, (_, index) => item(`old-${index}`));
  h.setSnapshot({ ...h.snapshot(), signature: 'over-capacity', items: [item('new-last')] });
  await page.collect(); await page.collect();
  assert.equal(page.items.length, 2000); assert.equal(page.items[0].id, 'old-0'); assert.equal(page.items.at(-1).id, 'old-1999');
});

test('downward browsing collapses filters and manual expand survives inertia and upward scroll', () => {
  const { page } = harness();
  page.observeFilterScroll(500, 6); // Scroller API restoration
  page.observeFilterScroll(20, 0); // drag
  page.observeFilterScroll(-5, 0);
  page.observeFilterScroll(20, 0);
  assert.equal(page.filterExpanded, true);
  page.observeFilterScroll(12, 0);
  assert.equal(page.filterExpanded, false);
  page.toggleFilters();
  page.observeFilterScroll(200, 1); // inertial fling
  page.observeFilterScroll(-200, 0);
  assert.equal(page.filterExpanded, true);
});

test('return to top resets the active category scroller and its saved position', () => {
  const { page, Page } = harness();
  page.active = true;
  page.snapshot.mode = 'results';
  page.scroller.offset = 1800;
  page.aboutToDisappear();
  page.scrollTopChanged();
  assert.equal(page.scroller.offset, 0);
  const remounted = new Page();
  remounted.scroller.offset = 1800;
  remounted.restoreCategoryScroll();
  assert.equal(remounted.scroller.offset, 0);
  remounted.active = true;
  remounted.snapshot.mode = 'overview';
  remounted.overviewScroller.offset = 120;
  remounted.scrollTopChanged();
  assert.equal(remounted.overviewScroller.offset, 0);
});

test('batch observation reports a new start failure and keeps a fixed total deadline', () => {
  const h = harness(); const { page } = h;
  page.batchDownloadPending = true; page.batchBaseline = 4; page.batchBaselineAttempt = 8;
  page.batchStartDeadline = 16000; page.batchDeadline = 181000;
  let state = { state: 'downloading', serial: 5, attempt: 9, total: 1000, percent: 25 };
  page.bridge.downloadSnapshot = () => state;
  page.observeBatchDownload(); assert.equal(page.batchDownloadPending, true); assert.equal(page.batchDeadline, 181000);
  h.tick(181000); page.observeBatchDownload(); assert.equal(page.batchDownloadPending, false);
  page.batchDownloadPending = true; page.batchDeadline = 400000;
  state = { state: 'failed', serial: 4, attempt: 9, failure: 'Download could not start' };
  page.observeBatchDownload(); assert.equal(page.batchDownloadPending, false); assert.equal(page.notice, state.failure);
});
