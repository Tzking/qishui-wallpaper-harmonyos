import { SiteCatalog } from './SiteCatalog';
import { DiscoveryActionResult, DiscoverySnapshot } from '../models/SiteDiscoveryData';

// All names, groups and filters are read from the visitor's current DOM.
// Category destinations are captured from the button's own synchronous window.open.
export class SiteDiscovery {
  static readonly OVERVIEW_URL: string = 'https://qishuibizhi.com/discover?discover=category';

  static parse(raw: string): DiscoverySnapshot {
    try {
      let value: string = raw;
      if (value.startsWith('"')) { value = JSON.parse(value) as string; }
      return JSON.parse(value) as DiscoverySnapshot;
    } catch (_) { return new DiscoverySnapshot(); }
  }

  static parseAction(raw: string): DiscoveryActionResult {
    try {
      let value: string = raw;
      if (value.startsWith('"')) { value = JSON.parse(value) as string; }
      return JSON.parse(value) as DiscoveryActionResult;
    } catch (_) { return new DiscoveryActionResult(); }
  }

  static extractionScript(): string {
    return `(() => {
      const out = { ready:false,url:'',mode:'',signature:'',groups:[],channels:[],filters:[],items:[],hasMore:false,loading:false,empty:false,batch:false,batchCount:'',batchActions:[],notice:'' };
      const done = () => JSON.stringify(out);
      const here = new URL(location.href);
      if(here.origin !== 'https://qishuibizhi.com' || here.username || here.password || !['/discover','/category'].includes(here.pathname)) return done();
      const visible = node => { if(!node || node.hidden || node.getAttribute('aria-hidden') === 'true') return false; const s=getComputedStyle(node);return s.display!=='none' && s.visibility!=='hidden' && node.getClientRects().length>0; };
      const clean = value => String(value || '').replace(/\\s+/g,' ').trim();
      const safeImage = value => { if(!value) return ''; try { const u = new URL(value,location.href); return u.protocol === 'https:' && !u.username && !u.password && (!u.port || u.port === '443') && !u.hash && !/(?:token|ticket|signature|credential|authorization)/i.test(u.search) ? u.href : ''; } catch(_) {return '';} };
      const control = (node,key) => ({key,label:clean(node.textContent),selected:node.getAttribute('aria-selected') === 'true' || node.classList.contains('selected'),disabled:Boolean(node.disabled),thumbnail:''});
      out.url = location.href;
      if(location.pathname === '/discover') {
        if(!document.querySelector('.discovery-tabs [aria-selected="true"]') || clean(document.querySelector('.discovery-tabs [aria-selected="true"]').textContent) !== '分类') return done();
        out.mode = 'overview';
        out.groups = Array.from(document.querySelectorAll('section.discover-section')).map((section,i) => ({
          key:'group:'+i,label:clean(section.getAttribute('aria-label') || section.querySelector('h2,h3')?.textContent),
          all:section.querySelector('button.text-link') ? control(section.querySelector('button.text-link'),'all:'+i) : {key:'',label:'',selected:false,disabled:true,thumbnail:''},
          cards:Array.from(section.querySelectorAll('button.discover-category-card')).map((node,j) => ({key:'category:'+i+':'+j,label:clean(node.querySelector('.discover-category-title')?.textContent || node.getAttribute('aria-label')),selected:false,disabled:Boolean(node.disabled),thumbnail:safeImage(node.querySelector('img')?.getAttribute('src'))}))
        })).filter(group => group.label && group.cards.length);
        out.ready = out.groups.length > 0;
        out.signature = out.url + '|' + JSON.stringify(out.groups.map(g => [g.label,g.cards.map(c=>c.label)]));
        return done();
      }
      out.mode = 'results';
      out.channels = Array.from(document.querySelectorAll('.gallery-tabs button[role="tab"]')).map((node,i)=>control(node,'channel:'+i));
      out.filters = Array.from(document.querySelectorAll('.filter-row')).map((row,i)=>({key:'filter:'+i,label:clean(row.querySelector('.filter-label')?.textContent),options:Array.from(row.querySelectorAll('.filter-options button')).map((node,j)=>control(node,'filter:'+i+':'+j))}));
      const catalog = JSON.parse(${SiteCatalog.extractionScript()});
      const cards = Array.from(document.querySelectorAll('.wallpaper-card'));
      out.items = (catalog.items || []).map(item => {
        const card = cards.find(node=>Array.from(node.querySelectorAll('img')).some(img=>(img.currentSrc || img.src) === item.thumbnail));
        const rawKind = card?.getAttribute('data-kind') || 'image';
        const mediaKind = ['image','wide','brand','avatar'].includes(rawKind) ? 'image' : rawKind;
        return {...item,mediaKind,selected:card?.querySelector('.card-image-button')?.getAttribute('aria-checked') === 'true',saved:card?.querySelector('.save-button')?.getAttribute('aria-pressed') === 'true',mediaUrl:'',category:mediaKind === 'video' ? '视频' : (out.channels.find(c=>c.selected)?.label === '图片' ? '手机壁纸' : out.channels.find(c=>c.selected)?.label || item.category)};
      });
      out.batch = document.querySelector('.batch-selection-entry')?.getAttribute('aria-pressed') === 'true';
      const batchBar = document.querySelector('.batch-download-actions');
      if(batchBar){out.batchCount=clean(batchBar.parentElement?.textContent).match(/已选\\s*\\d+\\s*项/)?.[0] || '';out.batchActions=Array.from(batchBar.querySelectorAll('button')).map((node,i)=>control(node,'batch:'+i));}
      out.hasMore = Boolean(catalog.hasMore);
      out.loading = Array.from(document.querySelectorAll('.feed-section [aria-busy="true"], .feed-section .loading-state, .feed-section .feed-loading, .feed-section .loading-spinner')).some(visible) || /加载中/.test(clean(document.querySelector('.load-more')?.textContent));
      out.empty = Array.from(document.querySelectorAll('.feed-section .empty-state, .feed-section .empty-message, .feed-section .feed-empty[role="status"]')).some(node => visible(node) && /暂无|没有|未找到|无结果/.test(clean(node.textContent)));
      out.notice = Array.from(document.querySelectorAll('[role="alert"], .toast, .batch-download-status')).filter(visible).map(n=>clean(n.textContent)).filter(text=>/下载|额度|登录|失败|成功|选择|授权|限制|请稍/.test(text)).filter(Boolean).join(' · ').slice(0,500);
      out.ready = out.channels.length > 0 && !out.loading && (cards.length > 0 || out.empty);
      out.signature = out.url + '|' + JSON.stringify(out.filters) + '|' + cards.length + '|' + (out.items[0]?.thumbnail || '') + '|' + (out.items[out.items.length-1]?.thumbnail || '') + '|' + JSON.stringify({batch:out.batch,count:out.batchCount,actions:out.batchActions,notice:out.notice,hasMore:out.hasMore,items:out.items.map(item=>[item.thumbnail,item.selected,item.saved])});
      return done();
    })()`;
  }

  static actionScript(key: string, label: string, expectedUrl: string): string {
    return `(() => {
      const result={ok:false,url:'',message:''};const done=()=>JSON.stringify(result);
      if(new URL(location.href).origin!=='https://qishuibizhi.com' || new URL(location.href).username || new URL(location.href).password || location.href!==${JSON.stringify(expectedUrl)}) return done();
      const key=${JSON.stringify(key)}, label=${JSON.stringify(label)};
      const parts=key.split(':'); const index=Number(parts[1]), sub=Number(parts[2]); let node=null;
      const clean=value=>String(value||'').replace(/\\s+/g,' ').trim();
      if(location.pathname==='/discover') {
        const group=document.querySelectorAll('section.discover-section')[index];
        if(parts[0]==='all') node=group?.querySelector('button.text-link');
        if(parts[0]==='category') node=group?.querySelectorAll('button.discover-category-card')[sub];
      } else if(location.pathname==='/category') {
        if(parts[0]==='channel') node=document.querySelectorAll('.gallery-tabs button[role="tab"]')[index];
        if(parts[0]==='filter') node=document.querySelectorAll('.filter-row')[index]?.querySelectorAll('.filter-options button')[sub];
        if(parts[0]==='batch-entry') node=document.querySelector('.batch-selection-entry');
        if(parts[0]==='batch') node=document.querySelector('.batch-download-actions')?.querySelectorAll('button')[index];
      }
      if(!node || node.disabled) return done();
      const actual=clean(node.querySelector('.discover-category-title')?.textContent || node.textContent);
      if(actual!==label) return done();
      if(location.pathname==='/discover') {
        const original=window.open;
        try {
          window.open=function(destination){try{const u=new URL(String(destination),location.href);if(u.origin==='https://qishuibizhi.com' && u.pathname==='/category' && !u.username && !u.password && !u.hash && Array.from(u.searchParams.keys()).every(k=>['kind','channel','sort','tag'].includes(k)) && ['image','video','brand','wide'].includes(u.searchParams.get('kind')) && ['phone','desktop'].includes(u.searchParams.get('channel')) && ['recommend','latest','popular'].includes(u.searchParams.get('sort'))) result.url=u.href;}catch(_){}return null;};
          node.click(); result.ok=Boolean(result.url);
        } finally {window.open=original;}
      } else {node.click();result.ok=true;}
      return done();
    })()`;
  }

  static cardActionScript(thumbnail: string, action: string, expectedUrl: string): string {
    return `(() => {
      if(new URL(location.href).origin!=='https://qishuibizhi.com' || new URL(location.href).username || new URL(location.href).password || location.pathname!=='/category' || location.href!==${JSON.stringify(expectedUrl)}) return false;
      const target=${JSON.stringify(thumbnail)}, action=${JSON.stringify(action)};
      const card=Array.from(document.querySelectorAll('.wallpaper-card')).find(n=>Array.from(n.querySelectorAll('img')).some(img=>(img.currentSrc||img.src)===target));
      if(!card) return false;
      const node=action==='save' ? card.querySelector('.save-button') : action==='select' ? card.querySelector('.card-image-button[role="checkbox"]') : null;
      if(!node || node.disabled) return false;node.click();return true;
    })()`;
  }

  static clearScript(expectedUrl: string): string {
    return `(() => {if(new URL(location.href).origin!=='https://qishuibizhi.com' || new URL(location.href).username || new URL(location.href).password || location.pathname!=='/category' || location.href!==${JSON.stringify(expectedUrl)})return '';const u=new URL(location.href);u.searchParams.delete('tag');return u.href;})()`;
  }
}
