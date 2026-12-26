import {rotateView} from './model';
export interface Disc{id:number;x:number;y:number;alpha:number}
export interface Aim {x:number;y:number;a:number;power:number;blocked:boolean;pulling?:boolean}
function paint(id:number){
 const c=document.createElement('canvas');c.width=c.height=128;const g=c.getContext('2d')!;
 const tones=id<0?['#ffecaa','#d7a153','#815025']:id===0?['#ff8a74','#b12e31','#601a23']:id<=9?['#ffffe9','#f4dcb3','#937d55']:['#676360','#292a29','#111211'];
 const r=49;g.shadowColor='#40251085';g.shadowBlur=5;g.shadowOffsetY=5;
 const grad=g.createRadialGradient(46,42,2,64,66,58);grad.addColorStop(0,tones[0]);grad.addColorStop(.6,tones[1]);grad.addColorStop(1,tones[2]);
 g.beginPath();g.arc(64,60,r,0,2*Math.PI);g.fillStyle=grad;g.fill();g.shadowColor='transparent';g.lineWidth=2.7;g.strokeStyle=tones[2];g.stroke();
 for(const rad of [41,35,18]){g.lineWidth=rad===35?1:2;g.strokeStyle=rad===35?tones[0]:tones[2];g.beginPath();g.arc(64,60,rad,0,2*Math.PI);g.stroke();}
 for(let i=0;i<12;i++){let a=i*Math.PI/6;g.beginPath();g.arc(64+Math.cos(a)*28,60+Math.sin(a)*28,1.8,0,Math.PI*2);g.fillStyle=tones[2];g.fill();}
 return c;
}
export function mountDiscs(host:HTMLElement) {
 const arts=new Map<number,HTMLCanvasElement>(), key=(i:number)=>i<0?-1:i===0?0:i<=9?1:10;
 for(const i of [-1,0,1,10])arts.set(i,paint(i));
 const fallback=document.createElement('canvas');fallback.width=fallback.height=900;
 fallback.className='tt-discs';fallback.dataset.renderer='canvas';host.appendChild(fallback);
 const ctx=fallback.getContext('2d')!;
 let live=true;let data:Disc[]=[],side=0,aim:Aim|undefined;
 let renderPixi:(()=>void)|undefined, destroyPixi:(()=>void)|undefined;
 const aimCanvas=document.createElement('canvas');aimCanvas.width=aimCanvas.height=900;aimCanvas.className='tt-discs tt-guide';host.appendChild(aimCanvas);const guide=aimCanvas.getContext('2d')!;
 let updateArt:(id:number)=>void=()=>{};
 const replaceArt=(event:Event)=>{
   const {key,canvas}=(event as CustomEvent<{key:number;canvas:HTMLCanvasElement}>).detail;
   const target=arts.get(key)?.getContext('2d');if(!live||!target)return;
   target.clearRect(0,0,128,128);target.drawImage(canvas,13,9,102,102);
   updateArt(key);draw();
 };
 window.addEventListener('arcade-disc',replaceArt);
 function draw(){
   guide.setTransform(.9,0,0,.9,0,0);guide.clearRect(0,0,1000,1000);
   if(aim){const {x,y,a,power,blocked,pulling}=aim,dx=Math.sin(a),dy=-Math.cos(a);
     let length=125+410*power;const rr=51;for(const disc of data)if(disc.id>=0){const [vx,vy]=rotateView(disc.x,disc.y,side),rx=vx-x,ry=vy-y,proj=rx*dx+ry*dy,perp2=rx*rx+ry*ry-proj*proj;if(proj>0&&perp2<rr*rr){const hit=proj-Math.sqrt(rr*rr-perp2);if(hit>0)length=Math.min(length,hit);}}
     if(dx!==0)length=Math.min(length,(dx>0?975-x:25-x)/dx);if(dy<0)length=Math.min(length,(25-y)/dy);length=Math.max(31,length);
     const tail=Math.min(112,20+95*power),ex=x+dx*length,ey=y+dy*length;
     guide.lineCap='round';guide.setLineDash(pulling?[14,10]:[7,10]);guide.lineWidth=pulling?9:4;guide.strokeStyle=blocked?'#b22d24':pulling?'#1f6e5e':'#67502eb0';guide.beginPath();guide.moveTo(x+dx*33,y+dy*33);guide.lineTo(ex,ey);guide.stroke();guide.setLineDash([]);
     if(pulling&&power>0){guide.beginPath();guide.moveTo(ex-dx*22+dy*13,ey-dy*22-dx*13);guide.lineTo(ex,ey);guide.lineTo(ex-dx*22-dy*13,ey-dy*22+dx*13);guide.stroke();guide.strokeStyle='#a44f21';guide.lineWidth=5;guide.beginPath();guide.moveTo(x-dx*31,y-dy*31);guide.lineTo(x-dx*tail,y-dy*tail);guide.stroke();}
   }
   Object.assign(host,{arcadeDiscs:data.map(d=>[d.id,...rotateView(d.x,d.y,side),d.alpha])});
   window.dispatchEvent(new Event('arcade-discs'));
   if(document.documentElement.dataset.glb==='live')return;
   if(renderPixi){renderPixi();return;}
   ctx.setTransform(.9,0,0,.9,0,0);ctx.clearRect(0,0,1000,1000);
   for(const d of data){const [x,y]=rotateView(d.x,d.y,side),w=(d.id<0?29:22)*128/49*d.alpha;ctx.globalAlpha=d.alpha;ctx.drawImage(arts.get(key(d.id))!,x-w*.5,y-w*60/128,w,w);}ctx.globalAlpha=1;
 }
 void (async()=>{
   const {Application,Sprite,Texture}=await import('pixi.js');if(!live)return;
   const app=new Application();try{await app.init({width:1000,height:1000,resolution:1,antialias:true,preference:'webgl',backgroundAlpha:0,autoStart:false,sharedTicker:false});}catch{if(app.renderer)app.destroy({removeView:true});return;}
   if(!live){app.destroy({removeView:true});return;}
   const textures=new Map([...arts].map(([k,v])=>[k,Texture.from(v)]));const sprites=new Map<number,InstanceType<typeof Sprite>>();
   updateArt=id=>textures.get(id)?.source.update();
   app.canvas.className='tt-discs';app.canvas.dataset.renderer='pixi';fallback.replaceWith(app.canvas);
   renderPixi=()=>{for(const s of sprites.values())s.visible=false;for(const d of data){let s=sprites.get(d.id);if(!s){s=new Sprite(textures.get(key(d.id)));s.anchor.set(.5,60/128);sprites.set(d.id,s);app.stage.addChild(s);}const xy=rotateView(d.x,d.y,side);s.position.set(...xy);s.width=s.height=(d.id<0?29:22)*128/49*d.alpha;s.alpha=d.alpha;s.visible=true;}app.render();};
   destroyPixi=()=>{app.destroy({removeView:true},{children:true});for(const t of textures.values())t.destroy(true);};draw();
 })().catch(()=>{/* Rendering continues on the 2D layer. */});
 return {set(d:Disc[],s:number,a?:Aim){data=d;side=s;aim=a;draw();},destroy(){window.removeEventListener('arcade-disc',replaceArt);live=false;destroyPixi?.();fallback.remove();aimCanvas.remove();}};
}
