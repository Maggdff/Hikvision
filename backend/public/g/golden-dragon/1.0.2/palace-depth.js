/* No engine dependency. Pass local URLs to original palace plates/artwork.
   This hook neither reads private player state nor modifies the game interaction tree. */
const clamp = (v, lo, hi) => Math.min(hi,Math.max(lo,v));
const finite = (v, d=0) => Number.isFinite(v)?v:d;
const pct = n => (finite(n)*100).toFixed(3)+'%';
const px = n => finite(n).toFixed(3)+'px';

/** Pure scenery motion function; every amplitude is measured in CSS pixels. */
export function castleFrame({time=0, x=0, y=0, low=false, mute=false, reduce=false}={}) {
  if(reduce) return {base:[0,0],far:[0,0],front:[0,0],fog:[0,0],haze:mute?.12:.23, lamps:[.30,.31,.27,.26]};
  const t=finite(time)*.001, q=low?.66:1, pX=clamp(finite(x),-1,1), pY=clamp(finite(y),-1,1);
  const b=.17*Math.sin(t*.39), c=.11*Math.sin(t*.322+.25);
  const d= pX*q, e=pY*q;
  return {
    base:[q*b+d*.40,q*c+e*.31],
    far:[q*b*.60+d*.21,q*c*.62+e*.17],
    front:[q*(b+.19*Math.sin(t*.46+.40))+d*1.10,q*(c+.09*Math.sin(t*.37-.27))+e*.65],
    fog:[q*(1.22*Math.sin(t*.19+.2))+d*.91,q*.74*Math.sin(t*.251+.3)+e*.28],
    haze:mute?.12:.23+.036*Math.sin(t*.46),
    lamps:[.30,.31,.27,.26].map((v,i)=>mute?v*.62:v+.087*Math.sin(t*(.98+i*.23)+1.1*i)+.024*Math.sin(t*3.12+i*1.5)),
  };
}

const optionalImage = async (url,className) => {
  if(!url)return null;
  const image = new Image();
  image.alt='';
  image.className='palace-plane palace-plane--'+className;
  image.decoding='async';
  image.draggable=false;
  image.setAttribute('aria-hidden','true');
  const settled = new Promise(resolve=>{
    image.onerror=()=>resolve(null);
    image.onload=()=>resolve(image);
  });
  image.src=url;
  try { await image.decode(); return image; }
  catch { return image.complete ? (image.naturalWidth?image:null) : await settled; }
};
function place(el,box){
  if(!Array.isArray(box)||box.length!==4||!box.every(Number.isFinite))return;
  el.style.left=pct(box[0]);el.style.top=pct(box[1]);el.style.width=pct(box[2]);el.style.height=pct(box[3]);
  el.style.right='auto';el.style.bottom='auto';
}
const make = (name) => {const e=document.createElement('span');e.className=name;e.setAttribute('aria-hidden','true');return e;};
const normalize = (value) => typeof value==='string'?{url:value}:value||{};
const setmove=(elem,xy)=>{
  elem?.style.setProperty('--pal-x',px(xy[0]));
  elem?.style.setProperty('--pal-y',px(xy[1]));
};

/**
 * Usage:
 * const depth = await mountImperialPalace({root:document.querySelector('.sanctum'),
 *   base:'./art/palace-base.webp', front:{url:'./art/palace-front.webp',rect:[0,0,1,1]},
 *   fog:{url:'./art/palace-mist.webp',rect:[-.08,.34,1.15,.23]},
 *   lamps:[{x:.07,y:.32,w:.10},{x:.93,y:.32,w:.10}] });
 * depth?.setEffect({ x:.5, y:.36, gain:.38 }); // 0..1 relative to art surface; no flicker bursts
 * depth?.setFxEnabled(false); // opt-out if the host app independently controls visual FX.
 *
 * Coordinates of optional transparent art and lanterns are normalized to the base art, not viewport.
 * `near` array supports e.g. independently placed full gilt left/right pillar alpha exports.
 * Quiet fallback: null return, original page background untouched if the new base cannot decode.
 */
export async function mountImperialPalace({
  root=null,base,far=null,front=null,near=[],fog=null,lamps=[],low,
  eventName='imperial-palace-light',fxSelector='#effects',
}={}) {
  if(typeof document==='undefined')return null;
  root=root||document.querySelector('.sanctum');
  if(!root||root.dataset.palaceActive==='true')return null;
  const a=normalize(base), e=normalize(front), f=normalize(fog), r=normalize(far);
  const n=Array.isArray(near)?near.map(normalize):[];
  const imgBase=await optionalImage(a.url,'base');
  if(!root.isConnected||!imgBase||root.dataset.palaceActive==='true')return null;
  const [imgFar,imgFront,imgFog,...nearImgs]=await Promise.all([
    optionalImage(r.url,'far'),optionalImage(e.url,'front'),optionalImage(f.url,'fog'),
    ...n.map(it=>optionalImage(it.url,'front')),
  ]);
  if(!root.isConnected||root.dataset.palaceActive==='true')return null;
  const depth=document.createElement('div');
  depth.className='palace-depth';
  depth.setAttribute('aria-hidden','true');
  depth.dataset.base='active';
  depth.dataset.foreground=(imgFront||nearImgs.some(Boolean))?'true':'false';
  const hw=imgBase.naturalHeight/imgBase.naturalWidth;
  const ra=clamp(finite(a.ratio,hw),.58,3.15);
  depth.style.setProperty('--pal-height', (ra*100).toFixed(4)+'cqw');
  depth.append(imgBase);
  if(imgFar){place(imgFar,r.rect);depth.append(imgFar);}
  const fogImage=imgFog;
  const hazeOpacity=clamp(finite(f.opacity,.23),0,.52);
  if(fogImage){place(fogImage,f.rect||[-.09,.30,1.18,.33]);depth.append(fogImage);}
  const foregrounds=[];
  const swinging=[];
  if(imgFront){place(imgFront,e.rect);depth.append(imgFront);foregrounds.push(imgFront);}
  nearImgs.forEach((im,i)=>{
    if(!im)return;
    const cfg=n[i];
    place(im,cfg.rect);
    if(Number.isFinite(cfg.opacity)) im.style.opacity=String(clamp(cfg.opacity,0,1));
    if(Number.isFinite(cfg.sway)&&cfg.sway>0){
      const u=Array.isArray(cfg.pivot)?finite(cfg.pivot[0],.5):.5;
      const v=Array.isArray(cfg.pivot)?finite(cfg.pivot[1]):0;
      im.classList.add('palace-plane--swing');
      im.style.transformOrigin=pct(clamp(u,0,1))+' '+pct(clamp(v,0,1));
      swinging.push({im,sway:clamp(cfg.sway,0,2.2),phase:finite(cfg.phase,i*2.7)});
    }
    depth.append(im);
    foregrounds.push(im);
  });
  const lightNodes=(Array.isArray(lamps)?lamps:[]).slice(0,8).map((it,i)=>{
    const data=it||{};
    const v=make('palace-light-emitter');
    v.style.setProperty('--pal-lamp-x',pct(clamp(finite(data.x,.5),0,1)));
    v.style.setProperty('--pal-lamp-y',pct(clamp(finite(data.y,.33),0,1)));
    v.style.setProperty('--pal-lamp-w',pct(clamp(finite(data.w,.105),.035,.22)));
    v.dataset.lamp=String(i+1);
    depth.append(v);
    return v;
  });
  const eventLight=make('palace-light-sweep');
  depth.append(eventLight,make('palace-dark-foot'));
  root.prepend(depth);
  root.dataset.palaceActive='true';
  const reduce=globalThis.matchMedia('(prefers-reduced-motion: reduce)');
  const fine=globalThis.matchMedia('(any-pointer: fine)');
  const isLow=typeof low==='boolean'?low:((navigator.hardwareConcurrency||8)<8||(navigator.deviceMemory||8)<=4||!fine.matches);
  const maxFps=isLow?14:20;
  const fxButton=root.querySelector(fxSelector);
  let enabled=true, visible=true, dead=false, raf=0, last=0, orientX=0,orientY=0, latestX=0,latestY=0;
  let light=0,wantedLight=0,xLight=.5,yLight=.35,lightUntil=0;
  let rect=root.getBoundingClientRect();
  let stateFrame=null;
  const setFxEnabled=(yes)=>{
    enabled=!!yes;
    depth.dataset.effects=String(enabled);
    if(!enabled){light=0;wantedLight=0;depth.style.setProperty('--pal-intensity','0');}
    if(reduce.matches)render(0,true);
  };
  const useButton=()=>{if(fxButton){const muted=fxButton.dataset.muted!==undefined ? fxButton.dataset.muted==='true' : fxButton.getAttribute('aria-pressed')==='true'; setFxEnabled(!muted);}};
  const render=(now,still=false)=>{
    orientX += (latestX-orientX)*.23;orientY += (latestY-orientY)*.23;
    const frame=castleFrame({time:now,x:orientX,y:orientY,low:isLow,mute:!enabled,reduce:still});
    stateFrame=frame;
    setmove(imgBase,frame.base);setmove(imgFar,frame.far);
    for(const el of foregrounds)setmove(el,frame.front);
    for(const node of swinging){
      const degrees=still||!enabled?0:node.sway*(isLow?.72:1)*Math.sin(now*.0011+node.phase);
      node.im.style.setProperty('--pal-angle',degrees.toFixed(3)+'deg');
    }
    setmove(fogImage,frame.fog);
    if(fogImage)depth.style.setProperty('--pal-haze',(frame.haze*(hazeOpacity/.23)).toFixed(4));
    if(lightNodes.length) {
      depth.style.setProperty('--pal-lx',px(frame.front[0]));
      depth.style.setProperty('--pal-ly',px(frame.front[1]));
      lightNodes.forEach((el,i)=>el.style.setProperty('--pal-lamp-opacity',frame.lamps[i%4].toFixed(4)));
    }
    if(still||!enabled){light=0;}
    else {
      if(now>lightUntil)wantedLight=0;
      light+=(wantedLight-light)*.24;
      if(Math.abs(light)<.005)light=0;
    }
    depth.style.setProperty('--pal-intensity',light.toFixed(4));
  };
  const tick=(now)=>{
    raf=0;
    if(dead||document.hidden||!visible||reduce.matches)return;
    if(now-last>=1000/maxFps-2){
      render(now);last=now;
    }
    raf=requestAnimationFrame(tick);
  };
  const sync=()=>{
    if(raf)cancelAnimationFrame(raf);
    raf=0;
    const live=!dead&&!document.hidden&&visible&&!reduce.matches;
    depth.dataset.live=String(live);
    depth.dataset.reduced=String(reduce.matches);
    if(live){last=0;raf=requestAnimationFrame(tick);}
    else {latestX=0;latestY=0;orientX=0;orientY=0;render(0,true);}
  };
  const move=(ev)=>{
    if(!fine.matches||ev.pointerType==='touch'||reduce.matches||!visible)return;
    if(rect.width<60||rect.height<60) return;
    latestX=clamp((ev.clientX-(rect.left+rect.width*.5))/(rect.width*.5),-1,1);
    latestY=clamp((ev.clientY-(rect.top+rect.height*.38))/(rect.height*.42),-1,1);
  };
  const zero=()=>{latestX=0;latestY=0;};
  const measure=()=>{rect=root.getBoundingClientRect()};
  const io=new IntersectionObserver(entries=>{visible=entries.some(it=>it.isIntersecting);sync();},{threshold:.06});
  io.observe(root);
  const ro=new ResizeObserver(measure);
  ro.observe(root);
  const mo=fxButton?new MutationObserver(useButton):null;
  mo?.observe(fxButton,{attributes:true,attributeFilter:['data-muted','aria-pressed']});
  const setEffect=({x=.5,y=.35,gain=0}={})=>{
    if(dead||!enabled||!visible||document.hidden||reduce.matches)return;
    const intensity=clamp(finite(gain)*.63,0,.47);
    // Projects new source only on meaningful fire values; slow decay when no pulses follow.
    if (intensity>.008) {
      xLight=clamp(finite(x,.5),.04,.96);
      yLight=clamp(finite(y,.35),.08,.91);
      depth.style.setProperty('--pal-light-x',pct(xLight));
      depth.style.setProperty('--pal-light-y',pct(yLight));
    }
    wantedLight=intensity;
    lightUntil=performance.now()+140;
  };
  const onLight=(ev)=>setEffect(ev.detail||{});
  root.addEventListener(eventName,onLight);
  root.addEventListener('pointermove',move,{passive:true});
  root.addEventListener('pointerleave',zero,{passive:true});
  globalThis.addEventListener('scroll',measure,{passive:true,capture:true});
  document.addEventListener('visibilitychange',sync);
  reduce.addEventListener('change',sync);
  useButton();sync();
  return {
    setEffect,setFxEnabled,
    stats:()=>({mounted:!dead,live:depth.dataset.live==='true',enabled,low:isLow,
      fpsCap:maxFps,base:[imgBase.naturalWidth,imgBase.naturalHeight],
      foregrounds:foregrounds.length,swinging:swinging.length,far:!!imgFar,fog:!!imgFog,lamps:lightNodes.length,
      effectGain:light,frame:stateFrame}),
    dispose(){
      if(dead)return;dead=true;sync();
      root.removeEventListener(eventName,onLight);
      root.removeEventListener('pointermove',move);
      root.removeEventListener('pointerleave',zero);
      globalThis.removeEventListener('scroll',measure,true);
      document.removeEventListener('visibilitychange',sync);
      reduce.removeEventListener('change',sync);
      io.disconnect();ro.disconnect();mo?.disconnect();
      depth.remove();delete root.dataset.palaceActive;
    },
  };
}
