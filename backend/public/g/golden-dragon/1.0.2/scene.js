import {createAlphaDragon} from './alpha-dragon.js';
import {dragonMotion} from './dragon-motion.js';

/* V08 candidate: activates only after an approved, authentic transparent painting
 * AND its hand-checked full-texture landmark data are installed. No fake art. */
export async function createCourt(canvas, callbacks={}){
 const q=new URL(location.href).searchParams.get('quality');
 const low=q==='low'||(q!=='high'&&(navigator.hardwareConcurrency<=6||
    navigator.deviceMemory&&navigator.deviceMemory<=4||matchMedia('(pointer:coarse)').matches));
 const url=new URL('./art/dragon/hero.webp',import.meta.url);
 const res=await fetch(new URL('./art/dragon/landmarks.json',import.meta.url));
 if(!res.ok)throw Error('Approved dragon artwork landmarks have not been installed.');
 const cfg=await res.json();
 const land=cfg.landmarks||cfg;
 for(const k of ['head','neck','jaw','mouth','chest','body','front','rear','tailBase','tailMid','tail','orb','leftEye','rightEye']){
  const p=land[k];
  if(!p||![Array.isArray(p)?p[0]:p.u,Array.isArray(p)?p[1]:p.v].every(Number.isFinite))throw Error('Dragon artwork requires calibrated '+k+' anchor');
 }
 const crestNames=['crest1','crest2','crest3','crest4','crest5','crest6'];
 const rig=await createAlphaDragon(canvas,{url:url.href,landmarks:land,low,
  invalidate:s=>s==='lost'?callbacks.lost?.():callbacks.restored?.()});
 let stage=canvas.getBoundingClientRect(), active=true, reduced=false, round=null,time=()=>0, start=0, frame=null;
 let baseline=null, current={phase:'idle',stageAngle:0,fire:0,visibleWinner:null,deformation:0};
 let pixels=low?.82:Math.min(globalThis.devicePixelRatio||1,1.45);
 let loops=0, sluggish=0, check=performance.now();
 const measure=()=>{stage=canvas.getBoundingClientRect()};
 const ro=new ResizeObserver(measure);ro.observe(canvas);
 window.addEventListener('scroll',measure,{passive:true,capture:true});
 function relative(name){
  const a=rig.project(name);
  return a?{x:stage.left+a.x,y:stage.top+a.y}:null;
 }
 function onFrame(ms){
  frame=requestAnimationFrame(onFrame);
  if(document.hidden||!active||stage.width<2||stage.height<2)return;
  if(!start)start=ms;
  const target=round?.outcome?callbacks.target?.(round.outcome):null;
  const mid=Number.isFinite(target?.x)?target.x:.5;
  const s=dragonMotion({round,now:time(),elapsed:ms-start,reduce:reduced,targetX:mid});
  const pose=rig.draw({
   time:ms,width:stage.width,height:stage.height,dpr:pixels,turn:s.turn,lift:s.lift,
   fire:s.fire,roar:s.roar,slide:s.slide,zoom:s.zoom,
   roll:reduced?0:-.07*s.slide+.03*s.fire,reduce:reduced,active,
  });
  if(!pose)return;
  const mouth=relative('mouth'),orb=(!reduced&&s.phase!=='orbit'&&s.phase!=='fire')?relative('orb'):null;
  const tip=relative('tailSpark')??relative('tail'),base=relative('tailMid');
  const spine=reduced?null:crestNames.map((key,i)=>{ const p=relative(key); return p?{...p,dx:i<3?-.55:.56,dy:-1}:null; });
  const eyes=reduced?null:[relative('leftEye'),relative('rightEye')];
  const ground=reduced?null:{x:stage.left+stage.width*.5,y:stage.bottom-stage.width*.047};
  let tail=null;
  if(!reduced&&tip&&base){
   const x=tip.x-base.x,y=tip.y-base.y,r=Math.hypot(x,y)||1;
   tail={...tip,dx:x/r,dy:Math.min(-.22,y/r-.32)};
  }
  if(mouth&&tip){
   const span=Math.hypot(mouth.x-tip.x,mouth.y-tip.y)/Math.max(1,stage.width);
   baseline??=span;
   current={phase:s.phase,stageAngle:0,dragonAngle:s.turn,fire:s.fire,visibleWinner:s.winner,
    tailAttached:true,tailVisible:!!tail,deformation:reduced?0:Math.abs(span-baseline),
    turn:s.turn,poseTime:s.time,roar:s.roar,animationTime:reduced?0:s.time/1000,
    renderer:'sprite-2.5d',imageReady:true};
  }
  callbacks.frame?.({time:ms,mouth,orb,tail,spine,eyes,ground,id:s.winner,fire:s.fire,reduce:reduced,ambient:active,low});
  if(++loops&&ms-check>1800){
   const fps=rig.stats().fps;if(fps>0&&fps<18)sluggish++;else sluggish=0;
   if(sluggish>=2&&pixels>.78){pixels=Math.max(.78,pixels-.08);sluggish=0;}
   loops=0;check=ms;
  }
 }
 frame=requestAnimationFrame(onFrame);
 return {
  update(next,clock,reduce,isActive){
   round=next;time=clock;reduced=reduce;
   if(active&&!isActive)callbacks.frame?.({time:performance.now(),reduce:true,ambient:false,fire:0,low});
   active=isActive;
  },
  stats(){return {...rig.stats(),...current,imageReady:rig.stats().ready,renderer:'sprite-2.5d',usesModel:false};},
  dispose(){cancelAnimationFrame(frame);rig.dispose();ro.disconnect();window.removeEventListener('scroll',measure,true);}
 };
}
