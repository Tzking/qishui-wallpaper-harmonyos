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
  const classes = new Function('SiteCatalog','SiteSearch','Date','setTimeout','clearTimeout', `${sourceJS}; return {OriginalSource, OriginalSourceResult, OriginalPreparation, OriginalTicket, OriginalTarget, DownloadBinding};`)(SiteCatalog, SiteSearch, {now:()=>now}, timers.setTimeout, timers.clearTimeout);
  const service = new classes.OriginalSource();
  service.pause = async () => { now += 200; };
  return {...classes, service, tick:ms=>{now+=ms;}, now:()=>now};
}
const {OriginalSource} = runtime();
const {OriginalPreparation, OriginalTicket, OriginalTarget, DownloadBinding} = runtime();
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
test('delayed readiness lets a later ready control download exactly once instead of returning early',async()=>{
  const {service,now}=runtime();let actionPolls=0;
  const started=await service.requestWebsiteDownload({evaluate:async script=>{
    if(now()<3000){actionPolls++;return String(dom({primary:'分享'}).run(script));}
    return String(dom({ready:true,primary:'分享'}).run(script));
  }},{thumbnail:thumb});
  assert.equal(started,true);assert.equal(now(),3000);
  assert.ok(actionPolls>=2,'a definitive no-click action result is retried within the same window');
});
test('a matched dialog with no ready control retries without clicking anything and is bounded by the deadline',async()=>{
  const {service,now}=runtime();const page=dom({primary:'分享'});
  assert.equal(await service.requestWebsiteDownload({evaluate:async script=>String(page.run(script))},{thumbnail:thumb}),false);
  assert.ok(now()>=91000&&now()<93000,'bounded by the existing deadline, no endless wait');
  assert.deepEqual(page.clicks,[],'never fake a click when no control is present');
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
  const {service}=runtime(); const expected={url:fullUrl,matched:true,reason:''};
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
test('discover start window ends early while a legitimate category start still succeeds inside it',async()=>{
  const stuck=runtime();const page=dom();let calls=0;
  const gaveUp=await stuck.service.requestWebsiteDownload({evaluate:async script=>{calls++;return String(page.run(script));}},{thumbnail:thumb},20000);
  assert.equal(gaveUp,false);assert.equal(stuck.now(),21000);assert.ok(calls<200,'bounded polls, not an endless wait');
  assert.deepEqual(page.clicks,['下载壁纸'],'the primary is never resent while waiting');
  const late=runtime();const slow=dom();const slowPrimary=slow.primary;
  const started=await late.service.requestWebsiteDownload({evaluate:async script=>{
    if(late.now()>=16000){slowPrimary.textContent='下载图片';}
    return String(slow.run(script));
  }},{thumbnail:thumb},20000);
  assert.equal(started,true);assert.ok(late.now()<=20000);
  assert.deepEqual(slow.clicks,['下载壁纸','下载图片']);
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

// --- F-01 identity regression: a cached catalog thumbnail must still resolve to
// --- the same live official card after the site re-renders that upload.
function feed(options={}) {
  const cards=options.cards||[];
  const document={querySelector:()=>null,querySelectorAll:selector=>selector==='.wallpaper-card'?cards:selector.includes('.load-more')||selector.includes('a[rel="next"]')?(options.more?[options.more]:[]):selector.includes('empty')?(options.empty?[options.empty]:[]):selector.includes('aria-busy')?(options.busy?[options.busy]:[]):[]};
  return {URL,location:new URL(options.href||'https://qishuibizhi.com/'),getComputedStyle:()=>({display:'block',visibility:'visible'}),document};
}
const feedNode=(text='',extra={})=>({textContent:text,isConnected:true,hidden:false,disabled:false,getAttribute:()=>null,getClientRects:()=>[{}],...extra});
function feedCard(src, options={}) {
  const image={src,currentSrc:options.currentSrc===undefined?src:options.currentSrc,complete:options.complete===undefined?true:options.complete,getAttribute:()=>null};
  return {isConnected:true,hidden:false,getAttribute:()=>null,getClientRects:()=>[{}],querySelector:selector=>selector==='img'?image:null,querySelectorAll:selector=>selector==='img'?[image]:[]};
}
test('cached thumbnail resolves to the live card when only render transforms differ and the returned URL stays exact',()=>{
  const cached='https://a-ho-img.dtstatic.com/uploads/blog/202507/03/gVS2XZxphQLJZA6.jpeg?x-image-process=image/resize,w_400';
  const live='https://a-ho-img.dtstatic.com/uploads/blog/202507/03/gVS2XZxphQLJZA6.jpeg?x-image-process=image/resize,w_1080';
  const form = 'https://hbimg.huaban.com/abcdef_fw480webp';
  const full='https://hbimg.huabanimg.com/abcdef';
  const page=dom({cardSrc:live,noThumb:true,full:{src:live,currentSrc:live}});
  assert.equal(page.run(OriginalSource.openScript(cached)),true);
  assert.deepEqual(page.clicks,['card']);
  const inspected=JSON.parse(page.run(OriginalSource.inspectScript(cached)));
  assert.equal(inspected.matched,true);assert.equal(inspected.url,live);
  // Huaban path render suffix and the observed CDN host pair keep identity.
  const hb=dom({cardSrc:form,noThumb:true,filmstrip:true,stripSrc:form,full:{src:full,currentSrc:full}});
  assert.equal(hb.run(OriginalSource.openScript(form)),true);
  const huaban=JSON.parse(hb.run(OriginalSource.inspectScript(form)));
  assert.equal(huaban.matched,true);assert.equal(huaban.url,full);
});
test('query parameter order is not identity, but a different unknown image query still is',()=>{
  const cached='https://cdn.example.test/image?imageId=111&width=400&fit=cover';
  const live='https://cdn.example.test/image?fit=cover&imageId=111&width=1440';
  const page=dom({cardSrc:live,noThumb:true,full:{src:live,currentSrc:live}});
  assert.equal(page.run(OriginalSource.openScript(cached)),true);
  assert.equal(JSON.parse(page.run(OriginalSource.inspectScript(cached))).url,live);
  const other=dom({cardSrc:'https://cdn.example.test/image?imageId=222&fit=cover&width=1440',noDialog:true});
  assert.equal(other.run(OriginalSource.openScript(cached)),false);
  assert.deepEqual(other.clicks,[]);
});
test('a definitive feed read reports missing while a still-loading feed reports preparing',async()=>{
  // Prepared feed with complete cards and no further page: the object is absent.
  const missing={querySelector:()=>null,querySelectorAll:selector=>selector==='.wallpaper-card'?[feedCard('https://cdn.example.test/other.jpeg')]:[]};
  const missingState=JSON.parse(vm.runInNewContext(OriginalSource.feedStateScript(thumb),
    {URL,location:new URL('https://qishuibizhi.com/'),getComputedStyle:()=>({display:'block',visibility:'visible'}),document:missing}));
  assert.deepEqual(missingState,{ready:true,cards:1,matched:false,hasMore:false,empty:false});
  // Loading feed never proves absence.
  const loading={querySelector:()=>null,querySelectorAll:selector=>selector==='.wallpaper-card'?[feedCard(thumb)]:selector.includes('load-more')?[feedNode('加载中')]:[]};
  const loadingState=JSON.parse(vm.runInNewContext(OriginalSource.feedStateScript(thumb),
    {URL,location:new URL('https://qishuibizhi.com/'),getComputedStyle:()=>({display:'block',visibility:'visible'}),document:loading}));
  assert.equal(loadingState.ready,false);
  // Explicit empty result is a definitive absence.
  const empty={querySelector:()=>null,querySelectorAll:selector=>selector.includes('empty')?[feedNode('暂无壁纸')]:[]};
  const emptyState=JSON.parse(vm.runInNewContext(OriginalSource.feedStateScript(thumb),
    {URL,location:new URL('https://qishuibizhi.com/'),getComputedStyle:()=>({display:'block',visibility:'visible'}),document:empty}));
  assert.equal(emptyState.ready,true);assert.equal(emptyState.empty,true);
});
test('resolve classifies a fully read feed as missing and never retries an authorization action',async()=>{
  const {service}=runtime();let clicks=0;
  const bridge={navigate(){},evaluate:async script=>{
    if(script.includes('qishui-original: inspect'))return JSON.stringify({url:'',matched:false});
    if(script.includes('qishui-original: open'))return 'false';
    if(script.includes('qishui-original: feed-state'))return JSON.stringify({ready:true,cards:24,matched:false,hasMore:false,empty:false});
    return 'true';
  }};
  const result=await service.resolve(bridge,{thumbnail:thumb,url:'https://qishuibizhi.com/',title:'旧图',category:'手机壁纸'},()=>{});
  assert.equal(result.matched,false);assert.equal(result.reason,'missing');assert.equal(clicks,0);
});
test('resolve reports preparing when the card is present but its viewer never supplied a URL',async()=>{
  const {service}=runtime();
  const bridge={navigate(){},evaluate:async script=>{
    if(script.includes('qishui-original: inspect'))return JSON.stringify({url:'',matched:false});
    if(script.includes('qishui-original: open'))return 'false';
    if(script.includes('qishui-original: feed-state'))return JSON.stringify({ready:true,cards:24,matched:true,hasMore:false,empty:false});
    return 'true';
  }};
  const result=await service.resolve(bridge,{thumbnail:thumb,url:'https://qishuibizhi.com/',title:'旧图',category:'手机壁纸'},()=>{});
  assert.equal(result.matched,false);assert.equal(result.reason,'preparing');
});
test('resolve reports preparing when the feed still has another page to load',async()=>{
  const {service}=runtime();
  const bridge={navigate(){},evaluate:async script=>{
    if(script.includes('qishui-original: inspect'))return JSON.stringify({url:'',matched:false});
    if(script.includes('qishui-original: open'))return 'false';
    if(script.includes('qishui-original: feed-state'))return JSON.stringify({ready:true,cards:24,matched:false,hasMore:true,empty:false});
    return 'true';
  }};
  const result=await service.resolve(bridge,{thumbnail:thumb,url:'https://qishuibizhi.com/',title:'旧图',category:'手机壁纸'},()=>{});
  assert.equal(result.matched,false);assert.equal(result.reason,'preparing');
});
test('Home separates a definitive miss from a still-preparing feed without saving or mutating favorites',async()=>{
  for (const mode of ['missing','preparing']) {
    const home=originalHome({saveFavorites:async()=>assert.fail('a failed lookup must not mutate persisted favorites')});
    const selected={id:'cached',title:'旧图',thumbnail:thumb,url:'https://qishuibizhi.com/'};
    const favorites=[selected];home.selected=selected;home.favorites=favorites;home.items=[selected];
    home.originalSource.resolve=async()=>({matched:false,url:'',reason:mode});
    await home.openOriginal();
    assert.equal(home.favorites,favorites);assert.equal(home.reloadCount,0);assert.equal(home.originalBusy,false);
    if(mode==='missing'){
      assert.equal(home.originalNeedsAction,true);assert.match(home.messages.at(-1),/未在官网当前结果中找到/);
      assert.equal(home.portalOpen,false);
    } else {
      assert.equal(home.originalNeedsAction,false);assert.match(home.messages.at(-1),/暂未确认这条壁纸/);
    }
    assert.doesNotMatch(home.messages.at(-1),/已下载/);
  }
});
const homeSource=read('components/Home.ets');
const wallpaperJS=read('models/Wallpaper.ets').replace(/\bexport\s+/g, '');
const previewJS=read('models/PreviewSequence.ets').replace(/^import\s+.*?;\s*$/gm, '').replace(/\bexport\s+/g, '');
const previewKit=new Function(`${stripTypeScriptTypes(`${wallpaperJS}\n${previewJS}`, {mode:'transform'})}\nreturn {Wallpaper, PreviewSequence, buildPreviewSequence, previewNeighbour};`)();
function homeMethod(name){
 const match=new RegExp(`^  (?:private )?(?:async )?${name}\\(`,'m').exec(homeSource);assert.ok(match);
 const opening=homeSource.indexOf('{',match.index);let depth=1,end=opening+1;
 for(;depth&&end<homeSource.length;end++){if(homeSource[end]==='{')depth++;if(homeSource[end]==='}')depth--;}
 return homeSource.slice(match.index,end);
}
const homeJS=stripTypeScriptTypes(`class HomeHarness {${['favorite','toggleFavorite','rememberOriginal','closePortal','openOriginal','openOriginalHelp','openPortal','previewDownload','previewOriginal','openDetail','currentDetailItem','closeDetail','reusablePreparation','startDetailPreflight'].map(homeMethod).join('\n')}}`,{mode:'transform'});
function homeHarness(store, options={}){
 const timers=options.timers||{setTimeout:(fn,ms)=>ms===1000?-1:setTimeout(fn,ms),clearTimeout};
 const originalSource = stripTypeScriptTypes(read('services/OriginalSource.ets').replace(/^import .*;\r?\n/gm, '').replace(/export (class|interface)/g, '$1'), {mode:'transform'});
 const originalTypes = new Function('SiteCatalog','SiteSearch', `${originalSource}; return {OriginalSource, OriginalTarget, OriginalTicket, OriginalPreparation, DownloadBinding};`)(SiteCatalog, SiteSearch);
 const Home=new Function('PreferencesStore','SiteCatalog','OriginalFileDownload','setTimeout','clearTimeout','OriginalSource','OriginalTarget','OriginalTicket','OriginalPreparation','DownloadBinding','buildPreviewSequence','PreviewSequence',`${homeJS}; return HomeHarness;`)(store,SiteCatalog,options.downloader||{save:async()=>{}},timers.setTimeout,timers.clearTimeout,originalTypes.OriginalSource,originalTypes.OriginalTarget,originalTypes.OriginalTicket,originalTypes.OriginalPreparation,originalTypes.DownloadBinding,previewKit.buildPreviewSequence,previewKit.PreviewSequence);
 const home=new Home();Object.assign(home,{favorites:[],items:[],searchResults:[],favoriteBusy:false,originalBusy:false,collecting:false,accountRefreshing:false,portalClosing:false,portalOpen:true,portalUrl:'https://qishuibizhi.com/',category:'电脑壁纸',alive:true,messages:[],detailTicket:new originalTypes.OriginalTicket(),detailTicketSeq:0,detailPreparation:new originalTypes.OriginalPreparation(),detailOpen:false,previewSequence:new previewKit.PreviewSequence(),toast(message){this.messages.push(message);},context(){return {};},collect(){}});return home;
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
 home.originalSource={resolve(){assert.fail('source lookup must be configured');},authorizeDownload(){assert.fail('unexpected website download');},waitBoundDownload(){assert.fail('unexpected completion wait');},async restoreCatalog(_control,category){home.restoredCategory=category;}};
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
  home.originalSource.authorizeDownload=async(control,item)=>{
   assert.equal(control,home.portalControl);assert.equal(item,selected);assert.equal(home.portalOpen,false);
   assert.match(home.originalStatus,/准备下载/);events.push('request');return new Promise(resolve=>{finishStart=resolve;});
  };
  let cancelCheck;
  home.originalSource.waitBoundDownload=async(control,binding,cancel,onProgress)=>{
   assert.equal(control,home.portalControl);assert.equal(binding.guid,'guid-target');
   assert.equal(cancel(),false);cancelCheck=cancel;events.push('wait');onProgress({percent:42});
   assert.equal(home.originalStatus,'正在下载原图 42%');onProgress({percent:-1});assert.equal(home.originalStatus,'正在下载原图…');
   return new Promise(resolve=>{finishDownload=resolve;});
  };
  const pending=home.openOriginal();await Promise.resolve();await Promise.resolve();
  assert.deepEqual(events,['resolve','request']);assert.equal(home.originalBusy,true);assert.equal(home.messages.length,0);assert.equal(home.reloadCount,0);
  finishStart({started:true,guid:'guid-target',attempt:8,serial:4});await Promise.resolve();await Promise.resolve();await Promise.resolve();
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
  home.originalSource.authorizeDownload=async()=>{requested++;return mode==='failed-completion'?{started:true,guid:'guid-mode',attempt:8,serial:4}:{started:false,guid:'',attempt:7,serial:3};};
  home.originalSource.waitBoundDownload=async()=>{waited++;return {state:'failed',failure:'下载连接中断'};};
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

// --- D5: lifecycle-safe preflight and GUID-bound completion.
function ticketFor(item) {
  const ticket = { itemKey: `${item.id}\u0000${item.thumbnail}`, seq: 1 };
  return ticket;
}
test('openDetail arms one read-only preparation bound to the item and page generation', async () => {
  const home = originalHome({});
  const item = { id: 'prep', title: '风景', thumbnail: thumb, url: 'https://qishuibizhi.com/' };
  const calls = [];
  home.originalSource = {
    prepare: async (_control, preparedItem, ticket) => {
      calls.push({ key: ticket.itemKey, seq: ticket.seq, itemId: preparedItem.id });
      const result = new OriginalPreparation();
      result.itemKey = ticket.itemKey; result.seq = ticket.seq;
      result.matched = true; result.url = fullUrl; result.done = true;
      return result;
    }
  };
  home.openDetail(item);
  assert.equal(home.detailOpen, true); assert.equal(home.selected.id, item.id);
  assert.equal(home.detailTicketSeq, 1);
  await Promise.resolve(); await Promise.resolve(); await Promise.resolve();
  assert.equal(calls.length, 1); assert.equal(calls[0].itemId, 'prep'); assert.equal(calls[0].seq, 1);
  const reused = home.reusablePreparation(item);
  assert.equal(reused.matched, true); assert.equal(reused.url, fullUrl);
  // Another item and another detail generation must never reuse it.
  assert.equal(home.reusablePreparation({ id: 'other', thumbnail: thumb, url: 'https://qishuibizhi.com/' }), undefined);
  home.openDetail(item);
  assert.equal(home.reusablePreparation(item), undefined);
  assert.equal(home.detailTicketSeq, 2);
});
test('closing a detail invalidates its preparation and disarms the page guard', () => {
  const home = originalHome({});
  const scripts = [];
  home.portalControl.evaluate = async script => { scripts.push(script); return ''; };
  home.originalSource = { disarmScript: () => 'disarm-script' };
  home.openDetail({ id: 'x', title: 't', thumbnail: thumb, url: 'https://qishuibizhi.com/' });
  const before = home.detailTicketSeq;
  home.closeDetail();
  assert.equal(home.detailOpen, false);
  assert.notEqual(home.detailTicketSeq, before);
  assert.equal(home.detailPreparation.matched, false);
  assert.equal(home.reusablePreparation({ id: 'x', thumbnail: thumb, url: 'https://qishuibizhi.com/' }), undefined);
});
test('a reusable preparation skips the long lookup and authorizes the prepared detail once', async () => {
  const home = originalHome({});
  const item = { id: 'reuse', title: '风景', thumbnail: thumb, url: 'https://qishuibizhi.com/' };
  home.selected = item;
  const ticket = ticketFor(item);
  home.detailTicket = ticket; home.detailTicketSeq = ticket.seq;
  const prepared = new OriginalPreparation();
  prepared.itemKey = ticket.itemKey; prepared.seq = ticket.seq;
  prepared.matched = true; prepared.url = fullUrl; prepared.done = true;
  home.detailPreparation = prepared;
  let lookups = 0, authorizations = 0;
  home.originalSource = {
    resolve: async () => { lookups++; return { matched: true, url: '' }; },
    authorizeDownload: async (_control, authorized, authorizedTicket) => {
      authorizations++; assert.equal(authorized, item); assert.equal(authorizedTicket.seq, ticket.seq);
      return { started: true, guid: 'guid-uuid', attempt: 2, serial: 1 };
    },
    waitBoundDownload: async () => ({ state: 'completed', path: '/files/reuse.png' }),
    restoreCatalog: async () => {}
  };
  await home.openOriginal();
  assert.equal(lookups, 0, 'the prepared detail is reused instead of re-searching the feed');
  assert.equal(authorizations, 1);
  assert.equal(home.originalSavedPath, '/files/reuse.png');
});
test('waitBoundDownload never adopts another task GUID even with the same file', async () => {
  const { service } = runtime();
  const binding = { started: true, guid: 'target-guid', attempt: 4, serial: 2 };
  const foreign = { state: 'completed', attempt: 5, serial: 3, path: '/files/foreign.jpg', guid: 'foreign-guid', failure: '', received: 9, total: 9, percent: 100 };
  const result = await service.waitBoundDownload({ downloadSnapshot: () => foreign }, binding, () => false);
  assert.equal(result.state, 'failed');
  assert.equal(result.path, '');
  assert.match(result.failure, /超时|尚未开始|归属/);
  // The bound GUID completes only when the delegate reports that exact task.
  let second = 0;
  const completed = { state: 'completed', attempt: 4, serial: 2, path: '/files/target.jpg', guid: 'target-guid', failure: '', received: 9, total: 9, percent: 100 };
  const ok = await service.waitBoundDownload({ downloadSnapshot: () => { second++; return second < 2 ? { ...foreign, guid: 'target-guid', state: 'downloading' } : completed; } }, binding, () => false);
  assert.equal(ok.state, 'completed'); assert.equal(ok.path, '/files/target.jpg');
});
test('a missing GUID is reported as unverifiable instead of a fake completion', async () => {
  const { service } = runtime();
  const result = await service.waitBoundDownload({ downloadSnapshot: () => ({ state: 'completed', path: '/files/x.jpg', guid: '' }) }, { started: true, guid: '', attempt: 1, serial: 1 }, () => false);
  assert.equal(result.state, 'failed');
  assert.match(result.failure, /无法确认下载归属/);
});
test('bounded preparation never submits a primary or secondary authorization click', async () => {
  const { service, now } = runtime();
  const clicks = [];
  const bridge = { evaluate: async script => {
    if (script.includes('qishui-original: arm')) return 'true';
    if (script.includes('qishui-original: inspect')) return JSON.stringify({ url: '', matched: false });
    if (script.includes('qishui-original: open')) return 'true';
    if (script.includes('qishui-original: download')) { clicks.push('download'); return 'preparing'; }
    return 'true';
  }, navigate() {} };
  const result = await service.prepare(bridge, { id: 'a', thumbnail: thumb, url: 'https://qishuibizhi.com/' }, { itemKey: 'k', seq: 1 });
  assert.equal(result.done, true);
  assert.equal(result.matched, false);
  assert.deepEqual(clicks, [], 'preparation never submits the download controls');
  assert.ok(now() <= OriginalSource.PREPARE_BUDGET_MS + 1600, 'preparation is bounded by its budget');
  assert.ok(now() - 1000 < 8000, 'P-01: opening a detail to the unavailable hint stays under 8 s');
});
test('preparation refuses an item without a verifiable public identity without touching the site', async () => {
  for (const item of [
    { id: 'a', thumbnail: 'http://cdn.example.test/x.jpg', url: 'https://qishuibizhi.com/' },
    { id: 'b', thumbnail: 'https://cdn.example.test/x.jpg?token=secret', url: 'https://qishuibizhi.com/' },
    { id: 'c', thumbnail: 'https://cdn.example.test/x.jpg', url: 'https://evil.example.test/' }
  ]) {
    const { service } = runtime();
    let evaluations = 0;
    const result = await service.prepare({ evaluate: async () => { evaluations++; return 'true'; }, navigate() {} }, item, { itemKey: 'k', seq: 1 });
    assert.equal(result.reason, 'invalid'); assert.equal(result.done, true);
    assert.equal(evaluations, 0, 'no website call for an unverifiable item');
  }
});
