import type { Segment } from "./model";
const S = 440, C = S/2, R = 196, TAU = 2*Math.PI;
const colors = ["#35483a","#26352e"];
type CanvasBackend = { setWheel(art: HTMLCanvasElement): void; draw(turns: number): void; destroy(): void };
function textureCanvas(): HTMLCanvasElement {
  const c = document.createElement("canvas");
  c.width = S*2; c.height = S*2;
  return c;
}
function ctx2d(c: HTMLCanvasElement): CanvasRenderingContext2D {
  const ctx = c.getContext("2d");
  if (!ctx) throw new Error("canvas_unavailable");
  return ctx;
}
function circle(ctx: CanvasRenderingContext2D, r: number, fill: string|CanvasGradient, stroke?: string, width=1) {
  ctx.beginPath(); ctx.arc(0,0,r,0,TAU); ctx.fillStyle=fill; ctx.fill();
  if (stroke) { ctx.strokeStyle=stroke; ctx.lineWidth=width; ctx.stroke(); }
}
function linear(ctx: CanvasRenderingContext2D,y1:number,y2:number, colors:string[]) {
  const g=ctx.createLinearGradient(0,y1,0,y2);
  colors.forEach((color,i)=>g.addColorStop(i/(colors.length-1),color));
  return g;
}
function paintWheel(segments:readonly Segment[]) {
  const c = textureCanvas(), ctx = ctx2d(c);
  ctx.scale(2,2); ctx.translate(C,C);
  circle(ctx,210,linear(ctx,-208,204,["#f8d689","#926225","#edba5b","#5f431d"]),"#31200b",2);
  circle(ctx,202,"#171c17","#e3b66b",1.5);
  const step=TAU/segments.length;
  for(let i=0;i<segments.length;i++){
    const s = segments[i]!, start = -Math.PI/2+i*step, end=start+step;
    ctx.beginPath(); ctx.moveTo(0,0); ctx.arc(0,0,R,start,end);ctx.closePath();
    const tone = s.k==="x2"?"#976223":s.k==="half"?"#672836":s.k==="zero"?"#555650":colors[i%2]!;
    const lite = s.k==="x2"?"#ffd47d":s.k==="half"?"#af4550":s.k==="zero"?"#a0a398":i%2?"#46584c":"#54705f";
    const g = ctx.createRadialGradient(0,0,24,0,0,R);
    g.addColorStop(0,tone);g.addColorStop(1,lite);
    ctx.fillStyle=g;ctx.fill();ctx.strokeStyle="#181b17";ctx.lineWidth=2;ctx.stroke();
    ctx.save();ctx.rotate(start+step/2);ctx.translate(.66*R,0);ctx.rotate(Math.PI/2);
    ctx.fillStyle=s.k==="x2"?"#231906":"#fff7df";
    ctx.textAlign="center";ctx.textBaseline="middle";ctx.font="800 31px sans-serif";
    if(s.k!=="x2"){ctx.shadowColor="#030704";ctx.shadowBlur=4;ctx.shadowOffsetY=1;}
    ctx.fillText(s.l,0,0,58);ctx.restore();
    ctx.save();ctx.rotate(start);ctx.translate(203,0);
    circle(ctx,4.6,"#8d5f26","#543013",1.1);circle(ctx,2.1,"#e4bb6a");ctx.restore();
  }
  circle(ctx,194,"#ffffff00","#ffebbc4e",1.2);
  return c;
}
function paintPointer() {
  const c=textureCanvas(),ctx=ctx2d(c);
  ctx.scale(2,2);ctx.translate(C,C);
  circle(ctx,46,"#151a17","#ecc478",2);
  circle(ctx,37,linear(ctx,-33,31,["#ffe5a6","#a97024","#f0be68","#6b461a"]),"#b17a2f",1);
  circle(ctx,30,"#2c3528","#734e24",1.2);
  ctx.save();ctx.rotate(Math.PI/4);ctx.fillStyle=linear(ctx,-18,19,["#ffefbf","#e7ae46","#9c692f"]);
  ctx.fillRect(-12,-12,24,24);ctx.restore();
  ctx.save();ctx.shadowBlur=7;ctx.shadowOffsetY=4;ctx.shadowColor="#000a";
  ctx.beginPath();ctx.moveTo(-16,-220);ctx.lineTo(16,-220);ctx.lineTo(9,-194);ctx.lineTo(0,-184);
  ctx.lineTo(-9,-194);ctx.closePath();ctx.fillStyle=linear(ctx,-220,-185,["#fff2c7","#c99235","#f3c97c"]);
  ctx.fill();ctx.shadowBlur=0;ctx.shadowOffsetY=0;
  ctx.strokeStyle="#372507";ctx.lineWidth=1.6;ctx.stroke();ctx.restore();
  return c;
}
function fallback(host: HTMLElement, pointer: HTMLCanvasElement): CanvasBackend {
  const canvas=textureCanvas(),ctx=ctx2d(canvas);
  canvas.dataset.renderer="canvas";host.replaceChildren(canvas);
  let art: HTMLCanvasElement | undefined;
  return {
    setWheel(value){ art=value; },
    draw(turns){
      ctx.clearRect(0,0,canvas.width,canvas.height);
      if(art){ctx.save();ctx.translate(S,S);ctx.rotate(turns*TAU);ctx.drawImage(art,-S,-S);ctx.restore();}
      ctx.drawImage(pointer,0,0);
    },
    destroy(){canvas.remove();}
  };
}

async function pixiBackend(pointer: HTMLCanvasElement) {
  const {Application, Sprite, Texture}=await import("pixi.js");
  const app=new Application();
  try {
    await app.init({ width:S,height:S,resolution:Math.min(2,window.devicePixelRatio||1), autoDensity:false,
      antialias:true, backgroundAlpha:0, preference:"webgl", autoStart:false, sharedTicker:false });
  } catch (error) {
    // Some devices have disabled WebGL; the vector-derived canvas remains usable.
    if (app.renderer) app.destroy({removeView:true});
    throw error;
  }
  const wheel = new Sprite();
  wheel.visible=false;
  const pt = new Sprite(Texture.from(pointer));
  for(const s of [wheel,pt]) {s.anchor.set(.5);s.position.set(C,C);}
  pt.width=pt.height=S;
  app.stage.addChild(wheel,pt);
  app.canvas.dataset.renderer="pixi";
  const backend: CanvasBackend={
    setWheel(art) {
      const old=wheel.texture;wheel.texture=Texture.from(art);
      wheel.width=wheel.height=S;wheel.visible=true;
      if(old!==Texture.EMPTY && old!==wheel.texture) old.destroy(true);
    },
    draw(turns) {wheel.rotation=turns*TAU;app.render();},
    destroy(){ app.destroy({removeView:true},{children:true,texture:true,textureSource:true}); }
  };
  return {canvas:app.canvas,backend};
}

export function mountRenderer(host: HTMLElement) {
  const pointer=paintPointer();
  let backend=fallback(host,pointer), dead=false, started=false, turns=0, key="", art:HTMLCanvasElement|undefined;
  return {
    setSegments(segments:readonly Segment[]){
      const normalized=JSON.stringify(segments);
      if (normalized===key) return;
      art=paintWheel(segments);key=normalized;
      backend.setWheel(art);backend.draw(turns);
      if(!started){
        started=true;
        void pixiBackend(pointer).then(result=>{
          if(dead) {result.backend.destroy();return;}
          if(art) result.backend.setWheel(art);
          result.backend.draw(turns);
          backend.destroy();backend=result.backend;host.replaceChildren(result.canvas);
        }).catch(()=>{/* A complete Canvas 2D renderer remains available. */});
      }
    },
    draw(t:number){turns=t;backend.draw(turns);host.style.setProperty('--rotation',t+'turn');},
    destroy(){dead=true;backend.destroy();}
  };
}
