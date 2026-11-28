import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
const source = readFileSync(new URL('../entry/src/main/ets/components/NativeCategoryPage.ets', import.meta.url), 'utf8');
test('results header drops every result filter control yet keeps back, count, search and batch', () => {
  // No result-filter UI survives anywhere: no filter rows, clear action or expand toggle.
  assert.doesNotMatch(source, /清空筛选/);
  assert.doesNotMatch(source, /展开筛选|收起筛选/);
  assert.doesNotMatch(source, /private Filter\(|private FilterPanel\(/);
  assert.doesNotMatch(source, /toggleFilters|setFiltersExpanded|observeFilterScroll|filterScroll|filterExpanded/);
  // The results toolbar is one row: back, count, search and the batch-download toggle.
  const start = source.indexOf("if (this.snapshot.mode === 'results') {");
  const end = source.indexOf('} else {', start);
  const header = source.slice(start, end);
  assert.equal((header.match(/Row\(\{ space: 8 \}\)/g) || []).length, 1, 'results keep exactly one top row');
  assert.match(header, /Button\('‹ 分类'\)[\s\S]*?accessibilityText\('返回分类'\)[\s\S]*?Text\(`\$\{this\.items\.length\} 项`\)[\s\S]*?Button\('搜索'\)[\s\S]*?Button\(this\.snapshot\.batch \? '取消' : '批量下载'\)[\s\S]*?\.onClick\(\(\) => this\.batchEntry\(\)\)\s*\}\.width\('100%'\)\.height\(38\)/);
  // Back returns to the category entry so another category can be opened.
  assert.match(header, /this\.navigate\(SiteDiscovery\.OVERVIEW_URL\)/);
});
test('card favorite is a centered vector glyph in a fixed hot zone, resolution is a separate full-text pill', () => {
  const card = source.slice(source.indexOf('  private Card('), source.indexOf('  private Footer('));
  // Favorite: circle button with a centered heart glyph, fixed 44 vp target and a readable name.
  assert.match(card, /Button\(\{ type: ButtonType\.Circle \}\) \{\s*Stack\(\{ alignContent: Alignment\.Center \}\) \{\s*SymbolGlyph\(item\.saved \? \$r\('sys\.symbol\.heart_fill'\) : \$r\('sys\.symbol\.heart'\)\)/);
  assert.match(card, /\.width\(44\)\.height\(44\)/);
  assert.match(card, /accessibilityText\(item\.saved \? '取消收藏' : '收藏壁纸'\)/);
  assert.match(card, /\.position\(\{ right: 8, top: 8 \}\)/);
  // Media kind and resolution are separate pills, each sized by its own text.
  const titleAt = card.indexOf('Text(item.title ||');
  const badgesAt = card.indexOf('Row({ space: 6 }) {', titleAt);
  assert.ok(titleAt > 0 && badgesAt > titleAt, 'badges overlay the title strip');
  const badges = card.slice(badgesAt);
  assert.match(badges, /if \(item\.mediaKind === 'video'\) \{\s*Text\('▶ 视频'\)[\s\S]*?\.borderRadius\(7\)\.backgroundColor\('#77000000'\)/);
  assert.match(badges, /Text\(`\$\{item\.width\} × \$\{item\.height\}`\)[\s\S]*?\.maxLines\(1\)[\s\S]*?\.borderRadius\(7\)\.backgroundColor\('#77000000'\)/);
  // The resolution text is never ellipsized or width-capped inside a shared pill.
  const resolution = badges.slice(badges.indexOf('item.width > 0'));
  assert.doesNotMatch(resolution, /textOverflow|constraintSize|maxWidth/);
  assert.match(badges, /\.position\(\{ left: 0, bottom: 0 \}\)/);
  assert.match(badges, /hitTestBehavior\(HitTestMode\.None\)/);
  assert.doesNotMatch(card, /position\(\{ left: 0, top: 0 \}\)/, 'badges never compete with the favorite corner');
});
test('results keep pagination and return-to-top while dropping the filter-driven scroll collapse', () => {
  const build = source.slice(source.indexOf('build() {'));
  assert.match(build, /WaterFlow\(\{ scroller: this\.scroller, footer: this\.Footer \}\)/);
  assert.match(source, /private async loadMore\(\): Promise<void>/);
  assert.match(source, /Button\(this\.working \? '正在加载…' : '加载更多'\)/);
  assert.match(source, /private scrollTopChanged\(\): void[\s\S]*?this\.categoryScroller\(\)\.scrollTo\(\{ xOffset: 0, yOffset: 0 \}\)/);
  assert.doesNotMatch(build, /onWillScroll|onReachStart/);
});