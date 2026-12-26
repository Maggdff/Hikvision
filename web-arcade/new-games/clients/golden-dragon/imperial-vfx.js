// Imperial fire: hand-authored layered flame with an incandescent turbulent core,
// cooling vortices, drifting soot and short glints. Coordinates are viewport CSS pixels.
const TAU=Math.PI*2, sat=(v,a=0,b=1)=>Math.max(a,Math.min(b,v));
const hash=n=>{const v=Math.sin(n*127.1+311.7)*43758.5453;return v-Math.floor(v)};
const point=p=>p&&Number.isFinite(p.x)&&Number.isFinite(p.y);
// Shared with the golden point light in scene.js; no rapid strobe or camera exposure change.
export function imperialFlamePulse(timeMs){
  const t=(Number.isFinite(timeMs)?timeMs:0)*.001;
  return .941+.041*Math.sin(t*2.32)+.018*Math.sin(t*4.19+.31);
}
const ATLAS_CELL=96,ATLAS_COLS=6,ATLAS_FRAMES=36;
const ORB_SEEDS=Array.from({length:14},(_,i)=>({a:hash(i+879)*TAU,b:hash(i+579),c:hash(i+273)}));
function sheet(ink) {
  const c=document.createElement('canvas');c.width=c.height=96;
  const g=c.getContext('2d');if(!g)return c;
  ink(g);return c;
}
function radial(g,x,y,r,stops){
  const q=g.createRadialGradient(x,y,0,x,y,r);
  for(const [u,c] of stops)q.addColorStop(u,c);
  g.fillStyle=q;g.fillRect(x-r,y-r,2*r,2*r);
}
function makeStamps(){
  const haze=sheet(g=>{
    const s=[[0,'rgba(114,100,111,.54)'],[.55,'rgba(107,96,108,.28)'],[1,'rgba(67,55,70,0)']];
    for(let j=0;j<9;j++){const a=j*2.4,r=6+hash(j+4)*12;
      radial(g,48+Math.cos(a)*r,48+Math.sin(a)*r,16+hash(j+50)*14,s)}
  });
  const glow=sheet(g=>radial(g,48,48,47,[[0,'#ffeca4'],[.10,'rgba(255,183,55,.93)'],[.38,'rgba(255,106,9,.35)'],[.67,'rgba(224,51,9,.10)'],[1,'rgba(237,60,0,0)']]));
  const focus=sheet(g=>radial(g,48,48,45,[[0,'rgba(255,244,205,.89)'],[.16,'rgba(255,222,149,.71)'],
    [.4,'rgba(255,172,73,.29)'],[.72,'rgba(252,100,27,.07)'],[1,'rgba(239,68,12,0)']]));
  // Tight white-gold nucleus, with a steep yellow falloff. Separate from
  // the volume atlas, so it can brighten without flattening the flame shell.
  const nucleus=sheet(g=>radial(g,48,48,46,[
    [0,'#fffeed'],[.14,'#fff9d4'],[.31,'rgba(255,229,137,.89)'],
    [.48,'rgba(255,175,53,.44)'],[.70,'rgba(255,100,12,.13)'],[1,'rgba(255,76,3,0)']]));
  const heat=sheet(g=>{
    for(let j=0;j<6;j++){let a=j*2.4,r=3+hash(j+8)*11;
      radial(g,48+Math.cos(a)*r,48+Math.sin(a)*r,12+hash(j+40)*19,[
        [0,'rgba(255,227,135,.86)'],[.3,'rgba(255,164,39,.72)'],
        [.55,'rgba(255,89,8,.58)'],[.83,'rgba(198,43,5,.22)'],[1,'rgba(188,38,3,0)']]);}
  });
  const core=sheet(g=>radial(g,48,48,45,[
    [0,'rgba(255,219,127,.82)'],[.2,'rgba(255,167,46,.73)'],[.48,'rgba(202,67,10,.53)'],
    [.69,'rgba(127,33,3,.29)'],[.86,'rgba(137,40,5,.10)'],[1,'rgba(118,22,1,0)']]));
  function smokeShape(side,lit){
    return sheet(g=>{
      for(let j=0;j<16;j++){
        const u=j/15,puff=Math.sin(Math.PI*u),fray=hash(j+104+side)*8;
        const r=5+u*16+fray,fade=puff*(lit?.14:.17)*(1-u*.73);
        const x=47+side*(3+14*u)*Math.sin(u*6.8)+fray*.62,y=86-u*67;
        radial(g,x,y,r,[[0,lit?`rgba(188,147,116,${fade})`:`rgba(108,113,127,${fade})`],
          [.49,lit?`rgba(153,119,102,${fade*.37})`:`rgba(115,116,128,${fade*.39})`],[1,'rgba(88,78,87,0)']]);
      }
    });
  }
  const wisps=[smokeShape(1,false),smokeShape(-1,true)];
  const spill=sheet(g=>radial(g,48,48,47,[
    [0,'rgba(203,103,34,.67)'],[.29,'rgba(168,58,16,.35)'],
    [.61,'rgba(122,33,9,.16)'],[1,'rgba(96,27,9,0)']]));
  return {glow,focus,haze,heat,core,nucleus,wisps,spill};
}
export function createImperialVFX(canvas){
  const g=canvas?.getContext?.('2d',{alpha:true});
  if(!g)return{render(){},dispose(){}};
  const {glow,focus,haze,heat,core,nucleus,wisps,spill}=makeStamps();
  const atlas=new Image();
  atlas.decoding='async';atlas.src=new URL('./imperial-orb.webp',import.meta.url).href;
  let anchorX=0,anchorY=0,orbOpacity=0,impactMs=-1;
  let left=0,top=0,w=0,h=0,dpr=0,stale=true,disposed=false,dirty=null,last=-1,low=false;
  const refresh=()=>stale=true;
  const ro=typeof ResizeObserver==='function'?new ResizeObserver(refresh):null;
  ro?.observe(canvas);window.addEventListener('resize',refresh);window.addEventListener('scroll',refresh,true);
  function size(){
    const r=canvas.getBoundingClientRect();left=r.left;top=r.top;w=r.width;h=r.height;
    dpr=Math.min(window.devicePixelRatio||1,low?1:1.5);
    if(w>0&&h>0){const ww=Math.max(1,Math.round(w*dpr)),hh=Math.max(1,Math.round(h*dpr));
      if(canvas.width!==ww||canvas.height!==hh){canvas.width=ww;canvas.height=hh;dirty=null;}
      g.setTransform(dpr,0,0,dpr,0,0);
    }stale=false;
  }
  function clear(){if(dirty){g.clearRect(dirty.l,dirty.t,dirty.r-dirty.l,dirty.b-dirty.t);dirty=null}}
  function area(x,y,l,t,r,b){const q={l:Math.floor(x-l-3),t:Math.floor(y-t-3),r:Math.ceil(x+r+3),b:Math.ceil(y+b+3)};
    if(!dirty){dirty=q;return;}
    dirty.l=Math.min(q.l,dirty.l);dirty.t=Math.min(q.t,dirty.t);
    dirty.r=Math.max(q.r,dirty.r);dirty.b=Math.max(q.b,dirty.b);
  }
  function stamp(tex,x,y,r,opacity,ry=r){if(r<=0||opacity<.006)return;
    g.globalAlpha=sat(opacity);g.drawImage(tex,x-r,y-ry,r*2,ry*2);}
  function atlasCell(frame,x,y,r,alpha){
    const i=(frame+ATLAS_FRAMES)%ATLAS_FRAMES;
    g.globalAlpha=sat(alpha);g.drawImage(atlas,i%ATLAS_COLS*ATLAS_CELL,Math.floor(i/ATLAS_COLS)*ATLAS_CELL,
      ATLAS_CELL,ATLAS_CELL,x-r,y-r,r*2,r*2);
  }
  function paintOrb(x,y,t,v,f){
    const pulse=imperialFlamePulse(t*1000),power=orbOpacity*(1-.66*f),rr=(20.8+1.05*Math.sin(t*1.91))*v;
    area(x,y,(low?66:76)*v,(low?96:124)*v,(low?66:76)*v,60*v);
    // Low-contrast local spill on masonry, never a full-screen flash. The actor
    // also receives its own physically shaded point light in WebGL.
    g.globalCompositeOperation='screen';
    stamp(spill,x-10*v,y+22*v,(low?37:52)*v,.26*pulse*power,(low?20:28)*v);
    // Fine elliptical, interrupted filaments read as magic at a glance rather
    // than as a flat circle or a new UI adornment. Back/front arcs use
    // different translucency to pick out the orb's actual volume.
    const rv=rr*1.34, rot=-.37+.08*Math.sin(t*.72), theta=t*.91;
    g.strokeStyle='#ffe2a1';g.globalAlpha=.24*power;g.lineWidth=.72*v;
    g.beginPath();g.ellipse(x,y,rv,rv*.67,rot,theta,theta+1.31);g.stroke();
    g.strokeStyle='#dc9847';g.globalAlpha=.18*power;g.lineWidth=.66*v;
    g.beginPath();g.ellipse(x,y,rv+.52*v,rv*.68,rot,theta+2.29,theta+4.31);g.stroke();
    if(!low){
      const a=theta+.77,ca=Math.cos(a),sa=Math.sin(a),cr=Math.cos(rot),sr=Math.sin(rot);
      stamp(focus,x+rv*(ca*cr-.67*sa*sr),y+rv*(ca*sr+.67*sa*cr),3.8*v,.36*power);
    }
    g.globalCompositeOperation='source-over';
    const smoke=(foreground)=>{
      const lo=foreground?3:0,hi=foreground?(low?4:6):(low?2:3);
      for(let j=lo;j<hi;j++){
        const seed=ORB_SEEDS[j],age=(t*(.27+seed.c*.15)+seed.b)%1;
        const dist=age*age;
        const direction=seed.b<.45?-1:1;
        const xw=x+direction*(9+age*13+dist*11)*v+v*(4+6*age)*Math.sin(t*.85+age*7+seed.a);
        const yw=y-(9+age*(low?45:62))*v,r=(9+age*(low?10:16))*v;
        const fade=Math.sin(Math.PI*age)**1.35;
        stamp(wisps[foreground?1:0],xw,yw,r,power*fade*(foreground?.67:.76),r*1.42);
      }
    };
    smoke(false);
    g.globalCompositeOperation='screen';
    stamp(heat,x,y+rr*.03,rr*1.58,.22*pulse*power);
    // The atlas is a genuinely 3D raymarched, tilt-rotating density volume.
    // Two neighboring frames are blended in high quality; low uses one draw.
    if(atlas.complete&&atlas.naturalWidth>=ATLAS_CELL*ATLAS_COLS){
      const phase=(t*.455*ATLAS_FRAMES)%ATLAS_FRAMES,frame=Math.floor(phase),u=phase-frame;
      const radius=rr*1.76;
      if(low)atlasCell(frame,x,y,radius,power*pulse*.81);
      else {
        atlasCell(frame,x,y,radius,power*pulse*.88*(1-u));
        atlasCell(frame+1,x,y,radius,power*pulse*.88*u);
      }
    } else {
      stamp(core,x,y,rr*1.58,power*pulse*.83);
      stamp(heat,x+rr*.21*Math.cos(2.86*t),y-rr*.21*Math.sin(2.86*t),rr*.82,power*pulse*.34);
    }
    // Keep the flame body orange and dimensional; raise only the center
    // and three moving internal seams. The low tier retains the same atlas cost.
    const cx=x+rr*.11*Math.cos(t*2.07),cy=y-rr*(.07+.055*Math.sin(t*1.72));
    g.globalCompositeOperation='lighter';
    stamp(nucleus,cx,cy,rr*(.53+.026*Math.sin(t*2.32)),.82*pulse*power,rr*.48);
    const loops=low?2:3;
    for(let j=0;j<loops;j++){
      const a=t*(1.05+j*.13)+j*TAU/3;
      const k=rr*(.47+j*.105), b=.56+.11*j;
      g.lineWidth=(.84-j*.10)*v;g.lineCap='round';
      g.strokeStyle=j===0?'#ffedaa':'#ffba4d';
      g.globalAlpha=(j===0?.49:.36)*pulse*power;
      g.beginPath();g.ellipse(cx,cy,k,k*b,-.5+j*.63,a,a+1.20+j*.13);g.stroke();
    }
    // The thinner outer tongues split and taper as they wrap and lift off the
    // volume. Uneven lengths, center heat, and rounded wax-free contours.
    g.globalCompositeOperation='lighter';
    const count=low?4:6;
    for(let j=0;j<count;j++){
      const a=j/count*TAU+t*1.93+.38*Math.sin(t*1.28+j*2.11),q=ORB_SEEDS[j+2];
      const flow=.51+.49*Math.sin(t*(3.34+q.c*.38)+q.a);
      const sx=Math.cos(a),sy=Math.sin(a),tx=-sy,ty=sx;
      const X=x+sx*rr*(.75+q.b*.16),Y=y+sy*rr*(.82+q.b*.09);
      const lng=(.39+.31*q.b+.43*flow)*rr,rise=(.18+.18*flow+.15*q.c)*rr,tip=.61+.20*q.c;
      const cross=(.079+.075*q.c)*rr,off=(.24+.29*q.b)*rr;
      const endX=X+tx*lng+sx*rise*.63,endY=Y+ty*lng+sy*rise*.63-rise*.62;
      const guideX=X+tx*lng*tip+sx*(off+rise*.31),guideY=Y+ty*lng*tip+sy*(off+rise*.31)-rise*.38;
      g.globalAlpha=power*pulse*(.17+.28*flow);
      g.fillStyle=j%3?'#ff8b2b':'#ffbd55';g.beginPath();
      g.moveTo(X-tx*lng*.24,Y-ty*lng*.24);
      g.bezierCurveTo(X+sx*(cross+rise*.77),Y+sy*(cross+rise*.77),
        guideX+sx*cross,guideY+sy*cross,endX,endY);
      g.bezierCurveTo(guideX-sx*cross*.95,guideY-sy*cross*.95,
        X-sx*cross*.71,Y-sy*cross*.71,X-tx*lng*.24,Y-ty*lng*.24);
      g.fill();
      g.globalAlpha=power*pulse*(.23+.31*flow);
      g.lineWidth=(.58+.44*q.c)*v;g.lineCap='round';
      g.strokeStyle=j%3===1?'#ffd994':'#fff0ba';g.beginPath();g.moveTo(X,Y);
      g.quadraticCurveTo(guideX-sx*cross*.59,guideY-sy*cross*.59,
        endX-tx*lng*.15,endY-ty*lng*.15);g.stroke();
    }
    g.globalCompositeOperation='source-over'; smoke(true);
    g.globalCompositeOperation='lighter';
    // Track the previous position of each spark analytically to show its travel
    // direction without allocations or storing particles between frames.
    for(let j=0;j<(low?6:11);j++){
      const {a,b,c}=ORB_SEEDS[j],age=(t*(.52+.32*c)+b)%1;
      const angle=a+1.64*age-.2*Math.sin(t*1.7+b*7);
      const r=rr*(.67+age*(.58+.55*b));
      const cx=Math.cos(angle),sy=Math.sin(angle);
      const xx=x+cx*r+age*age*8*v,yy=y+sy*r*.72-age*(16+b*19)*v;
      const dx=cx*1.8-sy*2.4,dy=sy*1.6+cx*1.5-(1.9+b*2.7);
      g.globalAlpha=(Math.sin(Math.PI*age)**1.24)*(.49+.32*c)*power*pulse;
      g.lineWidth=(.62+b*.52)*v;g.strokeStyle=j%3?'#ffaa37':'#ffdd88';g.beginPath();
      g.moveTo(xx-dx*v*.65,yy-dy*v*.65);g.lineTo(xx,yy);g.stroke();
    }
  }
  function paintSpine(row,t,v,f){
    if(!row?.length)return;
    const n=Math.min(row.length,low?3:6), power=1-.31*f;
    for(let j=0;j<n;j++){
      const p=row[n>1?Math.round(j*(row.length-1)/(n-1)):0];
      if(!point(p))continue;
      const x=p.x-left,y=p.y-top;
      const vx=Number.isFinite(p.dx)?sat(p.dx,-4,4):0,vy=Number.isFinite(p.dy)?sat(p.dy,-4,4):-1;
      const mag=Math.hypot(vx,vy)||1,ux=vx/mag,uy=Math.min(-.38,vy/mag-.16);
      const q=ORB_SEEDS[j+4],a=(t*(.74+q.b*.55)+q.c)%1,bloom=Math.sin(a*Math.PI);
      const L=(10.1+6.0*bloom+q.b*4.2)*v*(low?.85:1),kick=(.75+q.c*2.7)*v,
        bend=(Math.sin(t*4.9+q.a)*1.9+Math.sin(t*7.8+q.b*8)*1.6)*v;
      const ex=x+ux*L*.51+bend,ey=y+uy*L, cx=x+ux*L*.50-bend,cy=y+uy*L*.51;
      area(x,y,33*v,53*v,33*v,22*v);
      g.globalCompositeOperation='screen';
      stamp(heat,x+ux*3.0*v,y+uy*4*v,(5.5+2.3*bloom)*v,.29*power);
      g.globalCompositeOperation='lighter';
      g.fillStyle=j%3?'#ff8430':'#ffc069';g.globalAlpha=power*(.24+.37*bloom);
      g.beginPath();g.moveTo(x-kick*.46,y);
      g.bezierCurveTo(cx-kick,cy+kick*.36,cx+kick*.63,cy-kick*.52,ex,ey);
      g.bezierCurveTo(cx+kick*1.66,cy-kick*.21,cx+kick*.57,cy+kick*.81,x+kick*.4,y);
      g.closePath();g.fill();
      g.strokeStyle='#ffe4ac';g.globalAlpha=power*(.19+.39*bloom);g.lineWidth=.75*v;
      g.beginPath();g.moveTo(x,y);g.quadraticCurveTo(cx+kick*.39,cy,ex,ey+v*1.8);g.stroke();
      const age=(t*(.43+q.c*.23)+q.a/TAU)%1;
      const xx=x+ux*14.0*v*age+(q.b-.52)*12*v*age,yy=y-(7+age*31)*v;
      g.fillStyle='#ffc15d';g.globalAlpha=power*.65*Math.sin(age*Math.PI);
      g.fillRect(xx,yy,.90*v,(1.2+.92*age)*v);
      if(!low&&j%2===0){
        g.globalCompositeOperation='source-over';
        stamp(wisps[j%2],x+ux*13*v*age,y-(6+age*25)*v,7*v,.25*Math.sin(Math.PI*age)*power,12*v);
      }
    }
  }
  function paintGround(p,t,v,f){
    const x=p.x-left,y=p.y-top, s=v*(Number.isFinite(p.scale)?sat(p.scale,.52,1.3):1);
    const r=77*s, d=13*s, spin=t*.69, pulse=.91+.09*Math.sin(t*2.07), hot=(.9+.10*f)*pulse;
    area(x,y,91*s,32*s,91*s,21*s);
    g.globalCompositeOperation='screen';
    stamp(spill,x,y+1.1*s,r*1.12,.20*hot,d*1.35);
    g.strokeStyle='#d78c3a';g.lineWidth=.74*s;g.globalAlpha=.26*hot;g.beginPath();
    g.ellipse(x,y,r,d,0,3.33,6.32);g.stroke();
    g.strokeStyle='#e6ab58';g.globalAlpha=.36*hot;g.lineWidth=.82*s;g.beginPath();
    g.ellipse(x,y,r,d,0,.13,2.88);g.stroke();
    g.strokeStyle='#f3c777';g.globalAlpha=.28*hot;g.lineWidth=.62*s;
    g.beginPath();g.ellipse(x,y,r*.91,d*.79,0,spin,spin+1.14);g.stroke();
    if(!low){
      g.strokeStyle='#ba6f32';g.globalAlpha=.24*hot;g.lineWidth=.64*s;
      g.beginPath();g.ellipse(x,y,r*.81,d*.70,0,spin+Math.PI,spin+Math.PI+1.07);g.stroke();
    }
    for(let j=0;j<(low?4:7);j++){
      const q=ORB_SEEDS[j+1],a=(t*(.27+.17*q.b)+q.c)%1, theta=q.a+spin*.83+a*.29;
      const xx=x+Math.cos(theta)*r*(.83+q.b*.19),yy=y+Math.sin(theta)*d*(.86+q.b*.16)-a*(8+8*q.c)*s;
      const alpha=.49*hot*Math.sin(a*Math.PI)**1.25;
      g.fillStyle=j%3?'#ffbf63':'#ffe39a';g.globalAlpha=alpha;
      g.fillRect(xx,yy,.92*s,(.77+a*.85)*s);
    }
  }
  function paintEyes(eyes,t,v,f){
    if(!eyes)return;
    const eu=imperialFlamePulse(t*1000+260);
    for(let j=0;j<2;j++){
      const p=Array.isArray(eyes)?eyes[j]:eyes[j===0?'left':'right'];
      if(!point(p))continue;
      const x=p.x-left,y=p.y-top;
      area(x,y,9*v,9*v,9*v,9*v);
      g.globalCompositeOperation='screen';
      stamp(glow,x,y,(4.6+1.02*f)*v,eu*(.21+.16*f),(3.7+f*.67)*v);
      stamp(focus,x-v*.25,y-v*.25,(1.35+f*.44)*v,.34*eu,(1.07+.33*f)*v);
    }
  }
  // Tiny tongue and ember trails emit at the tracked tail point, never as a
  // glow over the entire actor. The normalized bend follows tail tangent,
  // while hot gas rises out of it in screen space.
  function paintTail(tail,t,v){
    const x=tail.x-left,y=tail.y-top;
    const dx=Number.isFinite(tail.dx)?tail.dx:0,dy=Number.isFinite(tail.dy)?tail.dy:-1;
    const mag=Math.hypot(dx,dy),ux=mag>.00001?dx/mag:0,uy=mag>.00001?dy/mag:-1;
    const nx=-uy,ny=ux,pulse=imperialFlamePulse(t*1000+.67);
    const L=(low?24:27)*v+(3*Math.sin(t*3.3)+2.3*Math.sin(t*6.14))*v;
    area(x,y,61*v,80*v,61*v,58*v);
    const px=s=>x+ux*L*s+(2.1*Math.sin(t*7+s*4)+1.25*Math.sin(t*3+s*7))*v*s;
    const py=s=>y+uy*L*s-(7.8+Math.max(0,uy)*16)*v*s*s;
    g.globalCompositeOperation='source-over';
    for(let j=0;j<(low?2:3);j++){
      const q=ORB_SEEDS[j+5],a=(t*(.33+.21*q.b)+q.c)%1;
      const s=.45+.63*a,side=j%2?1:-1,r=(3.8+7.3*a)*v;
      stamp(wisps[j%2],px(s)+side*nx*4.2*v+a*Math.sin(t*2+q.a)*10*v,
        py(s)+side*ny*3.6*v-(7+22*a)*v,r,.46*Math.sin(a*Math.PI),r*1.2);
    }
    g.globalCompositeOperation='screen';
    for(let j=0;j<(low?3:4);j++){
      const s=j*.18;
      stamp(heat,px(s),py(s),(7.45-2.9*s)*v,pulse*(.36-.14*s));
    }
    g.globalCompositeOperation='lighter';
    const n=low?4:6;
    for(let j=0;j<n;j++){
      const q=ORB_SEEDS[j+7],a=(t*(1.18+q.b*.60)+q.c)%1,shape=Math.sin(a*Math.PI);
      const s=.081+j*.45/n+a*.44,sd=j%2?1:-1;
      const baseS=Math.max(0,s*.45-(j<2?.10:0)),endS=Math.min(1,s+.19+a*.20);
      const x0=px(baseS),y0=py(baseS),w=v*(1.15+q.c*1.66)*(.48+.52*shape);
      const flare=sd*v*(.64+shape*4.76),pull=(q.b+shape*.56)*3.0*v;
      const x1=px(s)+nx*flare,y1=py(s)+ny*flare-pull,
        x2=px(endS)+nx*flare*.43,y2=py(endS)+ny*flare*.43-2.8*shape*v;
      g.globalAlpha=pulse*(.29+.40*shape);g.fillStyle=j%3?'#ff933a':'#ffcf75';g.beginPath();g.moveTo(x0,y0);
      g.bezierCurveTo(x1+nx*w+ux*w,y1+ny*w+uy*w,x1+nx*w,y1+ny*w-pull*.60,x2,y2);
      g.bezierCurveTo(x1-nx*w,y1-ny*w,x0+nx*w*.37,y0+ny*w*.37,x0,y0);g.fill();
      if(j%2===0){
        g.globalAlpha=pulse*(.26+.46*shape);g.strokeStyle='#ffe6a7';g.lineWidth=(.58+.28*q.c)*v;
        g.beginPath();g.moveTo(x0,y0);g.quadraticCurveTo(x1,y1,x2,y2);g.stroke();
      }
    }
    for(let j=0;j<(low?5:8);j++){
      const q=ORB_SEEDS[j],a=(t*(.61+.61*q.b)+q.c)%1;
      const s=.66+.47*a,jitter=(q.b-.5)*12*v*a;
      const xx=px(s)+nx*jitter+a*a*7.5*v,yy=py(s)+ny*jitter-(4+a*14)*v;
      g.globalAlpha=Math.sin(Math.PI*a)*.64*pulse;
      g.strokeStyle=j%3?'#ffb861':'#ffebb0';g.lineWidth=.75*v;g.beginPath();
      g.moveTo(xx,yy);g.lineTo(xx-ux*1.25*v,yy-(uy*1.25-1.16)*v);g.stroke();
    }
  }
  function render({time,mouth,target,orb,tail,spine,eyes,ground,fire=0,reduce=false,ambient=true,quality='high'}={}){
    if(disposed)return;
    if((quality==='low')!==low){low=quality==='low';stale=true}
    if(stale)size();
    const hasMouth=point(mouth), hasOrb=ambient&&point(orb), hasTail=ambient&&point(tail);
    const hasSpine=ambient&&Array.isArray(spine)&&spine.length>0, hasEyes=ambient&&eyes, hasGround=ambient&&point(ground);
    if(!w||!h||reduce||document.hidden||(!hasMouth&&!hasOrb&&!hasTail&&!hasSpine&&!hasEyes&&!hasGround&&orbOpacity<.007)){
      clear();last=-1;impactMs=-1;orbOpacity=0;return;
    }
    const ms=Number.isFinite(time)?time:performance.now();
    const f=hasMouth&&point(target)?sat(Number(fire)||0):0;
    // Ambient at 18fps; spectacle 30fps. The rig and all authoritative clocks stay independent.
    if(ms>=last&&ms-last<(f>.01?(low?42:32):(low?70:54))&&last>=0)return;
    const dt=last<0?40:Math.max(0,Math.min(400,ms-last));
    last=ms;clear();
    if(f<=.008)impactMs=-1;
    if(!ambient&&f<=.006){orbOpacity=0;return;}
    if(hasOrb){anchorX=orb.x;anchorY=orb.y;}
    const opacityTarget=hasOrb?1:0;
    orbOpacity+=(opacityTarget-orbOpacity)*(1-Math.exp(-dt/(hasOrb?115:85)));
    if(orbOpacity<.007)orbOpacity=0;
    const mX=hasMouth?mouth.x-left:0,mY=hasMouth?mouth.y-top:0,v=sat(w/390,.60,1.6),t=ms*.001;
    const dx=f?target.x-mouth.x:0,dy=f?target.y-mouth.y:0,len=Math.hypot(dx,dy);
    const ux=len?dx/len:0,uy=len?dy/len:1,nx=-uy,ny=ux;
    const ph=t*6.3;
    // Projected path bends subtly. Endpoints never wander off the server-selected art.
    const arc=Math.min(21*v,len*.075);
    function xy(u,k,amp=1){
      const bell=4*u*(1-u);
      const bend=bell*(arc+amp*v*(Math.sin(u*14-ph+k)*4+Math.sin(u*29+ph*.62-k)*1.7));
      return [mX+dx*u+nx*bend,mY+dy*u+ny*bend];
    }
    if(hasGround)paintGround(ground,t,v,f);
    g.globalCompositeOperation='source-over';
    if(ambient&&hasMouth){
      area(mX,mY,57*v,105*v,77*v,43*v);
      const count=low?4:6;
      for(let j=0;j<count;j++){
        const a=(t*(.14+hash(j+10)*.06)+j/count)%1;
        const drift=(10*Math.sin(a*4+j*1.7)+a*(16+hash(j+45)*11))*v;
        const size=(6+a*(17+hash(j+11)*12))*v;
        stamp(haze,mX+drift,mY-(7+a*53)*v,size,.19*Math.sin(a*Math.PI));
      }
      g.globalCompositeOperation='lighter';
      for(let j=0;j<(low?4:8);j++){
        const a=(t*(.29+hash(j)*.28)+hash(j+72))%1;
        const xx=mX+v*(Math.sin(a*4+j*3.6)*(2+a*8)+(hash(j+38)-.5)*32*a);
        const yy=mY+v*(-9-a*(25+hash(j+5)*54));
        const op=.64*Math.sin(Math.PI*a);
        g.globalAlpha=op;g.fillStyle=j%3?'#ffc361':'#ff8c36';g.fillRect(xx,yy,1.1*v,(1.6+a)*v);
      }
    }
    if(hasSpine)paintSpine(spine,t,v,f);
    if(hasEyes)paintEyes(eyes,t,v,f);
    if(orbOpacity>0)paintOrb(anchorX-left,anchorY-top,t,v,f);
    if(hasTail)paintTail(tail,t,v);
    if(f>.008&&len>3){
      area(mX,mY,78*v,78*v,78*v,78*v);
      area(mX+dx,mY+dy,78*v,78*v,78*v,78*v);
      const front=sat(f*3.5),width=(5.5+7.5*f)*v;
      g.globalCompositeOperation='source-over';
      const N=low?14:22;
      for(let j=0;j<N;j++){
        const u=(j+.35)/N*front;
        const [x,y]=xy(u,1);
        const rad=width*(.36+Math.sqrt(u)*.9)*(1+.18*Math.sin(u*33-ph));
        stamp(heat,x,y,rad*1.67,.42*f);
        if(j%4===0)stamp(haze,x+nx*.76*rad,y+ny*.76*rad-4*v,rad*1.36,.19*f);
      }
      // Closed, asymmetric tongues rather than uniform bright strokes.
      g.globalCompositeOperation='lighter';
      for(let j=0;j<(low?9:16);j++){
        const raw=(t*(1.20+hash(j+14)*.59)+hash(j+32))%1;
        const u=raw*front, [x,y]=xy(u,j*.6);
        const side=(j%2?1:-1),s=side*width*(.18+.54*raw),cx=x+nx*s,cy=y+ny*s;
        const lng=Math.min(len*.145,width*(1.4+hash(j+86)*2.35))*front*(.65+.35*raw);
        const wide=width*(.12+.18*hash(j+64)),eps=side*(.45+.65*hash(j+2))*width;
        g.globalAlpha=f*(.15+.42*Math.sin(raw*Math.PI));
        g.fillStyle=j%4?'#ff8723':'#ffc853';
        g.beginPath();g.moveTo(cx,cy);
        g.quadraticCurveTo(cx+ux*lng*.53+nx*(eps+wide),cy+uy*lng*.53+ny*(eps+wide),cx+ux*lng+nx*eps*.5,cy+uy*lng+ny*eps*.5);
        g.quadraticCurveTo(cx+ux*lng*.4+nx*(eps-wide),cy+uy*lng*.4+ny*(eps-wide),cx,cy);g.fill();
      }
      stamp(glow,mX,mY,width*2.14,.8*f);
      const [ex,ey]=xy(front,0,0);stamp(glow,ex,ey,(15+10*f)*v,.73*f);
      if(front>.997){
        if(impactMs<0)impactMs=ms;
        const age=Math.max(0,(ms-impactMs)/1000), radius=(7+25*(1-Math.exp(-5.4*age)))*v;
        const decay=f*Math.min(1,age/.06)*Math.exp(-2.73*age);
        if(decay>.012){
          g.lineWidth=(.92+.68*decay)*v;g.globalAlpha=.69*decay;g.strokeStyle='#ffdf95';
          g.beginPath();g.ellipse(ex,ey,radius,radius*.68,-.26,.22,3.46);g.stroke();
          if(!low){
            g.globalAlpha=.42*decay;g.lineWidth=.86*v;g.strokeStyle='#ffc65c';
            g.beginPath();g.ellipse(ex,ey,radius*.91,radius*.62,-.26,3.64,6.14);g.stroke();
          }
          stamp(focus,ex,ey,(11+8*decay)*v,.55*decay);
        }
        // Only a single local fork, well below full-screen flashes.
        const beat=(t*.92)%1, bolt=sat(1-Math.abs(beat-.52)/.08)*f;
        if(bolt>.01&&!low){
          g.globalAlpha=.68*bolt;g.strokeStyle='#ffe5a4';g.lineWidth=.85*v;g.beginPath();
          const side=hash(Math.floor(t*.92))>.5?1:-1;
          g.moveTo(ex,ey);g.lineTo(ex+9*side*v,ey-6*v);g.lineTo(ex+4*side*v,ey-10*v);
          g.lineTo(ex+18*side*v,ey-22*v);g.stroke();
        }
        for(let j=0;j<(low?9:16);j++){
          const life=(t*1.65+hash(j+43))%1,a=hash(j+4)*TAU,r=(3+life*(9+hash(j+54)*26))*v;
          const xx=ex+Math.cos(a)*r,yy=ey+Math.sin(a)*r-life*(1-life)*12*v;
          g.globalAlpha=(1-life)*f*.8;g.strokeStyle=j%3?'#ffc054':'#fff0aa';g.lineWidth=v;
          g.beginPath();g.moveTo(xx,yy);g.lineTo(xx+Math.cos(a)*(1+life)*v,yy+Math.sin(a)*(1+life)*v);g.stroke();
        }
      }
    }
    g.globalAlpha=1;g.lineCap='butt';g.globalCompositeOperation='source-over';
  }
  function dispose(){if(disposed)return;clear();disposed=true;ro?.disconnect();window.removeEventListener('resize',refresh);window.removeEventListener('scroll',refresh,true);}
  return {render,dispose,resize:refresh};
}
