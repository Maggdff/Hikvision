import {Application,Container,Sprite,Texture,Rectangle} from 'pixi.js';
import 'pixi.js/unsafe-eval';
import {GW,GH,bowlCoords,foods,values,wheelScale,wheelOX,wheelOY} from './layout';
type Layer={id:string,x:number,y:number,w:number,h:number,pivot?:[number,number],parent?:string|null,motion?:string,anchor?:[number,number],variants?:string};
type Manifest={pages:string[],sprites:Record<string,[number,number,number,number,number]>,groups:{farm:Layer[],wheel:Layer[],cat:Layer[],food:Layer[],ui:Layer[]},bulbs?:[number,number][],catCanvas?:number[], wheelPlateCenter?:[number,number], catExpressions?:Record<string,string[]>};
type Motion={root:Container;style:string;phase:number;ax:number;ay:number;angle:number};
type Lookup=Record<string,Texture>;
export type View={selected:number|null;allowed:number[];myBets:number[];history:number[];reveal:number;winning:boolean;phase:'betting'|'result'|null;betting:boolean};
const idleView:View={selected:null,allowed:[],myBets:[],history:[],reveal:-1,winning:false,phase:null,betting:false};
export function buildScene(host:HTMLElement){
 let disposed=false,app:Application|null=null,sampler=()=>{},cleanup=()=>{},state:View=idleView;
 let makeIcon:(id:string)=>HTMLCanvasElement|null=()=>null;
 const origin=new URL('./assets/scene/',document.baseURI),view=host.closest('article')!;
 const ready=(async()=>{
  const raw=await fetch(new URL('manifest.json',origin));if(!raw.ok)throw Error('لم تصل حزمة الرسومات');
  const m:Manifest=await raw.json();const images=await Promise.all(m.pages.map(async path=>{const i=new Image();i.src=new URL(path,origin).href;await i.decode();return i}));
  if(disposed)return;
  app=new Application();
  const setup={width:GW,height:GH,resolution:Math.min(2,Math.max(1,devicePixelRatio*Math.min(innerWidth/GW,1))),autoDensity:true,autoStart:false,antialias:true,backgroundColor:0x76bade,preference:'webgl' as const,sharedTicker:false};
  try{await app.init(setup)}catch{app=new Application(); await app.init({...setup,preference:'canvas'})}
  if(disposed){app.destroy({removeView:true});return}
  const canvas=app.canvas; canvas.setAttribute('aria-hidden','true');canvas.dataset.renderer=app.renderer.name;host.replaceChildren(canvas);
  makeIcon=(id)=>{const box=m.sprites[id];if(!box)return null;const [pi,x,y,w,h]=box,im=images[pi]!;const c=document.createElement('canvas');c.width=w;c.height=h;c.setAttribute('aria-hidden','true');c.getContext('2d')?.drawImage(im,x,y,w,h,0,0,w,h);return c};
  const pages=images.map(i=>Texture.from(i));const tx:Lookup={};
  for(const [id,[page,x,y,w,h]] of Object.entries(m.sprites))tx[id]=new Texture({source:pages[page]!.source,frame:new Rectangle(x,y,w,h)});
  const root=app.stage,anim:Motion[]=[];
  const size=(s:Sprite,w:number,h:number)=>{s.width=w;s.height=h;return s};
  const put=(parent:Container,id:string,x:number,y:number,w?:number,h?:number)=>{const tex=tx[id];if(!tex)throw new Error('missing art: '+id);const s=new Sprite(tex);s.label=id;s.position.set(x,y);size(s,w??tex.width,h??tex.height);parent.addChild(s);return s};
  function placeLayer(parent:Container,group:string,l:Layer){return put(parent,group+'/'+l.id,l.x,l.y,l.w,l.h)}
  function motion(n:Container,style:string,phase=0){anim.push({root:n,style,phase,ax:n.x,ay:n.y,angle:n.rotation})}
  for(const l of m.groups.farm){const node=placeLayer(root,'farm',l);if(l.pivot){node.pivot.set(l.pivot[0]-l.x,l.pivot[1]-l.y);node.position.set(...l.pivot)}
    if(l.motion)motion(node,l.motion,l.x*.013)}
  const floor=m.groups.ui.find(v=>v.id==='wood-stage');if(floor)placeLayer(root,'ui',floor);
  const wheel=new Container();wheel.label='working-wheel';wheel.scale.set(wheelScale);wheel.position.set(wheelOX,wheelOY);root.addChild(wheel);
  const get=(id:string)=>{const l=m.groups.wheel.find(l=>l.id===id);if(!l)throw new Error('missing wheel registration: '+id);return l};
  placeLayer(wheel,'wheel',get('wheel-stand'));placeLayer(wheel,'wheel',get('wheel-frame'));if(tx['wheel/stand-front'])placeLayer(wheel,'wheel',get('stand-front'));
  const lamps:Sprite[]=[];
  if(m.bulbs?.length&&tx['wheel/bulb-off']&&tx['wheel/bulb-on'])for(const [x,y] of m.bulbs){
   const a=get('bulb-off');const off=put(wheel,'wheel/bulb-off',x,y,a.w,a.h);off.anchor.set(.5);const on=put(wheel,'wheel/bulb-on',x,y,a.w,a.h);on.anchor.set(.5);lamps.push(on)}
  placeLayer(wheel,'wheel',get('center-bezel'));
  let catGroup=new Container();catGroup.label='character-rig';catGroup.scale.set(.208);catGroup.position.set(288-512*.208,397-512*.208);root.addChild(catGroup);
  let headIdle:Sprite|null=null,headBase:Sprite|null=null;const catLayers=new Map<string,Container>();const bodyRig=new Container();catGroup.addChild(bodyRig);motion(bodyRig,'breath'); const faceRig=new Container();faceRig.pivot.set(495,546);faceRig.position.set(495,546);motion(faceRig,'head');
  for(const l of m.groups.cat){if(l.id==='head-idle')continue;const id='cat/'+l.id;const rig=new Container();rig.label=id;const pivot=l.pivot??[l.x,l.y];
    rig.pivot.set(...pivot);rig.position.set(...pivot);if(l.id==='head')bodyRig.addChild(faceRig);const supergroup=l.id==='head'||l.parent==='head'?faceRig:bodyRig;supergroup.addChild(rig);const sp=put(rig,id,l.x,l.y,l.w,l.h);catLayers.set(l.id,rig);if(l.id==='head'){headBase=sp;const alt=m.groups.cat.find(x=>x.id==='head-idle');if(alt){headIdle=put(rig,'cat/head-idle',alt.x,alt.y,alt.w,alt.h);headIdle.visible=false}}
    if(l.motion)motion(rig,l.motion)}

  const highlights:Sprite[]=[],hshots:Sprite[]=[],mults:Sprite[]=[];
  const canonical=m.wheelPlateCenter??[512,135],plate=get('plate'),halo=get('plate-highlight');
  bowlCoords.forEach(([cx,cy],i)=>{
    // Preserve correct occlusion: rear of bowl -> dish -> front rim when an independent rim is available.
    put(root,'wheel/plate',cx+(plate.x-canonical[0]!)*wheelScale,cy+(plate.y-canonical[1]!)*wheelScale,plate.w*wheelScale,plate.h*wheelScale);
    const h=put(root,'wheel/plate-highlight',cx+(halo.x-canonical[0]!)*wheelScale,cy+(halo.y-canonical[1]!)*wheelScale,halo.w*wheelScale,halo.h*wheelScale);h.visible=false;highlights.push(h);
    const id='food/'+foods[i],t=tx[id]!,spec=m.groups.food.find(l=>l.id===foods[i])!;const factor=Math.min(spec.w/t.width,spec.h/t.height);
    const art=put(root,id,cx,cy+9,t.width*factor,t.height*factor);art.anchor.set(...(spec.anchor??[.5,.85] as [number,number]));hshots.push(art);
    const lip=m.groups.wheel.find(l=>l.id==='plate-front');if(lip)put(root,'wheel/plate-front',cx+(lip.x-canonical[0]!)*wheelScale,cy+(lip.y-canonical[1]!)*wheelScale,lip.w*wheelScale,lip.h*wheelScale);
  });
  const ui=(id:string)=>{const l=m.groups.ui.find(l=>l.id===id);return l?placeLayer(root,'ui',l):null};
  // Paint plate and timer medallions/wood plaques only if present; overlay the current state as text in the DOM.
  const detail=(id:string,x:number,y:number,w:number,h:number)=>tx['ui/'+id]?put(root,'ui/'+id,x,y,w,h):null;
  bowlCoords.forEach(([x,y])=>{const m=detail('multiplier-badge',x+30,y-56,35,35);if(m)mults.push(m)});
  ui('timer-medallion');ui('status-plaque');

  const chips:Sprite[]=[];
  for(const id of ['control-panel','chip-10','chip-50','chip-100','chip-500','chip-1k','chip-5k','value-plaque','balance-ribbon','button-exit','button-help','button-music','button-sound','balance','logo','round-plaque','history-strip','history-button','leaderboard-button']){
   const s=ui(id);if(s&&id.startsWith('chip-'))chips.push(s)}
  for(const [i,id] of ['salad','pizza'].entries()){const t=tx['food/'+id]!;const scale=Math.min(108/t.width,84/t.height);const g=put(root,'food/'+id,i?451:123,704,t.width*scale,t.height*scale);g.anchor.set(.5,1)}ui('salad-plaque');ui('pizza-plaque');
  const histGroup=new Container();root.addChild(histGroup);let lastHist='',lastView:View|null=null;
  const reduced=matchMedia('(prefers-reduced-motion: reduce)'), particles:Sprite[]=[];
  const sparkIds=Object.keys(tx).filter(k=>/^ui\/(?:fx[-_])?(star|spark|glint|particle)(\b|[-_])/.test(k));
  if(sparkIds.length)for(let i=0;i<12;i++){const s=put(root,sparkIds[i%sparkIds.length]!,0,0,12+i%5,12+i%5);s.anchor.set(.5);s.visible=false;particles.push(s)}
  let t=0,mark=0,raf=0,rendered=0;let lastPhase:View['phase']=null,reactAt=-9999;
  const redraw=()=>{if(disposed||!app)return;
    const v=state,drawn=v.reveal;
    for(let i=0;i<8;i++){highlights[i]!.visible=i===drawn||!!v.myBets[i];highlights[i]!.alpha=i===drawn?1:.7;
      const f=hshots[i]!;f.alpha=1;f.tint=0xffffff}
    chips.forEach((c,i)=>{const n=values[i]!;const yes=v.allowed.includes(n);
      c.visible=yes;if(yes)c.x=288+72*(v.allowed.indexOf(n)-(v.allowed.length-1)/2)-c.width*(.5-c.anchor.x);c.alpha=1;c.tint=yes?0xffffff:0xb7ac9a;const old=c as Sprite&{baseY?:number};old.baseY??=c.y;c.y=old.baseY+(n===v.selected?-4:0)});
    const key=v.history.join(',');if(key!==lastHist){lastHist=key;histGroup.removeChildren().forEach(n=>n.destroy());for(const [j,n] of v.history.slice(-5).reverse().entries()){
      const x=91+j*57,y=970;const rim=detailHistory(m,tx);if(rim){const med=put(histGroup,rim,x,y,49,49);med.anchor.set(.5)}
      const tex=tx['food/'+foods[n]];if(!tex)continue;const sc=Math.min(38/tex.width,35/tex.height);const e=put(histGroup,'food/'+foods[n],x,y,tex.width*sc,tex.height*sc);e.anchor.set(.5)
    }}
    if(v.phase!==lastPhase){if(v.phase==='result')reactAt=t;lastPhase=v.phase}
    const surprise=v.phase==='result'&&t-reactAt<.64&&!reduced.matches;
    const blink=!reduced.matches&&((t+1.3)%5.9<.14);
    const shut=!headIdle||blink||v.phase==='result'&&!surprise;
    if(headIdle&&headBase){headIdle.visible=!shut;headBase.visible=shut}
    for(const id of ['eye-left-closed','eye-right-closed']){const e=catLayers.get(id);if(e)e.visible=shut}
    const expression=surprise?'surprise-motion':shut?(v.phase==='result'?'joy':'blink'):'idle-open';if(view.dataset.expression!==expression)view.dataset.expression=expression;
    lastView=v;app.render();rendered++;
  };
  function run(now:number){if(disposed||!app)return;raf=requestAnimationFrame(run);
    if(document.hidden||view.hidden||now-mark<(reduced.matches?150:1000/32)&&lastView===state)return;const dt=mark?Math.min(.05,(now-mark)/1000):0;mark=now;t+=dt;
    if(!reduced.matches){for(const {root:n,style,phase,ax,ay,angle} of anim){
      if(style==='windmill')n.rotation=angle+t*.67;else if(style==='cloud'){n.x=ax+Math.sin(t*.07+phase)*3.7}
      else if(style==='reflection'){n.x=ax+Math.sin(t*1.1+phase)*1.2;n.alpha=.83+.12*Math.sin(t*1.3+phase)}
      else if(style==='paw')n.rotation=angle+(.017*Math.sin(t*2.4)+(state.winning?.015*Math.sin(t*9):0));
      else if(style==='head'){const recoil=state.phase==='result'&&t-reactAt<.64?Math.sin(Math.PI*Math.max(0,t-reactAt)/.64):0;n.rotation=angle+.0055*Math.sin(t*.84)-.007*recoil;n.y=ay-2.5*recoil;}else if(style==='tail')n.rotation=angle+.018*Math.sin(t*1.48);
      else if(style==='ear')n.rotation=angle+.019*Math.pow(Math.max(0,Math.sin(t*2.05+phase)),9);
      else if(style==='breath')n.y=ay+Math.sin(t*1.99)*1.1;
    } lamps.forEach((s,i)=>s.alpha=.5+.45*Math.sin(i*.7+t*1.9));
    for(let i=0;i<particles.length;i++){const s=particles[i]!,win=state.winning&&state.reveal>=0;s.visible=win; if(win){const c=bowlCoords[state.reveal]!,u=(t*.7+i/particles.length)%1,a=i*2.399;s.position.set(c[0]+Math.cos(a)*(15+u*62),c[1]-18+Math.sin(a)*(12+u*57)-u*12);s.alpha=(1-u)*.94;s.rotation=.6*u+i}}}
    redraw()
  }
  sampler=()=>{if(lastView!==state)redraw()};redraw();raf=requestAnimationFrame(run);
  view.dataset.art='ready';view.dataset.atlasCount=String(pages.length);view.dataset.spriteCount=String(Object.keys(tx).length);
  cleanup=()=>{cancelAnimationFrame(raf);app?.destroy({removeView:true},{children:true});Object.values(tx).forEach(k=>k.destroy());pages.forEach(k=>k.destroy(true));};return true;
 })().catch(e=>{if(!disposed){view.dataset.art='error';view.dataset.artError=e instanceof Error?e.message:String(e);host.textContent='تعذّر تحميل رسومات المزرعة.'}return false});
 return{ready,icon(id:string){return makeIcon(id)},render(v:View){state=v;sampler()},destroy(){disposed=true;cleanup()}}
}
function detailHistory(m:Manifest,t:Lookup){return ['history-medal','token-rim'].map(k=>'ui/'+k).find(k=>!!t[k])}
