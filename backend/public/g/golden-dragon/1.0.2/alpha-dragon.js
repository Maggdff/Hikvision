/**
 * Gold dragon 2.5D sprite skin: one supplied RGBA painting, caudal and cervical
 * bone weighting measured over the opaque silhouette, dynamic point/triangle warp,
 * + named moving attachment points. All pixels come from the supplied artwork.
 * No package dependency. One indexed call on WebGL; bounded Canvas fallback.
 */
const TAU=2*Math.PI, sq=x=>x*x;
const clamp=(x,a=0,b=1)=>Math.max(a,Math.min(b,x));
const smoother=x=>(x=clamp(x),x*x*(3-2*x));
const defaults={
 head:[.51,.33,.20],neck:[.67,.38,.23],jaw:[.50,.43,.15],
 chest:[.70,.53,.25], body:[.45,.68,.29], front:[.69,.63,.15], rear:[.29,.70,.15],
 tailBase:[.36,.78,.18],tailMid:[.54,.85,.16],tail:[.73,.88,.15],
 mouth:[.50,.41],orb:[.77,.59],leftEye:[.45,.33],rightEye:[.55,.33]
};
const B=['head','neck','jaw','chest','body','front','rear','tailBase','tailMid','tail'];
const ATT=['mouth','orb','tail','leftEye','rightEye'];
export {defaults as DEFAULT_DRAGON_LANDMARKS};
/* Local tracing of existing pixels on the same approved 1355×1161 ImageGen art.
 * These are deformation lines only, never drawn. Fall back to generic breathing
 * for a different approved portrait; do not bind this artist's landmarks to it. */
const W=1355,H=1161,uvpx=(x,y)=>[x/W,y/H];
const approvedLand={
 whiskerLeft:uvpx(432,181),whiskerRight:uvpx(1008,258),
 raisedClaw:uvpx(1158,554),clawCrown:uvpx(1164,459),clawFar:uvpx(1243,549),
 hornLeft:uvpx(533,40),hornRight:uvpx(831,13)
};
const drawnLines=[
 [[581,348],[535,374],[480,388],[439,364],[432,323],[458,282],[466,243],[447,225],[426,205],[433,184]],
 [[719,348],[763,365],[820,382],[868,365],[886,336],[897,303],[929,274],[965,257],[1007,257]],
 [[1051,663],[1107,619],[1153,568],[1168,534]],
 [[1153,564],[1144,532],[1137,498],[1158,462],[1172,461]],
 [[1172,566],[1208,542],[1238,553],[1259,579],[1264,611]]
].map(xs=>xs.map(([x,y])=>uvpx(x,y)));
function authoredProfile(art,ar){
 return Math.abs(ar-W/H)<.023&&Math.abs(art.head.u-.479)<.020&&Math.abs(art.head.v-.218)<.033&&Math.abs(art.front.u-.833)<.035;
}
function lineWeight(u,v,line,ar,width){
 let best=Infinity,follow=0;
 for(let i=1;i<line.length;i++){
   const [x,y]=line[i-1],e=(line[i][0]-x)*ar,f=line[i][1]-y;
   const d=(u-x)*ar,g=v-y;
   const t=clamp((d*e+g*f)/(e*e+f*f));const d2=sq(d-t*e)+sq(g-t*f);
   if(d2<best){best=d2;follow=(i-1+t)/(line.length-1);}
 }
 return smoother(1-Math.sqrt(best)/width)*smoother((follow-.018)/.74);
}
function localArt(u,v,ar,profile){
 if(!profile)return [0,0,0,0,0];
 return drawnLines.map((line,i)=>lineWeight(u,v,line,ar,[.042,.043,.095,.058,.063][i]));
}
export function breathingSignal(ms){
 const p=((ms/1000+.62)%5.9+5.9)%5.9;
 return p<2.03?smoother(p/2.03):p<5.21?1-smoother((p-2.03)/3.18):0;
}
export function irisSignal({time=0,fire=0,roar=0,reduce=false}={}){
 return reduce?0:clamp(.08+.24*breathingSignal(time)+.36*clamp(roar)+.48*clamp(fire));
}
function secondaryPose(t,opts){
 const b=breathingSignal(t*1000),r=clamp(opts.roar||0),f=clamp(opts.fire||0),l=clamp(opts.lift||0);
 if(opts.reduce)return null;
 // Organic delayed follows: loose whisker ends lag the head, foredigits curl into their orb grip.
 const t1=t*TAU/3.62,t2=t*TAU/4.81;
 return [Math.sin(t1-.61),Math.sin(t1-.95),Math.sin(t2+.51),Math.sin(t2-.24),b,r,f,l];
}
function moveDetails(u,v,w,start,m){
 if(!m)return [0,0];
 const [a,b,c,d,i,r,f,l]=m;
 const L=w[start],R=w[start+1],P=w[start+2],A=w[start+3],E=w[start+4];
 const grip=.041+.066*i+.21*r+.13*f;
 const fingers=Math.max(A,E);
 return [
   L*(-.004+.010*a-.014*r-.007*f)+R*(.005+.008*b+.012*r+.005*f)+
    P*(.007*c+.011*l-.003*f)+fingers*(.885-u)*grip+E*.005*d,
   L*(.010*b-.015*r+.006*f)+R*(.009*a-.013*r+.003*f)+
    P*(.009*d-.010*i-.014*l)+fingers*(.463-v)*grip-A*.005*c+E*.005*b
 ];
}
export function normalizeLandmarks(incoming={}){
  const r={};
  for(const [n,p] of Object.entries({...defaults,...incoming})){
    const q=Array.isArray(p)?{u:p[0],v:p[1],radius:p[2],bind:p[3]}:{...p};
    if(!Number.isFinite(q.u)||!Number.isFinite(q.v))throw Error('Invalid dragon landmark: '+n);
    r[n]={u:clamp(q.u,-.35,1.35),v:clamp(q.v,-.35,1.35),radius:clamp(q.radius||.18,.045,.55),bind:q.bind};
  }
  return r;
}
function boundsFromMask(alpha,mw,mh){
  let xmin=mw-1,xmax=0,ymin=mh-1,ymax=0,solid=0;
  for(let y=0;y<mh;y++)for(let x=0;x<mw;x++){
    const a=alpha[y*mw+x];
    if(a>54){xmin=Math.min(xmin,x);xmax=Math.max(xmax,x);ymin=Math.min(ymin,y);ymax=Math.max(ymax,y);solid++;}
  }
  if(solid<24)throw Error('The alpha dragon artwork has no visible silhouette.');
  if(solid>=mw*mh*.987)throw Error('The alpha dragon artwork must have a transparent background.');
  return [Math.max(0,(xmin-1)/mw),Math.max(0,(ymin-1)/mh),Math.min(1,(xmax+2)/mw),Math.min(1,(ymax+2)/mh)];
}
function alphaAt(m,w,h,u,v){
  return m[clamp(Math.round(v*(h-1)),0,h-1)*w+clamp(Math.round(u*(w-1)),0,w-1)];
}
function distances(start,allow,gx,gy,dx,dy){
  const n=allow.length, d=new Float32Array(n);d.fill(Infinity);d[start]=0;
  const heapI=[],heapV=[];
  const push=(i,v)=>{
    let k=heapI.length;heapI.push(i);heapV.push(v);
    while(k){const p=(k-1)>>>1;if(heapV[p]<=v)break;heapI[k]=heapI[p];heapV[k]=heapV[p];k=p;}
    heapI[k]=i;heapV[k]=v;
  };
  push(start,0);
  while(heapI.length){
    const i=heapI[0], at=heapV[0], hi=heapI.pop(),hv=heapV.pop();
    if(heapI.length){
      let k=0;
      while((k<<1)+1<heapI.length){let c=(k<<1)+1;if(c+1<heapI.length&&heapV[c+1]<heapV[c])c++;if(heapV[c]>=hv)break;heapI[k]=heapI[c];heapV[k]=heapV[c];k=c;}
      heapI[k]=hi;heapV[k]=hv;
    }
    if(at>d[i]+1e-6)continue;
    const x=i%(gx+1),y=Math.floor(i/(gx+1));
    for(let oy=-1;oy<=1;oy++)for(let ox=-1;ox<=1;ox++){
      if(!(ox||oy)||x+ox<0||x+ox>gx||y+oy<0||y+oy>gy)continue;
      const j=(y+oy)*(gx+1)+x+ox;if(!allow[j])continue;
      const distance=at+Math.hypot(ox*dx,oy*dy);
      if(distance+1e-6<d[j]){d[j]=distance;push(j,distance);}
    }
  }
  return d;
}
function weightsAt(u,v,land,ar,ds=null){
 const w=new Float32Array(B.length);let all=0;
 B.forEach((k,i)=>{
   const p=land[k],eu=Math.hypot((u-p.u)*ar,v-p.v);
   const guided=ds?.[i];
   // A folded tail can sit close to the chest in picture-space while a silhouette gap
   // means their bone influences shouldn't constrain one another.
   const d=Number.isFinite(guided)?eu*.42+guided*.58:eu+(ds?.[i]===Infinity?.115:0);
   let n=Math.exp(-2.12*sq(d/p.radius));
   if(k==='jaw')n*=.13+.87*smoother((v-land.head.v-.005)/.043)*(1-smoother((Math.abs(u-land.mouth.u)-.17)/.075));
   if(k==='head')n*=1-.74*smoother((v-land.jaw.v-.086)/.054);
   if(k==='tail')n*=.12+.88*smoother((v-land.tailMid.v+.16)/.060);
   if(k==='front'||k==='rear')n*=.85;
   if(k==='body')n+=.011;
   w[i]=n;all+=n;
 });
 for(let i=0;i<w.length;i++)w[i]/=all;
 return w;
}
export function buildDragonGrid({alpha,maskWidth,maskHeight,imageWidth,imageHeight,landmarks,cellsX=27,cellsY=37}){
 if(!alpha||alpha.length!==maskWidth*maskHeight)throw Error('Valid dragon RGBA alpha data required.');
 const land=normalizeLandmarks(landmarks), b=boundsFromMask(alpha,maskWidth,maskHeight);
 const ar=imageWidth/imageHeight,gx=cellsX,gy=cellsY;
 const artProfile=authoredProfile(land,ar);
 if(artProfile)for(const [key,p] of Object.entries(approvedLand)){
   if(land[key])continue;
   land[key]={u:p[0],v:p[1],radius:.049};
 }
 const nx=gx+1,ny=gy+1,n=nx*ny,uv=new Float32Array(n*2),allow=new Uint8Array(n);
 const dc=(b[2]-b[0])/gx,dr=(b[3]-b[1])/gy;
 for(let y=0;y<ny;y++)for(let x=0;x<nx;x++){
  const i=y*nx+x,u=b[0]+x*dc,v=b[1]+y*dr;uv[i*2]=u;uv[i*2+1]=v;
  allow[i]=(alphaAt(alpha,maskWidth,maskHeight,u,v)>26||
    alphaAt(alpha,maskWidth,maskHeight,u+dc*.29,v+dr*.25)>42||
    alphaAt(alpha,maskWidth,maskHeight,u-dc*.29,v-dr*.25)>42)?1:0;
 }
 const field=B.map(k=>{
   const q=land[k];let start=0, nearest=Infinity;
   for(let i=0;i<n;i++){if(!allow[i])continue;const d=sq((uv[2*i]-q.u)*ar)+sq(uv[2*i+1]-q.v);if(d<nearest){nearest=d;start=i;}}
   return distances(start,allow,gx,gy,dc*ar,dr);
 });
 const weight=new Float32Array(n*B.length),dest=new Float32Array(n*2),rigid=new Float32Array(n*2),detail=new Float32Array(n*5),solid=[];
 for(let i=0;i<n;i++){
  const ds=field.map(f=>f[i]);const w=weightsAt(uv[i*2],uv[i*2+1],land,ar,allow[i]?ds:null);weight.set(w,i*B.length);detail.set(localArt(uv[i*2],uv[i*2+1],ar,artProfile),i*5);
  if(alphaAt(alpha,maskWidth,maskHeight,uv[i*2],uv[i*2+1])>70)solid.push(i);
 }
 // Gentle relaxation of precomputed weights limits one-cell kinks where antialiasing touches a whisker.
 // It is constrained to the same opacity class, keeping a transparent slit a genuine local boundary.
 for(let pass=0;pass<2;pass++){
  const prev=weight.slice();
  for(let y=0;y<ny;y++)for(let x=0;x<nx;x++){
   const i=y*nx+x,near=[];
   for(const [a,b] of [[-1,0],[1,0],[0,-1],[0,1]]){if(x+a<0||x+a>=nx||y+b<0||y+b>=ny)continue;const j=i+a+b*nx;if(allow[j]===allow[i])near.push(j);}
   if(!near.length)continue;
   for(let k=0;k<B.length;k++){
    let sum=0;for(const j of near)sum+=prev[j*B.length+k];
    weight[i*B.length+k]=.72*prev[i*B.length+k]+.28*sum/near.length;
   }
  }
 }
 // Integral mask detects tiny horns/single-pixel alpha tips, not just occupied triangle corners.
 const sc=maskWidth+1, tot=new Uint32Array(sc*(maskHeight+1));
 for(let y=1;y<=maskHeight;y++){let acc=0;for(let x=1;x<=maskWidth;x++){acc+=alpha[(y-1)*maskWidth+x-1]>7?1:0;tot[y*sc+x]=tot[(y-1)*sc+x]+acc;}}
 const idx=[];
 for(let y=0;y<gy;y++)for(let x=0;x<gx;x++){
  const i=y*nx+x,lo=uv.subarray(i*2,i*2+2),hi=uv.subarray((i+nx+1)*2,(i+nx+1)*2+2);
  const x0=clamp(Math.floor(lo[0]*maskWidth)-1,0,maskWidth),x1=clamp(Math.ceil(hi[0]*maskWidth)+1,0,maskWidth);
  const y0=clamp(Math.floor(lo[1]*maskHeight)-1,0,maskHeight),y1=clamp(Math.ceil(hi[1]*maskHeight)+1,0,maskHeight);
  if(tot[y1*sc+x1]-tot[y1*sc+x0]-tot[y0*sc+x1]+tot[y0*sc+x0]===0)continue;
  idx.push(i,i+1,i+nx+1,i,i+nx+1,i+nx);
 }
 const attachments={};
 for(const key of [...new Set([...ATT,...Object.keys(land)])]){
   const p=land[key],u=p.u,v=p.v, ix=(u-b[0])/dc,iy=(v-b[1])/dr;
   const i0=Math.min(gx-1,Math.max(0,Math.floor(ix))),j0=Math.min(gy-1,Math.max(0,Math.floor(iy)));
   const a=clamp(ix-i0),c=clamp(iy-j0),i=j0*nx+i0;
   let ids,blend;
   if(a>=c){ids=[i,i+1,i+nx+1];blend=[1-a,a-c,c];}else{ids=[i,i+nx+1,i+nx];blend=[1-c,a,c-a];}
   let w=weightsAt(u,v,land,ar), outOfBounds=Math.abs(clamp(ix,0,gx)-ix)+Math.abs(clamp(iy,0,gy)-iy)>.003;
   const external=!allow[ids[0]]&&!allow[ids[1]]&&!allow[ids[2]];
   if(p.bind&&B.includes(p.bind)){
     w=new Float32Array(B.length);w[B.indexOf(p.bind)]=1;
   }else if(!outOfBounds&&!external){
     w=new Float32Array(B.length);
     for(let k=0;k<B.length;k++)w[k]=ids.reduce((s,j,r)=>s+weight[j*B.length+k]*blend[r],0);
   }
   attachments[key]={u,v,weights:w,detail:localArt(u,v,ar,artProfile)};
 }
 return {uv,weight,idx:Uint16Array.from(idx),dest,rigid,detail,solid,artProfile,land,bound:b,ar,attachments,iw:imageWidth,ih:imageHeight,cols:gx,rows:gy};
}
function posture(t,opts){
 const fire=clamp(opts.fire||0),lift=clamp(opts.lift||0),roar=clamp(opts.roar||0),force=opts.reduce?0:1;
 const p=t*TAU/4.7, q=t*TAU/5.8;
 const s=Math.sin(p)*force,c=Math.cos(p)*force, ss=Math.sin(p+.82)*force;
 const ca=Math.sin(q)*force,cb=Math.sin(q-.78)*force,ct=Math.sin(q-1.5)*force;
 const f=fire*force,l=lift*force,r=roar*force,inhale=(breathingSignal(t*1000)-.32)*force;
 // [center translation u/v, centered hinge angle, local breathing/flex x/y scale].
 return [
   [.004*s-.006*l,-.004*ss-.019*inhale-.024*l+.005*f-.011*r,.027*c-.038*l+.047*f+.043*r,1+.004*s,1+.003*ss],
   [-.004*ss,.004*c-.014*inhale-.016*l-.006*f,.028*ss-.024*l+.016*r,1+.012*inhale,1+.009*inhale],
   [.006*s+.004*f,.007*c+.038*f-.013*inhale-.016*l+.028*r,.030*c+.110*f+.092*r,1+.003*s,1+.016*f+.008*r],
   [.004*s,-.005*ss-.012*inhale-.006*l,.015*s-.019*f,1+.009*ss+.032*inhale,1+.010*ss+.038*inhale],
   [-.004*ss,.004*s-.003*inhale-.006*l,.014*ss,1+.009*s+.018*inhale,1+.011*ss+.027*inhale],
   [.010*s+.021*l,-.009*ss-.020*l-.012*f,.024*c+.050*l+.020*f,1,1],
   [.009*ss,.004*c+.010*l,-.031*s-.022*l,1,1],
   [.011*ca+.015*l,.007*ca+.003*l,.020*ca+.032*l,1,1],
   [.019*cb+.029*l,.014*ca+.014*l,.061*cb+.049*l,1,1],
   [.039*ct+.023*l,.021*cb+.031*l,.137*ct+.068*l,1,1]
 ];
}
export function deformDragon(grid,opts={}){
 const {
  uv,idx,weight,dest,rigid,detail,solid,artProfile,attachments,land,ar,bound:[x0,y0,x1,y1]
 }=grid;
 const width=opts.width||1,height=opts.height||1,t=(opts.time||0)/1000, reduce=!!opts.reduce,localPose=artProfile?secondaryPose(t,opts):null;
 const pose=posture(t,opts).map((b,i)=>{const c=land[B[i]];return [b[0],b[1],Math.cos(b[2]),Math.sin(b[2]),b[3],b[4],c.u,c.v];});
 const slide=opts.reduce?0:clamp(opts.slide||0,-1,1),lift=opts.reduce?0:clamp(opts.lift||0);
 const zoom=clamp(opts.zoom??.94,.45,1.34),fit=Math.min(width/(x1-x0)*.97,height/((y1-y0)/ar)*.96)*zoom*(1-.13*Math.abs(slide)-.055*lift);
 const cx=(x0+x1)*.5,cy=(y0+y1)*.5;
 const turn=reduce?0:(opts.turn||0), ty=Math.sin(turn)*.56, sy=Math.sin(ty),cyaw=Math.cos(ty);
 const roll=reduce?0:clamp(opts.roll||0,-.4,.4),sinR=Math.sin(roll),cosR=Math.cos(roll);
 const locX=(opts.x??.5)*width,locY=(opts.y??.5)*height;
 const transX=(opts.offsetX||0)+slide*width*.108,transY=(opts.offsetY||0)-smoother(lift)*height*.074;
 function position(u,v,xx,yy,depth,into,k){
   let dx=xx-cx,dy=(yy-cy)/ar;
   dx=dx*cyaw+depth*sy;
   const perspective=1+.27*sy*(u-cx);
   dx*=perspective;dy*=perspective;
   into[k]=(dx*cosR-dy*sinR)*fit+locX+transX;
   into[k+1]=(dx*sinR+dy*cosR)*fit+locY+transY;
 }
 function at(u,v,w,start,into,k,details=detail,detailIndex=0){
   let xx=0,yy=0;
   for(let j=0;j<B.length;j++){
     const W=w[start+j];if(W<1e-6)continue;
     const [x,y,c,s,sx,sy,pu,pv]=pose[j],du=(u-pu)*sx,dv=(v-pv)*sy/ar;
     xx+=(pu+du*c-dv*s+x)*W;
     yy+=(pv+(du*s+dv*c)*ar+y)*W;
   }
   // Subtle graded parallax: the raised crown rides in front of its shoulder during reveal.
   const depth=.16*w[start]+.11*w[start+2]-.065*w[start+4]-.078*w[start+9] + .024*Math.sin((v-y0)*3.9);
   if(localPose){const [lx,ly]=moveDetails(u,v,details,detailIndex,localPose);xx+=lx;yy+=ly;}
   position(u,v,xx,yy,depth,into,k);
 }
 const base=(u,v,into,k)=>position(u,v,u,v,.023*Math.sin((v-y0)*3.9),into,k);
 for(let i=0;i<uv.length/2;i++){
   at(uv[2*i],uv[2*i+1],weight,i*B.length,dest,i*2,detail,i*5);
   base(uv[2*i],uv[2*i+1],rigid,i*2);
 }
 // Affine tile winding is protected throughout the path from neutral to deformed.
 // An oriented triangle's area is quadratic in local flex λ. In rare combination
 // poses, cap λ before the first crossing of a tiny positive area margin. Global
 // turn/lift/slide remain fully intact; only local skin flex is eased. Attachments
 // share that same interpolation, so fire sources cannot detach at hard poses.
 let safe=1;
 for(let i=0;i<idx.length;i+=3){
   const a=idx[i]*2,b=idx[i+1]*2,c=idx[i+2]*2;
   const ux=rigid[b]-rigid[a],uy=rigid[b+1]-rigid[a+1],vx=rigid[c]-rigid[a],vy=rigid[c+1]-rigid[a+1];
   const dx=dest[b]-dest[a]-ux, dy=dest[b+1]-dest[a+1]-uy, ex=dest[c]-dest[a]-vx,ey=dest[c+1]-dest[a+1]-vy;
   const neutral=ux*vy-uy*vx;
   const q2=(dx*ey-dy*ex)/neutral,q1=(dx*vy+ux*ey-dy*vx-uy*ex)/neutral;
   const at=t=>(q2*t+q1)*t+.92;
   let upper=q2>0?clamp(-q1/(2*q2),0,safe):safe;
   if(at(upper)>=0)continue;
   let lower=0;
   for(let k=0;k<9;k++){const mid=(upper+lower)*.5;if(at(mid)>=0)lower=mid;else upper=mid;}
   safe=lower*.995;
 }
 if(safe<1)for(let i=0;i<dest.length;i++)dest[i]=rigid[i]+(dest[i]-rigid[i])*safe;
 const points={};
 const vec=new Float32Array(2),reference=new Float32Array(2);
 for(const [key,p] of Object.entries(attachments)){
   at(p.u,p.v,p.weights,0,vec,0,p.detail,0);base(p.u,p.v,reference,0);
   points[key]={x:reference[0]+(vec[0]-reference[0])*safe,y:reference[1]+(vec[1]-reference[1])*safe};
 }
 // Keep antlers clear of the top edge even at the apex. The correction is a shared
 // affine camera adjustment, not deformation or cropping of the original painting.
 const pad=Math.min(11,Math.max(3,Math.min(width,height)*.033));
 let minX=Infinity,maxX=-Infinity,minY=Infinity,maxY=-Infinity;
 for(const i of solid){minX=Math.min(minX,dest[2*i]);maxX=Math.max(maxX,dest[2*i]);minY=Math.min(minY,dest[2*i+1]);maxY=Math.max(maxY,dest[2*i+1]);}
 // Normalized art bounds also include sparse edge pixels and one clean alpha-mask cell margin.
 for(const i of [0,grid.cols,(grid.cols+1)*grid.rows,(grid.cols+1)*grid.rows+grid.cols]){
   minX=Math.min(minX,dest[2*i]);maxX=Math.max(maxX,dest[2*i]);minY=Math.min(minY,dest[2*i+1]);maxY=Math.max(maxY,dest[2*i+1]);
 }
 const k=Math.min(1,(width-2*pad)/Math.max(1,maxX-minX),(height-2*pad)/Math.max(1,maxY-minY));
 const mx=(minX+maxX)*.5,my=(minY+maxY)*.5,rx=(maxX-minX)*k*.5,ry=(maxY-minY)*k*.5;
 const px=clamp(mx,pad+rx,width-pad-rx),py=clamp(my,pad+ry,height-pad-ry);
 if(k<.99999||Math.abs(px-mx)>.01||Math.abs(py-my)>.01){
   for(let i=0;i<dest.length;i+=2){dest[i]=(dest[i]-mx)*k+px;dest[i+1]=(dest[i+1]-my)*k+py;}
   for(const pt of Object.values(points)){pt.x=(pt.x-mx)*k+px;pt.y=(pt.y-my)*k+py;}
 }
 return {positions:dest,points,triangles:idx.length/3,localFlex:safe,topClearance:py-ry,
    inhale:reduce?0:breathingSignal(opts.time||0),eyeGain:irisSignal(opts),secondary:!!artProfile};
}
function glRuntime(canvas,img){
 const gl=canvas.getContext('webgl',{alpha:true,antialias:false,premultipliedAlpha:true,depth:false,stencil:false,preserveDrawingBuffer:false,powerPreference:'low-power'});
 if(!gl)return null;
 function shader(type,value){
  const s=gl.createShader(type);gl.shaderSource(s,value);gl.compileShader(s);
  if(!gl.getShaderParameter(s,gl.COMPILE_STATUS)){const e=gl.getShaderInfoLog(s);gl.deleteShader(s);throw Error(e);}
  return s;
 }
 const program=gl.createProgram(), vs=shader(gl.VERTEX_SHADER,'attribute vec2 a;attribute vec2 b;uniform vec2 box;varying vec2 uv;void main(){uv=b;gl_Position=vec4(a.x*2.0/box.x-1.0,1.0-a.y*2.0/box.y,0.0,1.0);}'),
 fs=shader(gl.FRAGMENT_SHADER,'precision mediump float;uniform sampler2D art;uniform float glow;uniform float eyeMotion;uniform vec2 leftEye;uniform vec2 rightEye;varying vec2 uv;float iris(vec2 p){vec2 d=(uv-p)/vec2(.027,.022);return 1.0-smoothstep(0.07,1.0,dot(d,d));}void main(){vec4 c=texture2D(art,uv);if(c.a<0.004)discard;float warm=smoothstep(.20,.52,c.r-c.b)*smoothstep(.48,.85,c.r);float pulse=max(iris(leftEye),iris(rightEye))*warm*eyeMotion;vec3 t=c.rgb*(1.0+vec3(0.11,0.066,0.022)*glow)+pulse*vec3(.13,.07,.012);gl_FragColor=vec4(t*c.a,c.a);}');
 gl.attachShader(program,vs);gl.attachShader(program,fs);gl.linkProgram(program);
 if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));
 gl.deleteShader(vs);gl.deleteShader(fs);gl.useProgram(program);
 const box=gl.getUniformLocation(program,'box'),glow=gl.getUniformLocation(program,'glow'),eye=gl.getUniformLocation(program,'eyeMotion'),le=gl.getUniformLocation(program,'leftEye'),re=gl.getUniformLocation(program,'rightEye'),a=gl.getAttribLocation(program,'a'),b=gl.getAttribLocation(program,'b');
 const tex=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,tex);
 gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,false);gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL,false);
 gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
 gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
 gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,img);
 const vert=gl.createBuffer(),data=gl.createBuffer(),el=gl.createBuffer();
 gl.enable(gl.BLEND);gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);gl.clearColor(0,0,0,0);
 return {
   gl,webgl:true,
   load(grid){
     gl.bindBuffer(gl.ARRAY_BUFFER,data);gl.bufferData(gl.ARRAY_BUFFER,grid.uv,gl.STATIC_DRAW);
     gl.enableVertexAttribArray(b);gl.vertexAttribPointer(b,2,gl.FLOAT,false,0,0);
     gl.bindBuffer(gl.ARRAY_BUFFER,vert);gl.bufferData(gl.ARRAY_BUFFER,grid.dest.byteLength,gl.DYNAMIC_DRAW);
     gl.enableVertexAttribArray(a);gl.vertexAttribPointer(a,2,gl.FLOAT,false,0,0);
     gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,el);gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,grid.idx,gl.STATIC_DRAW);
   },
   draw(grid,pos,w,h,dpr,fire,eyeGain){
     gl.viewport(0,0,canvas.width,canvas.height);
     gl.clear(gl.COLOR_BUFFER_BIT);gl.useProgram(program);
     gl.uniform2f(box,w,h);gl.uniform1f(glow,fire);gl.uniform1f(eye,eyeGain||0);
     gl.uniform2f(le,grid.land.leftEye.u,grid.land.leftEye.v);gl.uniform2f(re,grid.land.rightEye.u,grid.land.rightEye.v);
     gl.bindBuffer(gl.ARRAY_BUFFER,vert);gl.bufferSubData(gl.ARRAY_BUFFER,0,pos);
     gl.drawElements(gl.TRIANGLES,grid.idx.length,gl.UNSIGNED_SHORT,0);
   },
   dispose(){gl.deleteProgram(program);gl.deleteTexture(tex);[vert,data,el].forEach(x=>gl.deleteBuffer(x));}
 };
}
function canvasRuntime(canvas,img){
 const c=canvas.getContext('2d',{alpha:true,desynchronized:true});if(!c)throw Error('No renderer for the alpha dragon.');
 // For devices with WebGL disabled only: clipped affine tiles, enlarged .38px to close antialias seams.
 function affine(X,Y,P,Q,R,S){
  const x=Q[0]-P[0],y=Q[1]-P[1],u=R[0]-P[0],v=R[1]-P[1], d=x*v-y*u;
  if(Math.abs(d)<1e-8)return;
  const a=((S[0]-X[0])*v-(Y[0]-X[0])*y)/d;
  const b=((S[1]-X[1])*v-(Y[1]-X[1])*y)/d;
  const z=((Y[0]-X[0])*x-(S[0]-X[0])*u)/d;
  const e=((Y[1]-X[1])*x-(S[1]-X[1])*u)/d;
  return [a,b,z,e,X[0]-a*P[0]-z*P[1],X[1]-b*P[0]-e*P[1]];
 }
 return {
  webgl:false,load(){},dispose(){},
  draw(g,d,w,h,dpr){
    c.setTransform(1,0,0,1,0,0);c.clearRect(0,0,canvas.width,canvas.height);c.setTransform(dpr,0,0,dpr,0,0);
    const at=i=>[d[2*i],d[2*i+1]],u=g.uv,si=i=>[u[2*i]*g.iw,u[2*i+1]*g.ih];
    for(let i=0;i<g.idx.length;i+=3){
     const [A,B,C]=g.idx.subarray(i,i+3), pts=[at(A),at(B),at(C)],mt=affine(pts[0],pts[2],si(A),si(B),si(C),pts[1]);
     if(!mt)continue;
     const mx=(pts[0][0]+pts[1][0]+pts[2][0])/3,my=(pts[0][1]+pts[1][1]+pts[2][1])/3;
     c.save();c.beginPath();
     for (let k=0;k<3;k++){
       const [x,y]=pts[k],l=Math.hypot(x-mx,y-my)||1;
       c[k?'lineTo':'moveTo'](x+(x-mx)*.38/l,y+(y-my)*.38/l);
     }
     c.closePath();c.clip();c.transform(...mt);c.drawImage(img,0,0);c.restore();
    }
  }
 };
}
async function loadImage(url){
 if(typeof url!=='string'&&!(url instanceof URL))return url;
 const image=new Image();image.decoding='async';image.src=String(url);
 if(image.decode){await image.decode();return image;}
 await new Promise((yes,no)=>{image.onload=yes;image.onerror=no;});return image;
}
export async function createAlphaDragon(canvas,{url,landmarks,image,low=false,invalidate}={}){
 const img=image||await loadImage(url);
 if(!img)throw Error('No alpha dragon source supplied.');
 const iw=img.naturalWidth||img.width,ih=img.naturalHeight||img.height;
 const mw=iw>=ih?160:Math.max(24,Math.round(iw/ih*160)), mh=ih>=iw?160:Math.max(24,Math.round(ih/iw*160));
 const tmp=document.createElement('canvas');tmp.width=mw;tmp.height=mh;
 const cc=tmp.getContext('2d',{willReadFrequently:true});cc.drawImage(img,0,0,mw,mh);
 const rgba=cc.getImageData(0,0,mw,mh).data,alpha=new Uint8Array(mw*mh);
 for(let j=0;j<alpha.length;j++)alpha[j]=rgba[j*4+3];
 let actual=glRuntime(canvas,img)||canvasRuntime(canvas,img);
 const cols=actual.webgl?(low?22:32):13,rows=actual.webgl?(low?28:40):16;
 const grid=buildDragonGrid({alpha,maskWidth:mw,maskHeight:mh,imageWidth:iw,imageHeight:ih,landmarks,cellsX:cols,cellsY:rows});
 actual.load(grid);
 let stopped=false,lost=false,last=0,fps=0,loopStart=0,frames=0,points={},dpr=1,result=null;
 const lose=e=>{e.preventDefault();lost=true;invalidate?.('lost');};
 const back=()=>{actual=glRuntime(canvas,img);actual.load(grid);lost=false;last=0;invalidate?.('restored');};
 canvas.addEventListener('webglcontextlost',lose);canvas.addEventListener('webglcontextrestored',back);
 return {
  draw(opts={}){
   if(stopped||lost||opts.active===false)return;
   const width=opts.width||canvas.clientWidth,height=opts.height||canvas.clientHeight;
   if(width<2||height<2)return;
   const now=opts.time??performance.now(),target=actual.webgl?(low?24:54):22;
   if(last&&now>=last&&now-last<1000/target-1.4&&result)return result;
   last=now;
   dpr=clamp(opts.dpr??(globalThis.devicePixelRatio||1),.65,actual.webgl?(low?1.24:1.72):1);
   const w=Math.round(width*dpr),h=Math.round(height*dpr);
   if(canvas.width!==w)canvas.width=w;if(canvas.height!==h)canvas.height=h;
   result=deformDragon(grid,{...opts,time:now,width,height});points=result.points;
   actual.draw(grid,result.positions,width,height,dpr,opts.reduce?0:(opts.fire||0),result.eyeGain);
   if(!loopStart)loopStart=now;
   frames++;if(now-loopStart>1100){fps=frames*1e3/(now-loopStart);frames=0;loopStart=now;}
   return result;
  },
  project(name){return points[name]||null;},
  stats(){return {loaded:!stopped&&!lost,webgl:!!actual.webgl,fallback:!actual.webgl,ready:!!result,fps,dpr,
    animations:['Idle','Orbit','Fire'],drawCalls:result?(actual.webgl?1:grid.idx.length/3):0,triangles:grid.idx.length/3,skinVerts:grid.uv.length/2,
    texture:[iw,ih],landmarks:points,localFlex:result?.localFlex??1,topClearance:result?.topClearance??null,
    inhale:result?.inhale??0,eyeGain:result?.eyeGain??0,secondary:result?.secondary??false,approach:'alpha-painting-2.5d'};},
  dispose(){if(stopped)return;stopped=true;actual.dispose();canvas.removeEventListener('webglcontextlost',lose);canvas.removeEventListener('webglcontextrestored',back);}
 };
}
