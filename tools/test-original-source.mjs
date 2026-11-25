// Executes the actual ArkTS service and generated page scripts; DOM/ArkUI are explicit harness boundaries.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import vm from 'node:vm';
import { test } from 'node:test';
const root = '../entry/src/main/ets/';
const read = p => readFileSync(new URL(root + p, import.meta.url), 'utf8');
const catalogJS = stripTypeScriptTypes(read('services/SiteCatalog.ets').replace(/export class/g, 'class'), {mode:'transform'});
const SiteCatalog = new Function(`${catalogJS}; return SiteCatalog;`)();
const searchJS = stripTypeScriptTypes(read('services/SiteSearch.ets').replace(/^import .*;\r?\n/gm, '').replace(/export class/g, 'class'), {mode:'transform'});
const SiteSearch = new Function('SiteCatalog', `${searchJS}; return SiteSearch;`)(SiteCatalog);
const sourceJS = stripTypeScriptTypes(read('services/OriginalSource.ets').replace(/^import .*;\r?\n/gm, '').replace(/export (class|interface)/g, '$1'), {mode:'transform'});
function runtime(timers = {setTimeout, clearTimeout}) {
  let now = 1000;
  const classes = new Function('SiteCatalog','SiteSearch','Date','setTimeout','clearTimeout', `${sourceJS}; return {OriginalSource, OriginalSourceResult};`)(SiteCatalog, SiteSearch, {now:()=>now}, timers.setTimeout, timers.clearTimeout);
  const service = new classes.OriginalSource();
  service.pause = async () => { now += 200; };
  return {...classes, service, tick:ms=>{now+=ms;}, now:()=>now};
}
const {OriginalSource} = runtime();
const thumb = 'https://cdn.example.test/wallpaper.jpeg?resize=400';
const fullUrl = 'https://cdn.example.test/wallpaper.jpeg?format=jpeg&quality=100';
function dom(options={}) {
  const clicks=[];
  const full = {src:fullUrl,currentSrc:fullUrl,complete:true,naturalWidth:1440,naturalHeight:2560,hidden:false,getClientRects:()=>[{}],...options.full};
  const thumbNode = options.noThumb ? null : {src:thumb,currentSrc:thumb};
  const button = (text,extra={})=>({textContent:text,disabled:false,getClientRects:()=>[{}],click(){clicks.push(this.textContent);},...extra});
  const primary = options.primary === false ? [] : [button(options.primary || '下载壁纸')];
  const secondary = options.ready ? [button('下载文件'),button('打开原文件')] : options.openOnly ? [button('打开原文件')] : [];
  const cardButton=button('card');
  const stripImage={src:options.stripSrc||thumb,currentSrc:options.stripSrc||thumb};
  const stripButton={getAttribute:name=>name==='aria-current'?'true':null,querySelector:()=>stripImage};
  const dialog={querySelector(selector){return selector.includes('progressive-full')?full:selector.includes('progressive-thumb')?thumbNode:selector==='.detail-meta'?{textContent:options.meta||'分辨率 1440 × 2560 文件大小 3 MB'}:selector.includes('detail-thumbnail')&&selector.includes('img')&&options.filmstrip?stripImage:selector.includes('detail-thumbnail')&&options.filmstrip?stripButton:selector==='.detail-position'?{textContent:'1 / 1'}:null;},querySelectorAll(selector){return selector.includes('save-options')?secondary:selector.includes('detail-actions')?primary:selector.includes('detail-thumbnail')&&options.filmstrip?[stripButton]:[];}};
  const card={querySelector(selector){return selector==='img'?{src:options.cardSrc||thumb,currentSrc:options.cardSrc||thumb}:selector==='.card-image-button'?cardButton:null;}};
  const context={URL,location:{protocol:'https:',hostname:'qishuibizhi.com',href:'https://qishuibizhi.com/'},getComputedStyle:()=>({display:options.hidden?'none':'block',visibility:'visible'}),document:{querySelector:()=>options.noDialog?null:dialog,querySelectorAll:()=>[card]}};
  return {context,clicks,full,primary:primary[0],secondary,run:script=>vm.runInNewContext(script,context)};
}
test('inspect retains exact currentSrc query and uses natural original dimensions',()=>{
  const page=dom({full:{src:'https://cdn.example.test/wallpaper.jpeg?fallback=1'}});
  assert.deepEqual(JSON.parse(page.run(OriginalSource.inspectScript(thumb))),{url:fullUrl,matched:true});
});
test('loaded full image identifies target after progressive thumb has been removed',()=>{
  const page=dom({noThumb:true});
  assert.equal(JSON.parse(page.run(OriginalSource.inspectScript(thumb))).url,fullUrl);
});
test('public current filmstrip thumbnail identifies a full image with a different pathname',()=>{
 const target='https://hbimg.huaban.com/abcdef_fw480webp';const original='https://hbimg.huaban.com/abcdef';
 const result=JSON.parse(dom({noThumb:true,filmstrip:true,stripSrc:target,full:{src:original,currentSrc:original}}).run(OriginalSource.inspectScript(target)));
 assert.equal(result.matched,true);assert.equal(result.url,original);
});
test('another currently selected filmstrip item cannot authorize an unrelated full image',()=>{
 const target='https://hbimg.huaban.com/abcdef_fw480webp';const original='https://hbimg.huaban.com/another';
 const result=JSON.parse(dom({noThumb:true,filmstrip:true,stripSrc:'https://hbimg.huaban.com/another_fw480webp',full:{src:original,currentSrc:original}}).run(OriginalSource.inspectScript(target)));
 assert.equal(result.matched,false);assert.equal(result.url,'');
});
test('same CDN path with different imageId query cannot identify another wallpaper',()=>{
 const first='https://cdn.example.test/image?imageId=111&width=400';
 const second='https://cdn.example.test/image?imageId=222&width=1440';
 const result=JSON.parse(dom({noThumb:true,full:{src:second,currentSrc:second}}).run(OriginalSource.inspectScript(first)));
 assert.equal(result.matched,false);assert.equal(result.url,'');
 const wrong=dom({cardSrc:second});assert.equal(wrong.run(OriginalSource.openScript(first)),false);assert.deepEqual(wrong.clicks,[]);
});
test('known numeric image transforms may differ without changing the returned URL',()=>{
 const target='https://cdn.example.test/image?imageId=111&resize=400&width=400&quality=60&format=webp';
 const original='https://cdn.example.test/image?imageId=111&resize=1440&width=1440&quality=100&format=jpeg';
 const result=JSON.parse(dom({noThumb:true,full:{src:original,currentSrc:original}}).run(OriginalSource.inspectScript(target)));
 assert.equal(result.matched,true);assert.equal(result.url,original);
});
test('unknown query values remain part of public image identity',()=>{
 const target='https://cdn.example.test/image?variant=wallpaper-one&width=400';
 const other='https://cdn.example.test/image?variant=wallpaper-two&width=1440';
 const result=JSON.parse(dom({noThumb:true,full:{src:other,currentSrc:other}}).run(OriginalSource.inspectScript(target)));
 assert.equal(result.matched,false);assert.equal(result.url,'');
});
test('mismatched decoded dimensions and hidden images never become originals',()=>{
  for(const options of [{full:{naturalWidth:400,naturalHeight:711}},{hidden:true}]) {
    const result=JSON.parse(dom(options).run(OriginalSource.inspectScript(thumb)));
    assert.equal(result.matched,true); assert.equal(result.url,'');
  }
});
test('explicit full-image URL can start native download before browser decoding completes',()=>{
  const page=dom({filmstrip:true,full:{complete:false,naturalWidth:0,naturalHeight:0}});
  assert.deepEqual(JSON.parse(page.run(OriginalSource.inspectScript(thumb))),{url:fullUrl,matched:true});
});
test('pending slide uses its newly assigned full src rather than the previous currentSrc',()=>{
  const page=dom({filmstrip:true,full:{complete:false,naturalWidth:0,naturalHeight:0,src:fullUrl,currentSrc:'https://cdn.example.test/previous.jpeg'}});
  assert.equal(JSON.parse(page.run(OriginalSource.inspectScript(thumb))).url,fullUrl);
});
test('pending images still require matching identity, metadata and an explicit full source',()=>{
  for(const options of [
    {filmstrip:true,stripSrc:'https://cdn.example.test/different.jpeg'},
    {meta:'分辨率未知'},
    {full:{src:'',currentSrc:''}}
  ]) {
    const page=dom({...options,full:{complete:false,naturalWidth:0,naturalHeight:0,...options.full}});
    assert.equal(JSON.parse(page.run(OriginalSource.inspectScript(thumb))).url,'');
  }
});
test('unrelated displayed image and credentialed or signed media are rejected',()=>{
  assert.deepEqual(JSON.parse(dom({noThumb:true,full:{src:'https://cdn.example.test/other.jpeg',currentSrc:'https://cdn.example.test/other.jpeg'}}).run(OriginalSource.inspectScript(thumb))),{url:'',matched:false});
  for(const value of ['https://user:pass@cdn.example.test/wallpaper.jpeg','https://cdn.example.test/wallpaper.jpeg?token=secret','https://cdn.example.test/wallpaper.jpeg?X-Amz-Signature=secret']){
    assert.equal(JSON.parse(dom({full:{src:value,currentSrc:value}}).run(OriginalSource.inspectScript(thumb))).url,'');
  }
});
test('open only activates the matching public card',()=>{
  const page=dom();assert.equal(page.run(OriginalSource.openScript(thumb)),true);assert.deepEqual(page.clicks,['card']);
  const wrong=dom({cardSrc:'https://cdn.example.test/other.jpeg'});assert.equal(wrong.run(OriginalSource.openScript(thumb)),false);assert.deepEqual(wrong.clicks,[]);
});
test('nested action script runs and chooses download file instead of share',()=>{
  const ready=dom({ready:true,primary:'分享'});assert.equal(ready.run(OriginalSource.actionScript(thumb)),'started');assert.deepEqual(ready.clicks,['下载文件']);
  const prepare=dom();assert.equal(prepare.run(OriginalSource.actionScript(thumb)),'preparing');assert.deepEqual(prepare.clicks,['下载壁纸']);
  const shareOnly=dom({primary:'分享'});assert.equal(shareOnly.run(OriginalSource.actionScript(thumb)),'action');assert.deepEqual(shareOnly.clicks,[]);
  const wrong=dom({noThumb:true,full:{currentSrc:'https://cdn.example.test/other.jpeg'}});assert.equal(wrong.run(OriginalSource.actionScript(thumb)),'unmatched');assert.deepEqual(wrong.clicks,[]);
});
test('same primary button changes from prepare to download image and is clicked once in each phase',()=>{
  const page=dom({openOnly:true});const primary=page.primary;
  assert.equal(page.run(OriginalSource.actionScript(thumb)),'preparing');
  primary.textContent='下载图片';
  assert.equal(page.run(OriginalSource.actionScript(thumb,false)),'started');
  assert.equal(page.primary,primary);
  assert.deepEqual(page.clicks,['下载壁纸','下载图片']);
});
test('download image readiness requires exact label, enabled state and visibility',()=>{
  for(const options of [{label:'下载图片',disabled:true},{label:'下载图片',hidden:true},
    {label:'下载图片（分享）'},{label:'打开原文件'}]) {
    const page=dom({primary:options.label,openOnly:true});
    page.primary.disabled=Boolean(options.disabled);
    if(options.hidden) page.primary.getClientRects=()=>[];
    assert.equal(page.run(OriginalSource.actionScript(thumb,false)),'action');
    assert.deepEqual(page.clicks,[]);
  }
  const ready=dom({primary:'下载图片',openOnly:true});
  assert.equal(ready.run(OriginalSource.actionScript(thumb)),'started');
  assert.deepEqual(ready.clicks,['下载图片']);
});
test('current website reuses the primary after slow preparation and never clicks open original',async()=>{
  const {service,now}=runtime();const page=dom({openOnly:true});const primary=page.primary;
  const click=primary.click;
  primary.click=function(){
    click.call(this);
    if(this.textContent==='下载壁纸') {this.textContent='准备中…';this.disabled=true;}
  };
  const started=await service.requestWebsiteDownload({evaluate:async script=>{
    if(now()>=7000) {primary.textContent='下载图片';primary.disabled=false;}
    return String(page.run(script));
  }},{thumbnail:thumb});
  assert.equal(started,true);assert.equal(now(),7000);assert.equal(page.primary,primary);
  assert.deepEqual(page.clicks,['下载壁纸','下载图片']);
});
test('current website remains waiting while prepared image button is disabled or hidden',async()=>{
  const {service,now}=runtime();const page=dom({openOnly:true});const primary=page.primary;
  const started=await service.requestWebsiteDownload({evaluate:async script=>{
    if(now()>1000) {
      primary.textContent='下载图片';primary.disabled=now()<3000;
      primary.getClientRects=()=>now()<5000?[]:[{}];
    }
    return String(page.run(script));
  }},{thumbnail:thumb});
  assert.equal(started,true);assert.equal(now(),5000);
  assert.deepEqual(page.clicks,['下载壁纸','下载图片']);
});
test('website fallback submits the primary only once while waiting for a mobile file option',async()=>{
  const {service}=runtime();let calls=0;const clicks=[];
  const bridge={evaluate:async script=>{calls++;const page=dom({ready:calls>=4});const value=page.run(script);clicks.push(...page.clicks);return String(value);}};
  assert.equal(await service.requestWebsiteDownload(bridge,{thumbnail:thumb}),true);
  assert.deepEqual(clicks,['下载壁纸','下载文件']);
  assert.equal(calls,4);
});
test('prepared primary times out false after 90 seconds without repeating the primary action',async()=>{
  const {service,now}=runtime();const page=dom();let calls=0;
  const started=await service.requestWebsiteDownload({evaluate:async script=>{calls++;return String(page.run(script));}},{thumbnail:thumb});
  assert.equal(started,false);assert.deepEqual(page.clicks,['下载壁纸']);
  assert.equal(now(),91000);assert.equal(calls,450);
});
test('mobile preparation slower than 2.4 seconds waits for the actual secondary file action',async()=>{
  const {service,now}=runtime();const preparing=dom();const ready=dom({ready:true});
  const started=await service.requestWebsiteDownload({evaluate:async script=>String((now()<7000?preparing:ready).run(script))},{thumbnail:thumb});
  assert.equal(started,true);assert.equal(now(),7000);
  assert.deepEqual(preparing.clicks,['下载壁纸']);assert.deepEqual(ready.clicks,['下载文件']);
});
test('desktop delegate serial confirms a start after preparation without a secondary action',async()=>{
  const {service,now}=runtime();const page=dom();let serial=10;
  const started=await service.requestWebsiteDownload({downloadSerial:()=>serial,evaluate:async script=>{
    if(now()>=5000) serial++;
    return String(page.run(script));
  }},{thumbnail:thumb});
  assert.equal(started,true);assert.equal(now(),5000);assert.deepEqual(page.clicks,['下载壁纸']);
});
test('delegate event between polls is observed before another script evaluation',async()=>{
  const {service}=runtime();const page=dom();let serial=4;let evaluations=0;
  service.pause=async()=>{serial++;};
  assert.equal(await service.requestWebsiteDownload({downloadSerial:()=>serial,evaluate:async script=>{
    evaluations++;return String(page.run(script));
  }},{thumbnail:thumb}),true);
  assert.equal(evaluations,1);assert.deepEqual(page.clicks,['下载壁纸']);
});
test('a late started script result past the deadline cannot report success',async()=>{
  const {service,tick}=runtime();const page=dom({ready:true});
  assert.equal(await service.requestWebsiteDownload({evaluate:async script=>{
    tick(90000);return String(page.run(script));
  }},{thumbnail:thumb}),false);
});
test('unchanged pre-existing delegate serial is not a new start',async()=>{
  const {service,now}=runtime();const page=dom();
  assert.equal(await service.requestWebsiteDownload({downloadSerial:()=>12,evaluate:async script=>String(page.run(script))},{thumbnail:thumb}),false);
  assert.equal(now(),91000);assert.deepEqual(page.clicks,['下载壁纸']);
});
test('action-only page cannot submit a primary or report a start',async()=>{
  const {service,now}=runtime();const page=dom({primary:'分享'});
  assert.equal(await service.requestWebsiteDownload({evaluate:async script=>String(page.run(script))},{thumbnail:thumb}),false);
  assert.equal(now(),1000);assert.deepEqual(page.clicks,[]);
});
test('evaluation errors after an ambiguous primary click never resubmit the primary',async()=>{
  const {service,now}=runtime();const page=dom();let calls=0;
  const started=await service.requestWebsiteDownload({evaluate:async script=>{
    const value=String(page.run(script));
    if(calls++===0) throw new Error('bridge result lost after click');
    return value;
  }},{thumbnail:thumb});
  assert.equal(started,false);assert.equal(now(),91000);assert.deepEqual(page.clicks,['下载壁纸']);
});
test('evaluation timeout after primary click observes only secondary actions on subsequent polls',async()=>{
  let expire;let calls=0;
  const {service,tick}=runtime({setTimeout:callback=>{expire=callback;return 1;},clearTimeout(){}});
  const page=dom();const ready=dom({ready:true});
  const pending=service.requestWebsiteDownload({evaluate:script=>{
    if(calls++===0) {page.run(script);return new Promise(()=>{});}
    if(calls<4) return Promise.resolve(String(page.run(script)));
    return Promise.resolve(String(ready.run(script)));
  }},{thumbnail:thumb});
  tick(1800);expire();
  assert.equal(await pending,true);assert.deepEqual(page.clicks,['下载壁纸']);assert.deepEqual(ready.clicks,['下载文件']);
});
test('cancellation during preparation returns false even if delegate serial subsequently increases',async()=>{
  const {service}=runtime();const page=dom();let serial=0;
  service.pause=async()=>{service.cancel();serial++;};
  assert.equal(await service.requestWebsiteDownload({downloadSerial:()=>serial,evaluate:async script=>String(page.run(script))},{thumbnail:thumb}),false);
  assert.deepEqual(page.clicks,['下载壁纸']);
});
test('unmatched website flow cannot submit a download',async()=>{
  const {service}=runtime();const page=dom({filmstrip:true,stripSrc:'https://cdn.example.test/different.jpeg'});
  assert.equal(await service.requestWebsiteDownload({evaluate:async script=>String(page.run(script))},{thumbnail:thumb}),false);
  assert.deepEqual(page.clicks,[]);
});
test('resolve handles ArkWeb double JSON encoding and already opened original',async()=>{
  const {service}=runtime(); const expected={url:fullUrl,matched:true};
  const result=await service.resolve({evaluate:async()=>JSON.stringify(JSON.stringify(expected)),navigate(){assert.fail('already matched');}},{thumbnail:thumb,url:'https://qishuibizhi.com/',category:'手机壁纸'},()=>{});
  assert.deepEqual(JSON.parse(JSON.stringify(result)),expected);
});
test('old favorite source recovery stays bounded and navigates only public site',async()=>{
  const {service,now}=runtime();let evaluations=0;const navigation=[];
  const bridge={evaluate:async script=>{evaluations++;return script.includes('qishui-original: inspect')?JSON.stringify({url:'',matched:false}):script.includes('home-tabs')?'true':'false';},navigate:url=>navigation.push(url)};
  const result=await service.resolve(bridge,{thumbnail:thumb,url:'https://qishuibizhi.com/',title:'风景',category:'手机壁纸'},()=>{});
  assert.equal(result.url,'');assert.ok(evaluations<1000);assert.ok(now()<=25200);assert.ok(navigation.every(url=>/^https:\/\/(?:www\.)?qishuibizhi\.com(?:\/|$)/.test(url)));
});
test('old favorite uses observed public title search and only returns inspected media',async()=>{
 const {service}=runtime();let searched=false,opened=false;const routes=[];
 const bridge={navigate(url){routes.push(url);if(url.includes('/search?word='))searched=true;},evaluate:async script=>{
  if(script.includes('qishui-original: inspect'))return JSON.stringify(opened?{url:fullUrl,matched:true}:{url:'',matched:false});
  if(script.includes('qishui-original: open')){opened=searched;return String(opened);}
  return script.includes('home-tabs')?'true':'false';
 }};
 const result=await service.resolve(bridge,{thumbnail:thumb,url:'https://qishuibizhi.com/',title:'风景',category:'电脑壁纸'},()=>{});
 assert.equal(result.url,fullUrl);assert.ok(routes.includes('https://qishuibizhi.com/search?word=%E9%A3%8E%E6%99%AF'));
});
test('favorite from a public search page selects full image results before paging to the exact original',async()=>{
 const {service}=runtime();let opened=false,prepared=false,pages=0;const routes=[];
 const query='风景';const prepare=SiteSearch.prepareScript(query);
 const bridge={navigate:url=>routes.push(url),evaluate:async script=>{
  if(script.includes('qishui-original: inspect'))return JSON.stringify(opened?{url:fullUrl,matched:true}:{url:'',matched:false});
  if(script===prepare){prepared=true;return 'true';}
  if(script.includes('qishui-original: open')){opened=prepared&&pages>0;return String(opened);}
  if(script===SiteCatalog.loadMoreScript()){assert.equal(prepared,true);pages++;return 'true';}
  if(script.includes('home-tabs'))assert.fail('A search favorite must use the public image tab, not a home category');
  return 'false';
 }};
 const result=await service.resolve(bridge,{thumbnail:thumb,url:SiteSearch.url(query),title:'山水',category:''},()=>{});
 assert.equal(result.url,fullUrl);assert.equal(prepared,true);assert.equal(pages,1);assert.deepEqual(routes,[SiteSearch.url(query)]);
});
test('opened matching but unavailable media yields website fallback after six seconds',async()=>{
 const {service,now}=runtime();
 const result=await service.resolve({navigate(){},evaluate:async script=>script.includes('qishui-original: inspect')?JSON.stringify({url:'',matched:true}):script.includes('qishui-original: open')?'true':'false'},{thumbnail:thumb,url:'https://qishuibizhi.com/',title:'风景',category:'手机壁纸'},()=>{});
 assert.equal(result.matched,true);assert.equal(result.url,'');assert.ok(now()>=7000&&now()<=7400);
});
test('cancellation rejects a late inspect URL instead of returning stale media',async()=>{
  const {service}=runtime();let release;
  const bridge={evaluate:()=>new Promise(resolve=>{release=resolve;}),navigate(){assert.fail('cancelled');}};
  const pending=service.resolve(bridge,{thumbnail:thumb,url:'https://qishuibizhi.com/'},()=>{});
  service.cancel();release(JSON.stringify({url:fullUrl,matched:true}));
  await assert.rejects(pending,/取消/);
});
test('cancelled website preparation never reports a late started result',async()=>{
  const {service}=runtime();let release;
  const pending=service.requestWebsiteDownload({evaluate:()=>new Promise(resolve=>{release=resolve;}),navigate(){}},{thumbnail:thumb});
  service.cancel();release('started');assert.equal(await pending,false);
});
function categoryPage(href, { loading = false, selected = true, cards = true } = {}) {
  const node = (text = '') => ({ textContent:text, isConnected:true, hidden:false, disabled:false, getAttribute:()=>null, getClientRects:()=>[{}] });
  const tab=node('图片'), feed=node();
  return { URL, location:new URL(href), getComputedStyle:()=>({display:'block',visibility:'visible'}), document:{
    querySelector:selector=>selector.includes('gallery-tabs') ? selected ? tab : null : selector === '.feed-section' ? feed : null,
    querySelectorAll:selector=>selector.includes('aria-busy') ? loading ? [node('加载中')] : [] : selector === '.feed-section .wallpaper-card' ? cards ? [node()] : [] : []
  }};
}
test('category route readiness requires exact canonical public route, selected tab and a settled visible feed',()=>{
  const expected='https://qishuibizhi.com/category?kind=wide&channel=desktop&sort=latest&tag=风景';
  const check=(href,options={})=>vm.runInNewContext(OriginalSource.categoryRouteReadyScript(expected),categoryPage(href,options));
  assert.equal(check(expected),true);
  for(const href of ['https://qishuibizhi.com/',expected.replace('wide','image'),expected.replace('qishuibizhi.com','evil.example'),expected.replace('https://','https://user@'),expected.replace('.com/','.com:8443/')]) assert.equal(check(href),false);
  assert.equal(check(expected,{loading:true}),false); assert.equal(check(expected,{selected:false}),false); assert.equal(check(expected,{cards:false}),false);
  for(const value of [expected+'&kind=image',expected+'&token=abc',expected.replace('wide','unknown'),expected.replace('desktop','other'),expected.replace('latest','other'),expected+'#detail']) {
    assert.equal(vm.runInNewContext(OriginalSource.categoryRouteReadyScript(value),categoryPage(value)),false);
  }
});
test('category wide and phone favorites wait for their source route before paging to the exact thumbnail',async()=>{
  for(const route of ['https://qishuibizhi.com/category?kind=wide&channel=desktop&sort=recommend','https://qishuibizhi.com/category?kind=image&channel=phone&sort=latest']) {
    const {service,tick}=runtime(); let navigated=false, readyChecks=0, pages=0, opened=false, initialOpen=true;
    const navigation=[];
    const bridge={navigate(url){navigation.push(url);navigated=true;},evaluate:async script=>{
      if(script.includes('qishui-original: inspect'))return JSON.stringify(opened?{url:fullUrl,matched:true}:{url:'',matched:false});
      if(script.includes('qishui-original: category-route-ready')) {
        readyChecks++; tick(400);
        const context=categoryPage(readyChecks===1?'https://qishuibizhi.com/':route,{loading:readyChecks===2});
        return String(vm.runInNewContext(script,context));
      }
      if(script.includes('qishui-original: open')) {
        if(initialOpen){initialOpen=false;return 'false';}
        assert.equal(navigated,true);assert.ok(readyChecks>=3,'Do not open a stale or loading source');
        opened=pages>=1;return String(opened);
      }
      if(script===SiteCatalog.loadMoreScript()){assert.ok(readyChecks>=3);pages++;return 'true';}
      if(script.includes('home-tabs'))assert.fail('Category routes must not prepare a homepage channel');
      return 'false';
    }};
    const result=await service.resolve(bridge,{thumbnail:thumb,url:route,title:'same title',category:'图片'},()=>{});
    assert.equal(result.url,fullUrl);assert.equal(pages,1);assert.deepEqual(navigation,[route]);
  }
});
test('wrong or loading category documents never page or open a similarly titled image',async()=>{
  for(const mode of ['wrong-origin','stale-route','loading']) {
    const {service}=runtime();let opens=0,pages=0;
    const route='https://qishuibizhi.com/category?kind=brand&channel=phone&sort=recommend';
    const bridge={navigate(){},evaluate:async script=>{
      if(script.includes('qishui-original: inspect'))return JSON.stringify({url:'',matched:false});
      if(script.includes('qishui-original: open')){opens++;return 'false';}
      if(script.includes('qishui-original: category-route-ready'))return String(vm.runInNewContext(script,categoryPage(mode==='wrong-origin'?'https://evil.example/category?kind=brand':mode==='stale-route'?'https://qishuibizhi.com/':route,{loading:mode==='loading'})));
      if(script===SiteCatalog.loadMoreScript()){pages++;return 'true';}
      return 'false';
    }};
    const result=await service.resolve(bridge,{thumbnail:thumb,url:route,title:'same title',category:'图片'},()=>{});
    assert.equal(result.matched,false);assert.equal(pages,0);assert.equal(opens,1,'Only the pre-navigation exact-thumbnail check runs');
  }
});
test('category recovery keeps bounded public title fallback and never treats a same-title thumbnail as matched',async()=>{
  const {service}=runtime();let pages=0,opened=false,searchReady=false;const routes=[];
  const route='https://qishuibizhi.com/category?kind=wide&channel=desktop&sort=recommend';
  const different=dom({cardSrc:'https://cdn.example.test/different.jpeg',noDialog:true});
  assert.equal(different.run(OriginalSource.openScript(thumb)),false);
  assert.deepEqual(different.clicks,[]);
  const bridge={navigate:url=>routes.push(url),evaluate:async script=>{
    if(script.includes('qishui-original: inspect'))return JSON.stringify(opened?{url:fullUrl,matched:true}:{url:'',matched:false});
    if(script.includes('qishui-original: category-route-ready'))return 'true';
    if(script===SiteSearch.prepareScript('same title')){searchReady=true;return 'true';}
    if(script.includes('qishui-original: open')){opened=searchReady;return String(opened);}
    if(script===SiteCatalog.loadMoreScript()){pages++;return 'true';}
    return 'false';
  }};
  const result=await service.resolve(bridge,{thumbnail:thumb,url:route,title:'same title',category:'宽屏'},()=>{});
  assert.equal(result.url,fullUrl);assert.equal(pages,3);
  assert.deepEqual(routes,[route,SiteSearch.url('same title')]);
});
const homeSource=read('components/Home.ets');
function homeMethod(name){
 const match=new RegExp(`^  (?:private )?(?:async )?${name}\\(`,'m').exec(homeSource);assert.ok(match);
 const opening=homeSource.indexOf('{',match.index);let depth=1,end=opening+1;
 for(;depth&&end<homeSource.length;end++){if(homeSource[end]==='{')depth++;if(homeSource[end]==='}')depth--;}
 return homeSource.slice(match.index,end);
}
const homeJS=stripTypeScriptTypes(`class HomeHarness {${['favorite','toggleFavorite','rememberOriginal','closePortal','openOriginal','openOriginalHelp','openPortal','previewDownload','previewOriginal'].map(homeMethod).join('\n')}}`,{mode:'transform'});
function homeHarness(store, options={}){
 const timers=options.timers||{setTimeout:(fn,ms)=>ms===1000?-1:setTimeout(fn,ms),clearTimeout};
 const Home=new Function('PreferencesStore','SiteCatalog','OriginalFileDownload','setTimeout','clearTimeout',`${homeJS}; return HomeHarness;`)(store,SiteCatalog,options.downloader||{save:async()=>{}},timers.setTimeout,timers.clearTimeout);
 const home=new Home();Object.assign(home,{favorites:[],items:[],searchResults:[],favoriteBusy:false,originalBusy:false,collecting:false,accountRefreshing:false,portalClosing:false,portalOpen:true,portalUrl:'https://qishuibizhi.com/',category:'电脑壁纸',alive:true,messages:[],toast(message){this.messages.push(message);},context(){return {};},collect(){}});return home;
}
test('local favorite persistence failure restores previous list without success toast',async()=>{
 const home=homeHarness({saveFavorites:async()=>{throw new Error('disk full');}});const before=[{id:'old'}];home.favorites=before;
 await home.toggleFavorite({id:'new'});assert.equal(home.favorites,before);assert.equal(home.favoriteBusy,false);assert.equal(home.messages.length,1);assert.match(home.messages[0],/失败/);
});
test('closing portal waits for login synchronization before catalog navigation',async()=>{
 const home=homeHarness({});const events=[];let finishLogin;
 home.portalControl={dismiss:()=>new Promise(resolve=>{finishLogin=()=>{events.push('synced');resolve();};}),evaluate:async()=>{events.push('close-card');return '';},currentUrl:()=> 'https://qishuibizhi.com/account',navigate:()=>events.push('navigate')};
 home.collect=()=>events.push('collect');const closing=home.closePortal();assert.deepEqual(events,[]);assert.equal(home.portalOpen,true);
 finishLogin();await closing;assert.deepEqual(events,['synced','close-card','navigate','collect']);assert.equal(home.portalOpen,false);assert.equal(home.portalClosing,false);
});
function originalHome(store,downloader){
 const home=homeHarness(store,{downloader});home.portalOpen=false;
 home.portalControl={downloadSnapshot:()=>({state:'idle',attempt:7,serial:3,received:0,total:0,percent:-1,failure:'',path:''}),currentUrl:()=> 'https://qishuibizhi.com/',navigate(){assert.fail('unexpected portal navigation');}};
 home.originalSource={resolve(){assert.fail('source lookup must be configured');},requestWebsiteDownload(){assert.fail('unexpected website download');},waitDownload(){assert.fail('unexpected completion wait');},async restoreCatalog(_control,category){home.restoredCategory=category;}};
 home.reloadCount=0;home.reloadDownloads=()=>{home.reloadCount++;};return home;
}
test('Home waits for correlated completion in background and never saves cached or inspected URLs directly',async()=>{
 for(const oldUrl of ['', 'https://cdn.example.test/stale.jpeg']){
  let finishStart,finishDownload;let directSaves=0;const events=[];
  const home=originalHome({saveFavorites:async()=>assert.fail('Must not persist preview')},{save:async()=>{directSaves++;throw Error('Forbidden HTTP');}});
  const selected={id:'favorite',title:'风景',thumbnail:thumb,url:'https://qishuibizhi.com/',originalUrl:oldUrl};
  home.selected=selected;const items=[selected],favorites=[{...selected}],results=[{...selected}];
  home.items=items;home.favorites=favorites;home.searchResults=results;
  home.portalControl.downloadSnapshot=()=>({serial:events.includes('request')?4:3,attempt:events.includes('request')?8:7});
  home.originalSource.resolve=async(_control,item,progress)=>{assert.equal(item,selected);events.push('resolve');progress('定位');return {matched:true,url:fullUrl};};
  home.originalSource.requestWebsiteDownload=async(control,item)=>{
   assert.equal(control,home.portalControl);assert.equal(item,selected);assert.equal(home.portalOpen,false);
   assert.match(home.originalStatus,/准备下载/);events.push('request');return new Promise(resolve=>{finishStart=resolve;});
  };
  let cancelCheck;
  home.originalSource.waitDownload=async(control,baselineSerial,cancel,onProgress,baselineAttempt)=>{
   assert.equal(control,home.portalControl);assert.equal(baselineSerial,3);assert.equal(baselineAttempt,7);
   assert.equal(cancel(),false);cancelCheck=cancel;events.push('wait');onProgress({percent:42});
   assert.equal(home.originalStatus,'正在下载原图 42%');onProgress({percent:-1});assert.equal(home.originalStatus,'正在下载原图…');
   return new Promise(resolve=>{finishDownload=resolve;});
  };
  const pending=home.openOriginal();await Promise.resolve();await Promise.resolve();
  assert.deepEqual(events,['resolve','request']);assert.equal(home.originalBusy,true);assert.equal(home.messages.length,0);assert.equal(home.reloadCount,0);
  finishStart(true);await Promise.resolve();await Promise.resolve();await Promise.resolve();
  assert.deepEqual(events,['resolve','request','wait']);assert.equal(home.originalBusy,true);assert.equal(home.portalOpen,false);
  assert.equal(home.messages.length,0);assert.equal(home.reloadCount,0);assert.equal(home.originalSavedPath,'');
  home.alive=false;assert.equal(cancelCheck(),true);home.alive=true;
  finishDownload({state:'completed',path:'/files/full.png'});await pending;
  assert.equal(home.originalStatus,'原图已下载，可高清预览或在“下载”中管理');assert.equal(home.messages.at(-1),'原图已下载');
  assert.equal(home.originalSavedPath,'/files/full.png');assert.equal(home.reloadCount,1);assert.equal(home.portalOpen,false);assert.equal(home.originalBusy,false);
  assert.equal(home.originalNeedsAction,false);assert.equal(home.restoredCategory,'电脑壁纸');
  assert.equal(home.items,items);assert.equal(home.favorites,favorites);assert.equal(home.searchResults,results);
  assert.equal(selected.originalUrl,oldUrl);assert.equal(favorites[0].originalUrl,oldUrl);assert.equal(directSaves,0);
 }
});
test('Home matched without URL permits background request but failed start or completion keeps native UI and current document',async()=>{
 for(const mode of ['not-started','new-attempt-failure','old-failure','failed-completion']){
  const home=originalHome({saveFavorites:async()=>assert.fail('Must not remember preview')});
  home.selected={id:'matching',title:'风景',thumbnail:thumb,url:'https://qishuibizhi.com/'};let requested=0,waited=0,snapshots=0;
  home.portalControl.downloadSnapshot=()=>++snapshots===1?{serial:3,attempt:7}:{serial:3,attempt:mode==='new-attempt-failure'?8:7,failure:'设备存储失败'};
  home.originalSource.resolve=async()=>({matched:true,url:''});
  home.originalSource.requestWebsiteDownload=async()=>{requested++;return mode==='failed-completion';};
  home.originalSource.waitDownload=async()=>{waited++;return {state:'failed',failure:'下载连接中断'};};
  await home.openOriginal();assert.equal(requested,1);assert.equal(waited,mode==='failed-completion'?1:0);
  assert.equal(home.portalOpen,false);assert.equal(home.originalBusy,false);assert.equal(home.reloadCount,0);
  assert.equal(home.originalNeedsAction,true);assert.equal(home.originalSavedPath,'');assert.equal(home.restoredCategory,undefined);
  assert.doesNotMatch(home.originalStatus,/已下载|完成/);
  assert.equal(home.messages.at(-1),mode==='failed-completion'?'下载连接中断':mode==='new-attempt-failure'?'设备存储失败':'未能开始下载，可能需要登录、验证或检查下载额度，请打开官网处理');
 }
});
test('Home waits for account and collection synchronization before resolving even with cached original',async()=>{
 const sleeps=[];const home=homeHarness({}, {timers:{setTimeout(fn,ms){sleeps.push({fn,ms});return sleeps.length;},clearTimeout(){}}});
 home.portalOpen=false;home.accountRefreshing=true;home.collecting=true;home.selected={id:'cached',originalUrl:fullUrl};let resolved=0;
 home.originalSource={resolve:async()=>{resolved++;return {matched:false,url:''};}};
 const pending=home.openOriginal();assert.equal(resolved,0);assert.equal(home.originalBusy,true);assert.equal(home.originalStatus,'正在等待账号同步…');
 assert.equal(sleeps[0].ms,50);home.accountRefreshing=false;sleeps.shift().fn();await Promise.resolve();
 assert.equal(resolved,0);home.collecting=false;sleeps.shift().fn();await pending;assert.equal(resolved,1);assert.equal(home.originalBusy,false);assert.equal(home.portalOpen,false);
});
test('Home opens website help only on explicit action and trusts only official current origin',()=>{
 const home=originalHome({});const routes=[];home.originalBusy=true;home.openOriginalHelp();assert.equal(home.portalOpen,false);
 home.originalBusy=false;home.openOriginalHelp();assert.equal(home.portalOpen,true);
 home.portalOpen=false;home.portalControl.currentUrl=()=> 'https://qishuibizhi.com.attacker.test/path';home.portalControl.navigate=url=>routes.push(url);
 home.portalUrl='https://qishuibizhi.com/';home.openOriginalHelp();assert.equal(home.portalOpen,true);assert.deepEqual(routes,['https://qishuibizhi.com/']);
});
test('Home previews completed local original with record name and size and handles removed file',()=>{
 const home=originalHome({});home.originalSavedPath='/files/full.png';home.downloads=[{path:'/files/other.png',name:'other',size:1},{path:'/files/full.png',name:'高清原图.png',size:123456}];
 home.previewOriginal();assert.equal(home.filePreview,'/files/full.png');assert.equal(home.filePreviewName,'高清原图.png');assert.equal(home.filePreviewSize,123456);
 home.downloads=[];home.previewOriginal();assert.equal(home.messages.at(-1),'文件已被移除，请重新下载');
});
test('Home unmatched original leaves favorites intact, saves nothing and can retry',async()=>{
 const home=originalHome({saveFavorites:async()=>assert.fail('unmatched must not mutate persisted favorites')},{save:async()=>assert.fail('unmatched image must not be saved')});
 const selected={id:'missing',title:'旧图',thumbnail:thumb,url:'https://qishuibizhi.com/'};const favorites=[selected];home.selected=selected;home.items=[selected];home.favorites=favorites;let attempts=0;
 home.originalSource.resolve=async()=>{attempts++;return {matched:false,url:fullUrl};};
 await home.openOriginal();assert.equal(home.favorites,favorites);assert.equal(home.reloadCount,0);assert.equal(home.originalBusy,false);assert.equal(home.portalOpen,false);assert.match(home.messages.at(-1),/缓存壁纸.*官网当前结果.*刷新列表.*官网搜索/);
 await home.openOriginal();assert.equal(attempts,2);assert.equal(home.favorites,favorites);assert.equal(home.reloadCount,0);assert.equal(home.originalBusy,false);
});
test('Home closePortal bounds a stuck page evaluation to 500ms after login synchronization',async()=>{
 const timers=new Map();let next=0;const events=[];let finishLogin;
 const home=homeHarness({}, {timers:{setTimeout(fn,ms){const id=++next;timers.set(id,{fn,ms});return id;},clearTimeout:id=>timers.delete(id)}});
 home.portalControl={dismiss:()=>new Promise(resolve=>{finishLogin=()=>{events.push('synced');resolve();};}),evaluate:()=>{events.push('evaluate');return new Promise(()=>{});},currentUrl:()=> 'https://qishuibizhi.com/account',navigate:()=>events.push('navigate')};home.collect=()=>events.push('collect');
 const pending=home.closePortal();assert.equal(timers.size,0);assert.deepEqual(events,[]);assert.equal(home.portalOpen,true);
 finishLogin();await Promise.resolve();assert.deepEqual(events,['synced','evaluate']);assert.equal(timers.size,1);const timer=[...timers.values()][0];assert.equal(timer.ms,500);assert.equal(home.portalOpen,true);
 timer.fn();await pending;assert.deepEqual(events,['synced','evaluate','navigate','collect']);assert.equal(home.portalOpen,false);assert.equal(home.portalClosing,false);assert.equal(timers.size,0);
});
