import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {test} from 'node:test';
const read = p => readFileSync(new URL('../entry/src/main/ets/'+p, import.meta.url),'utf8');
const source = stripTypeScriptTypes(read('services/OriginalSource.ets').replace(/^import .*;\r?\n/gm,'').replace(/export (class|interface)/g,'$1'),{mode:'transform'});
function runtime() {
  let now=0;
  const classes=new Function('Date','setTimeout','clearTimeout',source+';return {OriginalSource, OriginalDownloadSnapshot};')({now:()=>now},setTimeout,clearTimeout);
  const service=new classes.OriginalSource();
  service.pause=async()=>{now+=200;};
  return {...classes,service,now:()=>now};
}
const portal = read('components/WebPortal.ets');
const method = name => {
  const match = new RegExp('  (?:private )?'+name+'\\([^]*?\\n  \\}').exec(portal);
  assert.ok(match,name); return match[0];
};
function harness(suggestedPath='/files/wallpapers/100_image.jpg') {
  const {OriginalDownloadSnapshot}=runtime();
  const methods=['aboutToAppear','copyDownload','updateDownloadBytes','failDownload'].map(method).join('\n');
  const downloadClass = /class PortalDownload \{[\s\S]*?\n\}/.exec(portal)[0];
  const code=stripTypeScriptTypes(downloadClass+' class Harness {'+methods+'}',{mode:'transform'});
  const files=new Map(), deleted=[];
  let renameFails=false, verificationFails=false, wrongFinalSize=false, renamed=false;
  const fs={accessSync:p=>files.has(p), lstatSync:p=>{
    if(!files.has(p) || verificationFails&&renamed)throw Error('missing');
    return {isFile:()=>true,isSymbolicLink:()=>false,size:files.get(p)+(wrongFinalSize&&renamed?1:0)};
  },renameSync:(a,b)=>{if(renameFails)throw Error('rename');files.set(b,files.get(a));files.delete(a);renamed=true;},unlinkSync:p=>{deleted.push(p);files.delete(p);}};
  const Store={createPath:()=>suggestedPath};
  const Harness=new Function('OriginalDownloadSnapshot','DownloadStore','fs','SiteAccount',code+';return Harness;')(OriginalDownloadSnapshot,Store,fs,{});
  const h=new Harness(), callbacks={};
  Object.assign(h,{control:{},startedDownloadSerial:0,downloadAttempt:0,downloads:new Map(),latestDownload:new OriginalDownloadSnapshot(),context:()=>({}),toast:()=>{},back:()=>false,serviceVisibilityChanged:()=>{},onDownloaded:()=>h.completed++,completed:0});
  h.downloadDelegate=Object.fromEntries(['onBeforeDownload','onDownloadUpdated','onDownloadFinish','onDownloadFailed'].map(k=>[k,fn=>callbacks[k]=fn]));
  h.aboutToAppear();
  const item=(id='a')=>({getGuid:()=>id,getSuggestedFileName:()=> 'image.jpg',getFullPath(){return this.path;},getReceivedBytes:()=>25,getTotalBytes:()=>100,cancel(){},start(p){this.path=p;files.set(p,100);}});
  return {h,callbacks,files,deleted,item,renameFailure:()=>renameFails=true,verificationFailure:()=>verificationFails=true,sizeMismatch:()=>wrongFinalSize=true};
}
test('delegate reports bytes and only verified rename completes with local path',()=>{
  const {h,callbacks:c,item,files}=harness(); const i=item();
  c.onBeforeDownload(i); let snap=h.control.downloadSnapshot();
  assert.equal(snap.state,'downloading');assert.equal(snap.serial,1);assert.equal(snap.path,'');
  snap.state='completed';assert.equal(h.control.downloadSnapshot().state,'downloading','snapshot is a copy');
  c.onDownloadUpdated(i);assert.equal(h.control.downloadSnapshot().percent,25);
  assert.equal(h.control.downloadSnapshot().received,25);
  c.onDownloadFinish(i);snap=h.control.downloadSnapshot();
  assert.equal(snap.state,'completed');assert.equal(snap.percent,100);assert.equal(snap.path,'/files/wallpapers/1100_image.jpg');
  assert.ok(files.has(snap.path));assert.equal(h.completed,1);
  c.onDownloadFailed(i);assert.ok(files.has(snap.path));assert.equal(h.control.downloadSnapshot().state,'completed');
});
test('ArkWeb accepts the short full staging path while the final file retains its suggested name',()=>{
  const directory='/data/storage/el2/base/haps/entry/files/wallpapers';
  const name='壁'.repeat(65)+'.jpg';
  const x=harness(`${directory}/1795703333000_${name}`),i=x.item();
  const start=i.start;
  i.start=function(p){
    assert.ok(Buffer.byteLength(p,'utf8')<=255,'ArkWeb full destination limit');
    start.call(this,p);
  };
  x.callbacks.onBeforeDownload(i);
  assert.equal(x.h.control.downloadSnapshot().state,'downloading');
  assert.match(i.path,/\.part$/);
  x.callbacks.onDownloadFinish(i);
  const saved=x.h.control.downloadSnapshot();
  assert.equal(saved.state,'completed');
  assert.equal(saved.path,`${directory}/11795703333000_${name}`);
  assert.equal(x.files.get(saved.path),100);
  assert.ok(!x.files.has(i.path));
});
test('start failure increments attempt but not serial and cleans its own part',()=>{
  const {h,callbacks:c,item,files,deleted}=harness();const i=item();
  i.start=function(p){this.path=p;files.set(p,5);throw Error('https://secret/?token=credential');};
  c.onBeforeDownload(i);const s=h.control.downloadSnapshot();
  assert.equal(s.state,'failed');assert.equal(s.attempt,1);assert.equal(s.serial,0);assert.equal(s.path,'');assert.ok(s.failure);assert.doesNotMatch(s.failure,/secret|token|credential/);
  assert.deepEqual(deleted,[i.path]);assert.equal(files.size,0);assert.equal(h.completed,0);
});
test('rename and post-rename stat or size failures clean only this attempt and never publish completion',()=>{
  for(const failure of ['renameFailure','verificationFailure','sizeMismatch']){
    const x=harness(),i=x.item();
    const existing='/files/wallpapers/completed-before.jpg';x.files.set(existing,9);
    x.callbacks.onBeforeDownload(i);x[failure]();x.callbacks.onDownloadFinish(i);
    assert.equal(x.h.control.downloadSnapshot().state,'failed');assert.equal(x.h.control.downloadSnapshot().path,'');assert.equal(x.h.completed,0);
    assert.ok(!x.files.has(i.path),'owned part is absent');
    const final='/files/wallpapers/1100_image.jpg';
    assert.ok(!x.files.has(final),'unverified owned final is absent even when post-rename stat throws');
    assert.equal(x.files.get(existing),9,'existing completed file remains unchanged');
    assert.deepEqual(x.deleted,[failure==='renameFailure'?i.path:final]);
    x.callbacks.onDownloadFailed({...i,path:existing});
    assert.equal(x.files.get(existing),9,'late callback cannot delete an existing completed file');
  }
});
test('failed and unrelated callback paths cannot delete an existing completed file',()=>{
  const x=harness(),i=x.item();x.callbacks.onBeforeDownload(i);
  const existing='/files/wallpapers/existing.jpg';x.files.set(existing,9);i.path=existing;
  x.callbacks.onDownloadFailed(i);
  assert.ok(x.files.has(existing));assert.ok(x.deleted.every(p=>p!==existing));assert.equal(x.h.control.downloadSnapshot().state,'failed');
});
test('existing destination collision fails without deleting someone else’s part or final file',()=>{
  for(const existing of ['/files/wallpapers/.web-1-100.part','/files/wallpapers/1100_image.jpg']){
    const x=harness(),i=x.item();
    x.files.set(existing,9);x.callbacks.onBeforeDownload(i);
    assert.equal(x.h.control.downloadSnapshot().state,'failed');assert.ok(x.files.has(existing));assert.deepEqual(x.deleted,[]);assert.equal(x.h.control.downloadSerial(),0);
  }
});
test('old task progress and failure do not replace the newest attempt',()=>{
  const x=harness(),a=x.item('a'),b=x.item('b');x.callbacks.onBeforeDownload(a);x.callbacks.onBeforeDownload(b);
  x.callbacks.onDownloadFailed(a);assert.equal(x.h.control.downloadSnapshot().attempt,2);assert.equal(x.h.control.downloadSnapshot().state,'downloading');
});
test('wait observes real completion, failure, cancellation and bounded timeout without website actions',async()=>{
  const r=runtime();let reads=0;const events=[];
  const control={downloadSnapshot:()=>{const s=new r.OriginalDownloadSnapshot();s.attempt=1;s.serial=1;s.state=++reads<3?'downloading':'completed';s.path=s.state==='completed'?'/saved.jpg':'';return s;},evaluate:()=>{throw Error('must never evaluate');}};
  const result=await r.service.waitDownload(control,0,()=>false,s=>events.push(s.state),0);
  assert.equal(result.state,'completed');assert.deepEqual(events,['downloading','downloading','completed']);
  const failed=new r.OriginalDownloadSnapshot();Object.assign(failed,{attempt:2,state:'failed',failure:'下载失败'});
  assert.equal((await r.service.waitDownload({downloadSnapshot:()=>failed},1,()=>false,()=>{},1)).failure,'下载失败');
  assert.match((await r.service.waitDownload(control,1,()=>true)).failure,/取消/);
  const idle=new r.OriginalDownloadSnapshot();const idleStart=r.now();assert.match((await r.service.waitDownload({downloadSnapshot:()=>idle},1)).failure,/超时/);assert.ok(r.now()-idleStart>=15000&&r.now()-idleStart<15500,'bounded start window exits the endless wait');
});
test('request observes start failure early without quota retries',async()=>{
  const r=runtime();let calls=0;const snapshot=new r.OriginalDownloadSnapshot();
  const control={downloadSnapshot:()=>snapshot,downloadSerial:()=>0,evaluate:async()=>{calls++;snapshot.attempt=1;snapshot.state='failed';return 'preparing';}};
  assert.equal(await r.service.requestWebsiteDownload(control,{thumbnail:'x'}),false);assert.equal(calls,1);
});
