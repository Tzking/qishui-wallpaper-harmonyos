// Executes the real video service/page scripts without network, device, or website downloads.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
import vm from 'node:vm';
const read = path => readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8');
const compile = text => stripTypeScriptTypes(text.replace(/^import .*;\r?\n/gm, '').replace(/export (class|interface)/g, '$1'), {mode:'transform'});
const SiteCatalog = new Function(compile(read('services/SiteCatalog.ets')) + '; return SiteCatalog;')();
const serviceJS = compile(read('services/SiteVideo.ets'));
const SiteVideo = new Function('SiteCatalog', serviceJS + '; return SiteVideo;')(SiteCatalog);
const thumb = 'https://a-ho-img.dtstatic.com/uploads/blog/202402/04/xDSWNZbXU2pd3Wv.jpeg';
const media = 'https://a-ho-img.dtstatic.com/uploads/blog/202402/04/oVSqVx9GsgWG4w2.mp4';
function dom(options = {}) {
  const clicks = []; let pauses = 0;
  const video = {poster:options.poster || thumb, hidden:false, getClientRects:()=>[{}], getAttribute:()=>options.src ?? media, pause:()=>pauses++};
  const button = {textContent:options.label || '下载视频', disabled:!!options.disabled, hidden:false, getClientRects:()=>[{}], getAttribute:()=>null, click:()=>clicks.push('download')};
  const dialog = {querySelector:()=>video, querySelectorAll:()=>[button]};
  const context = {URL, location:{href:options.page || 'https://qishuibizhi.com/'}, document:{querySelector:()=>options.noDialog ? null : dialog}, getComputedStyle:()=>({display:options.hidden ? 'none':'block',visibility:'visible'})};
  return {run:script=>vm.runInNewContext(script,context), clicks, pauses:()=>pauses};
}
test('read exact public mp4; pause official player; never use poster as source', () => {
  const page = dom();
  assert.deepEqual(JSON.parse(page.run(SiteVideo.inspectScript(thumb))), {matched:true,url:media});
  assert.equal(page.pauses(),1); assert.deepEqual(page.clicks,[]);
  assert.equal(SiteVideo.isPublicSource(thumb),false);
  assert.equal(SiteVideo.isPublicSource('https://c-ssl.dtstatic.com/uploads/blog_hw/202611/24/vDSBJVJQhd1bMvE.mp4'),true);
});
test('wrong card, hidden dialog and foreign origin never authorize video download', () => {
  for (const options of [{poster:thumb+'?id=other'},{hidden:true},{page:'https://evil.test/'},{noDialog:true}]) {
    const page = dom(options);
    assert.equal(JSON.parse(page.run(SiteVideo.inspectScript(thumb))).url,'');
    assert.equal(page.run(SiteVideo.actionScript(thumb)),'unmatched');
    assert.deepEqual(page.clicks,[]);
  }
});
test('exact observed hosts only; reject credentials, signatures and image URLs', () => {
  for (const src of [thumb,media.replace('https:','http:'),media.replace('a-ho-img.dtstatic.com','a-ho-img.dtstatic.com.evil.test'),media.replace('https://','https://u:p@'),media+'?token=secret',media+'?%73ignature=secret',media+'#fragment',media+'?X-Amz-Signature=secret']) {
    assert.equal(SiteVideo.isPublicSource(src),false,src);
    assert.equal(JSON.parse(dom({src}).run(SiteVideo.inspectScript(thumb))).url,'',src);
  }
});
test('benign public query retained exactly, thumbnail transforms do not change identity', () => {
  const src = media+'?version=2';
  const value = JSON.parse(dom({src,poster:thumb+'?width=400'}).run(SiteVideo.inspectScript(thumb+'?width=800')));
  assert.deepEqual(value,{matched:true,url:src}); assert.equal(SiteVideo.isPublicSource(src),true);
});
test('normal download video primary once; no guessed image/file secondary actions', () => {
  const page=dom(); assert.equal(page.run(SiteVideo.actionScript(thumb)),'submitted');
  assert.deepEqual(page.clicks,['download']);
  for (const label of ['下载文件','下载图片','下载壁纸','打开原文件']) {
    const other=dom({label}); assert.equal(other.run(SiteVideo.actionScript(thumb)),'action'); assert.deepEqual(other.clicks,[]);
  }
  const disabled=dom({disabled:true}); assert.equal(disabled.run(SiteVideo.actionScript(thumb)),'action'); assert.deepEqual(disabled.clicks,[]);
});
test('resolve reads matching dialog without clicking any download action', async () => {
  const page=dom(); const scripts=[];
  const result=await new SiteVideo().resolve({evaluate:async script=>{scripts.push(script); return page.run(script);},navigate:()=>assert.fail('no route navigation')},thumb);
  assert.equal(result.url,media); assert.equal(scripts.length,1); assert.deepEqual(page.clicks,[]);
});
test('request has one evaluation and never retries an unknown result', async () => {
  let calls=0;
  await assert.rejects(new SiteVideo().requestDownload({evaluate:async()=>{calls++; throw new Error('unknown click result');},navigate:()=>{},downloadSnapshot:()=>({})},thumb),/unknown click result/);
  assert.equal(calls,1);
});
test('cancel after an in-flight click prevents stale success and never retries', async () => {
  const service=new SiteVideo(); let complete; let calls=0;
  const pending=service.requestDownload({evaluate:()=>{calls++;return new Promise(resolve=>{complete=resolve;});},navigate:()=>{},downloadSnapshot:()=>({})},thumb);
  service.cancel(); complete('"submitted"'); assert.equal(await pending,false); assert.equal(calls,1);
});
const categoryUrl = 'https://qishuibizhi.com/category?kind=video&channel=phone&sort=recommend&tag=%E9%A3%8E%E6%99%AF';
function recoveryHarness({current='https://qishuibizhi.com/',targetPage=2,stale=false} = {}) {
  let now=0; let page=1; let opened=false; let scrolls=0; let navigations=[]; let checks=0;
  const RuntimeVideo = new Function('SiteCatalog','Date',serviceJS+'; return SiteVideo;')(SiteCatalog,{now:()=>now});
  const service = new RuntimeVideo(); service.pause=async()=>{now+=200;};
  const visible={hidden:false,getClientRects:()=>[{}],getAttribute:()=>null};
  const video={...visible,poster:thumb,getAttribute:()=>media,pause:()=>{}};
  const card={...visible,querySelectorAll:()=>[{currentSrc:page>=targetPage?thumb:thumb+'?other=1'}],querySelector:()=>({...visible,disabled:false,click:()=>{opened=true;}})};
  const location={href:current};
  const root={get scrollHeight(){return 1000;},set scrollTop(_value){scrolls++;page++;}};
  const context={URL,location,getComputedStyle:()=>({display:'block',visibility:'visible'}),document:{scrollingElement:root,
    querySelector:selector=>selector.includes('dialog.detail-modal')?(opened?{querySelector:()=>video}:null):selector.includes('.gallery-tabs')?{textContent:'视频'}:null,
    querySelectorAll:selector=>selector==='.wallpaper-card[data-kind="video"]'?[card]:[]}};
  const scripts=[];
  const control={navigate:url=>{navigations.push(url);location.href=url;page=1;},evaluate:async script=>{
    scripts.push(script);
    if(stale && script.includes('qishui-video: category') && ++checks===2) location.href=categoryUrl.replace('recommend','latest');
    const value=vm.runInNewContext(script,context);
    return typeof value==='string'?value:JSON.stringify(value);
  }};
  return {service,control,scripts,scrolls:()=>scrolls,navigations:()=>navigations,now:()=>now};
}
test('category recovery navigates the exact source and finds the same video on page two without quota actions', async () => {
  const h=recoveryHarness(); const result=await h.service.resolve(h.control,thumb,categoryUrl);
  assert.equal(result.url,media); assert.deepEqual(h.navigations(),[categoryUrl]); assert.equal(h.scrolls(),1);
  assert.ok(h.now()<24000); assert.ok(h.scripts.every(script=>!script.includes('qishui-video: download')));
});
test('same category restores older pages without reloading the route', async () => {
  const h=recoveryHarness({current:categoryUrl});
  assert.equal((await h.service.resolve(h.control,thumb,categoryUrl)).url,media);
  assert.deepEqual(h.navigations(),[]); assert.equal(h.scrolls(),1);
});
test('invalid source URLs cannot navigate and changing category filters aborts stale recovery', async () => {
  for(const bad of [categoryUrl.replace('qishuibizhi.com','evil.test'),categoryUrl.replace('video','image'),categoryUrl+'&token=abc',categoryUrl+'#old',categoryUrl+'&kind=video',categoryUrl.replace('https://','https://u:p@')]) {
    const h=recoveryHarness(); await assert.rejects(h.service.resolve(h.control,thumb,bad),/未找到/);
    assert.deepEqual(h.navigations(),[]); assert.equal(h.scrolls(),0);
  }
  const stale=recoveryHarness({current:categoryUrl,stale:true});
  await assert.rejects(stale.service.resolve(stale.control,thumb,categoryUrl),/分类已变化/);
  assert.deepEqual(stale.navigations(),[]); assert.equal(stale.scrolls(),0);
});
test('recovery stops on cancel before navigation or pagination', async () => {
  const h=recoveryHarness(); let finish;
  h.control.evaluate=()=>new Promise(resolve=>{finish=resolve;});
  const pending=h.service.resolve(h.control,thumb,categoryUrl); h.service.cancel();
  finish(JSON.stringify({matched:false,url:''})); await assert.rejects(pending,/已取消/);
  assert.deepEqual(h.navigations(),[]); assert.equal(h.scrolls(),0);
});
test('missing older video observes a 24 second deadline and at most ten pagination actions', async () => {
  const h=recoveryHarness({current:categoryUrl,targetPage:99});
  await assert.rejects(h.service.resolve(h.control,thumb,categoryUrl),/超时/);
  assert.ok(h.scrolls()<=10); assert.equal(h.now(),24000); assert.deepEqual(h.navigations(),[]);
});

test('native component keeps download user-triggered and observes delegate completion', () => {
  const component=read('components/NativeVideoPreview.ets');
  assert.match(component,/controls\(true\)\.autoPlay\(false\)/);
  assert.match(component,/objectFit\(ImageFit\.Contain\)/);
  assert.match(component,/\.onClick\(\(\) => this\.download\(\)\)/);
  assert.match(component,/observer\.waitBoundDownload/);
  assert.match(component,/downloadTask/);
  assert.match(component,/result\.state !== 'completed'/);
  assert.match(component,/\.onDisAppear\(\(\) => this\.stopPlayback\(\)\)/);
});
