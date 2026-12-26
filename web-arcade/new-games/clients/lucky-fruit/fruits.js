/* Lucky Fruit: original miniature produce sculptures.
   Parametric 3D meshes, interpolated vertex normals, directional studio lighting and
   a software Z-buffer. An icon is rendered once per fruit; no GPU or network needed. */
(function(root){
'use strict';
const PI=Math.PI,T=2*PI,S=Math.sin,C=Math.cos,exp=Math.exp,pow=Math.pow,ab=Math.abs;
const clamp=(a,b,c)=>Math.min(c,Math.max(b,a));
const len=(v)=>Math.hypot(...v)||1,unit=(v)=>{const d=len(v);return v.map(x=>x/d)},sub=(a,b)=>a.map((x,i)=>x-b[i]),
 cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]],
 plus=(a,b)=>a.map((v,i)=>v+b[i]);
const key=unit([-.47,.69,.68]),half=unit([-.47,.69,1.68]),edge=unit([.78,.48,-.30]);
const catalog=['apple','orange','lemon','pear','grapes','cherry','strawberry','watermelon','mango'];
const setup={apple:[-.10,.14],orange:[-.09,.28],lemon:[-.51,.16],pear:[-.13,.30],grapes:[-.18,.30],cherry:[-.03,.15],strawberry:[-.23,.15],watermelon:[.13,.24],mango:[.50,-.23]};
function raw(name,size=206){
 if(!catalog.includes(name))name='apple';
 const dim=size|0, pix=new Uint8ClampedArray(dim*dim*4), zbuf=new Float32Array(dim*dim).fill(-1e4);
 const vscale=dim*.422, az=setup[name][0], ay=setup[name][1], ax=-.16;
 const view=([x,y,z])=>{let h=C(ay)*x+S(ay)*z, k=-S(ay)*x+C(ay)*z,
 v=C(ax)*y-S(ax)*k,d=S(ax)*y+C(ax)*k;
 return [C(az)*h-S(az)*v,S(az)*h+C(az)*v,d]};
 const shade=(p,n,mat)=>{n=unit(view(n));let [r,g,b,gloss=1,grain=0]=typeof mat==='function'?mat(p):mat;
 const nd=Math.max(0,n[0]*key[0]+n[1]*key[1]+n[2]*key[2]),nv=Math.max(0,n[2]),rim=pow(1-nv,2.3);
 const de=Math.max(0,n[0]*edge[0]+n[1]*edge[1]+n[2]*edge[2]);
 const h=Math.max(0,n[0]*half[0]+n[1]*half[1]+n[2]*half[2]);
 const sh=.40+.61*nd+.12*Math.max(0,n[1])+.08*de;
 const glow=(pow(h,17)*.18+pow(h,62)*.76)*gloss;
 return [clamp(r*sh+135*glow+40*rim*de,0,255),clamp(g*sh+135*glow+30*rim*de,0,255),clamp(b*sh+127*glow+34*rim*de,0,255),grain]};
 function vert(p,n,mat){const q=view(p),val=shade(p,n,mat);return [dim*.5+q[0]*vscale,dim*.515-q[1]*vscale,q[2],...val]}
 function tri(a,b,c){const x0=Math.max(0,Math.floor(Math.min(a[0],b[0],c[0]))),x1=Math.min(dim-1,Math.ceil(Math.max(a[0],b[0],c[0]))),
 y0=Math.max(0,Math.floor(Math.min(a[1],b[1],c[1]))),y1=Math.min(dim-1,Math.ceil(Math.max(a[1],b[1],c[1]))),
 ux=b[0]-a[0],uy=b[1]-a[1],vx=c[0]-a[0],vy=c[1]-a[1],det=ux*vy-uy*vx;
 if(!det)return; const inv=1/det;
 for(let y=y0;y<=y1;y++){let py=y+.5-a[1];for(let x=x0;x<=x1;x++){let px=x+.5-a[0],u=(px*vy-py*vx)*inv,v=(ux*py-uy*px)*inv,w=1-u-v;if(Math.min(u,v,w)<-1e-6)continue;const idx=y*dim+x,z=a[2]*w+b[2]*u+c[2]*v;if(z<=zbuf[idx])continue;zbuf[idx]=z;const ix=idx*4,seed=Math.imul(x+1,1136930381)^Math.imul(y+7,1491932059),noise=((seed^(seed>>>13))>>>0)/4294967295-.5,delta=noise*a[6];for(let j=0;j<3;j++)pix[ix+j]=a[3+j]*w+b[3+j]*u+c[3+j]*v+delta;pix[ix+3]=255}}}
 function mesh(pos,mat,rows=28,cols=48,flip=false){let grid=[];const dd=.00012;
 for(let i=0;i<=rows;i++){let row=[];for(let j=0;j<=cols;j++){let t=clamp(i/rows,.00002,.99998),u=j/cols;
 const p=pos(t,u),a=sub(pos(t+dd,u),pos(t-dd,u)),b=sub(pos(t,u+dd),pos(t,u-dd));
 let n=unit(cross(a,b));if(flip)n=n.map(x=>-x);
 row.push(vert(p,n,mat))}grid.push(row)}
 for(let i=0;i<rows;i++)for(let j=0;j<cols;j++){let a=grid[i][j],b=grid[i+1][j],c=grid[i+1][j+1],d=grid[i][j+1];
 tri(a,b,c);tri(a,c,d)}}
 // Meridians wind toward the viewer; surface normal uses theta x latitude.
 const revolve=(shape,mat,ctr=[0,0,0],rows=30,cols=52)=>mesh((t,u)=>{let ph=t*PI,th=u*T,[ra,y,rz=ra]=shape(ph,th);return [ctr[0]+ra*C(th),ctr[1]+y,ctr[2]+rz*S(th)]},mat,rows,cols,true);
 function ball(cx,cy,cz,rx,ry,rz,mat,quality=1){revolve(p=>[rx*S(p),ry*C(p),rz*S(p)],mat,[cx,cy,cz],quality?24:11,quality?36:16)}
 function tube(a,b,c,r0,r1,mat){mesh((t,u)=>{let s=1-t,v=a.map((x,i)=>s*s*x+2*s*t*b[i]+t*t*c[i]),d=unit(a.map((x,i)=>2*s*(b[i]-x)+2*t*(c[i]-b[i]))),
 e=unit(cross(d,ab(d[2])>.8?[0,1,0]:[0,0,1])),f=cross(d,e),r=r0*s+r1*t;return v.map((x,i)=>x+r*(C(T*u)*e[i]+S(T*u)*f[i]))},mat,14,10,true)}
 function leaf(origin,vec,width,base=[46,119,42],bend=.1){
 const side=unit([-vec[1],vec[0],0]);
 function surf(t,u){const q=2*u-1,env=pow(Math.max(.00001,S(PI*t)),.78);
 let pos=origin.map((x,i)=>x+vec[i]*t+side[i]*width*q*env);
 pos[2]+=env*(bend-.085*ab(q)+.015*S(22*t)*q);
 return pos}
 const mat=p=>[...base,.55,2];mesh(surf, mat,17,10,false);
 // Midrib is a distinct raised vein on each leaf.
 const tip=plus(origin,vec);tube(plus(origin,[0,0,.012]),origin.map((x,i)=>x+vec[i]*.52+(i===2?bend*2+.017:0)),plus(tip,[0,0,.006]),.010,.001,[137,168,66,.22,1]);}
 const bark=[106,65,25,.35,4],stem=[95,118,43,.35,3];
 function striped(p){let f=.5+.5*S(7*Math.atan2(p[0],p[2])+3*p[1]+1.3*S(9*p[1]));return [188+25*f,30+12*f,42+12*f,1.32,5]}
 if(name==='apple'){revolve((p,t)=>{let sn=S(p),co=C(p),r=.76*sn*(1+.11*co)*(1+.031*C(5*t));return [r,.68*co-.16*exp(-18*p*p)+.07*exp(-12*(PI-p)**2)+.018*C(5*t)*sn]},striped,[0,-.13,0]);
 tube([0,.35,0],[.01,.61,-.01],[.17,.85,0],.052,.033,bark);leaf([.095,.71,.015],[.52,.12,.13],.135,[63,132,47]);}
 if(name==='orange'){revolve((p,t)=>[.72*S(p)*(1+.009*C(10*t)),.67*C(p)],(p)=>[243,117+8*S(6*p[0]),21,.78,13],[0,-.12,0]);
 ball(0,.535,.015,.115,.045,.085,[84,103,36,.35,2],0); tube([0,.52,0],[.04,.66,0],[.11,.70,.015],.043,.027,bark);
 leaf([.035,.591,.02],[.57,.21,.10],.15,[54,138,49]);leaf([.025,.56,-.02],[-.32,.12,-.13],.09,[52,105,43]);}
 if(name==='lemon'){revolve((p,t)=>{let sn=S(p),co=C(p);return [.64*pow(Math.max(0,sn),.94),.83*co+.105*co*exp(-sn*sn/.041)]},p=>[247,200+9*S(p[1]*4),27,.82,9],[0,-.05,0]);
 leaf([0,.80,0],[.38,.04,.08],.10,[69,144,56]);}
 if(name==='pear'){revolve((p,t)=>{let sn=S(p),co=C(p),r=.62*sn*(1-.42*co)*(1+.025*C(4*t));return [r,.77*co+.035*sn]},p=>{let f=.5+.5*S(p[0]*3+p[2]*2);return [145+30*f,179+13*f,41,.8,10]},[0,-.19,0]);
 tube([0,.53,0],[-.06,.68,-.008],[.075,.90,0],.050,.035,bark);leaf([.006,.71,.01],[.42,.085,.08],.12,[63,135,51]);}
 if(name==='mango'){// Asymmetric golden mango, with a crimson blush and a narrow emerald leaf.
 mesh((t,u)=>{const p=t*PI,q=u*T,cr=C(p),sn=S(p),amp=pow(Math.max(0,sn),.92),x0=-.10*cr+.19*exp(-10*(p-2.73)**2)-.085*sn;
 const rx=.61*amp*(1+.205*cr)*(1+.13*C(q)*sn),z=.495*amp*(1+.11*cr);
 return [x0+rx*C(q),.80*cr-.10+.062*C(q)*sn,z*S(q)]},p=>{
 const blush=exp(-((p[0]-.37)**2/.19+(p[1]-.29)**2/.26+(p[2]-.30)**2/.30));
 let f=clamp(blush*1.13,0,1),gold=(p[1]+.95)*.5;return [250+3*gold,183+23*gold-127*f,26+10*f,1.03,8]},34,60,true);
 tube([-.099,.681,.006],[-.09,.765,.006],[-.13,.817,.023],.034,.024,bark);
 leaf([-.116,.759,.015],[.495,.141,.141],.105,[57,137,45],.108);
 leaf([-.114,.745,.002],[-.32,.15,-.138],.072,[48,109,43],.046);
 }
 if(name==='grapes'){const bs=[[-.32,.26,-.15],[.01,.32,-.23],[.35,.20,-.14],[-.33,-.12,-.16],[0,-.24,-.20],[.27,-.13,-.13],
 [-.35,.30,.15],[.05,.34,.17],[.40,.19,.13],[-.34,-.085,.23],[.05,-.035,.40],[.29,-.16,.28],[-.17,-.38,.23],[.16,-.46,.21],[-.02,-.68,.12]];
 bs.forEach(([x,y,z],i)=>{let r=.206+(i%3)*.018,c=i%4;ball(x,y,z,r,r*1.045,r,[105+c*11,41+c*4,162+c*9,1.30,3],1)});
 tube([-.01,.44,0],[.0,.66,-.02],[.28,.83,-.01],.050,.035,bark);
 leaf([.07,.61,.06],[-.56,.15,.1],.155,[58,135,53]);leaf([.08,.62,.045],[.44,.035,.075],.12,[71,151,55]);}
 if(name==='cherry'){const cm=p=>[168+20*S(p[0]*3+1),25,50+10*C(p[2]*2),1.5,2];
 for(const [x,y,z,r] of [[-.34,-.28,.13,.42],[.39,-.20,-.10,.40]]){
 revolve((p,t)=>[r*S(p)*(1+.09*C(p)),r*C(p)-.07*exp(-10*p*p)],cm,[x,y,z],24,42);
 tube([x,y+r-.04,z],[x+.12,.72,-.06],[.28,.83,-.06],.023,.020,stem);}
 leaf([.25,.79,-.04],[-.58,.065,.07],.13,[56,135,54]);}
 if(name==='strawberry'){
 const sha=p=>{let s=S(p),co=C(p);return [.67*s*(1+.39*co),.77*co-.083*exp(-15*p*p)]};
 revolve(sha,p=>[226+12*S(p[1]*4),42+11*S(p[0]*2),49,.83,4],[0,-.12,0]);
 for(let l=0;l<7;l++){const ph=.56+l*.30,n=Math.round(13*S(ph));for(let i=0;i<n;i++){const th=(i+(l%2)*.5)*T/n;const [r,y]=sha(ph);let k=1.014;
 ball(r*k*C(th),y-.12,r*k*S(th),.018,.030,.016,[247,177,82,.42,0],0)}}
 for(let i=0;i<7;i++){let a=i*T/7+.30;leaf([0,.633,.015],[.62*C(a),-.087+(i%2)*.028,.53*S(a)],.108,[77+i*3,153,47],.085)}
 tube([0,.55,0],[.03,.67,0],[.13,.75,-.01],.044,.032,stem);}
 if(name==='watermelon'){// Extruded fan-shaped wedge: curved rind, distinct pith, black raised seeds.
 const center=[-.03,.67],span=.94;function slice(th,r,z){return [center[0]+r*S(th),center[1]-r*C(th),z]}
 function poly(a,b,c,n,col){tri(vert(a,n,col),vert(b,n,col),vert(c,n,col))}
 const flesh=[242,56,68,.63,5],back=[211,45,60,.5,3],white=[219,226,142,.4,2],lime=[130,190,67,.6,4],green=[42,139,65,.67,6];
 let rs=[0,1.18,1.23,1.29,1.36],cls=[flesh,white,lime,green];
 for(let j=0;j<4;j++)for(let i=0;i<40;i++){let a=-span+2*span*i/40,b=a+2*span/40,r=rs[j],R=rs[j+1],A=slice(a,r,.21),B=slice(b,r,.21),D=slice(a,R,.21),E=slice(b,R,.21);
 poly(A,D,B,[0,0,1],cls[j]);poly(B,D,E,[0,0,1],cls[j]);
 const Ba=slice(a,r,-.22),Bb=slice(b,r,-.22),Da=slice(a,R,-.22),Eb=slice(b,R,-.22);
 poly(Ba,Bb,Da,[0,0,-1],j?cls[j]:back);poly(Bb,Eb,Da,[0,0,-1],j?cls[j]:back);
 if(j===3){let n=[S((a+b)/2),-C((a+b)/2),0],col=i%7<3?[53,145,60,.62,4]:[38,113,55,.62,4];
 poly(D,Da,E,n,col);poly(E,Da,Eb,n,col)}
 for(let th of [a,b]){if(ab(ab(th)-span)>.0001)continue;const n=[Math.sign(th)*C(th),ab(S(th)),0],
 X=slice(th,r,.21),Y=slice(th,R,.21),U=slice(th,r,-.22),V=slice(th,R,-.22);
 poly(X,Y,U,n,cls[j]);poly(Y,V,U,n,cls[j]);}}
 for(const [th,r] of [[-.68,.93],[-.28,1.0],[.12,.98],[.56,.96],[-.46,.64],[.21,.68],[.03,.40]]){
 let p=slice(th,r,.215);ball(p[0],p[1],p[2],.033,.058,.017,[66,26,32,.62,0],0)}}
 return {pixels:pix,size:dim};}
const cache=new Map();function sprite(fruit){if(!catalog.includes(fruit))return null;if(cache.has(fruit))return cache.get(fruit);
 const size=216,{pixels}=raw(fruit,size),c=document.createElement('canvas');c.width=c.height=size;
 const cx=c.getContext('2d');const im=cx.createImageData(size,size);im.data.set(pixels);cx.putImageData(im,0,0);cache.set(fruit,c);return c}
const artBase=typeof document!=='undefined'?new URL('art/',document.currentScript?.src||document.baseURI):null;
const baked=new Map();
function draw(c,name){if(!c||!c.getContext)return;name=name||c.dataset.fruit;if(!catalog.includes(name))return;
 const size=256;if(c.width!==size||c.height!==size){c.width=size;c.height=size}
 const stamp=()=>{if(c.__fruitArtKey!==name)return;const img=baked.get(name)?.img||sprite(name);if(!img)return;
 const ctx=c.getContext('2d');ctx.clearRect(0,0,size,size);ctx.drawImage(img,0,0,size,size)};
 c.__fruitArtKey=name;
 if(!artBase||typeof Image==='undefined'){stamp();return}
 let entry=baked.get(name);if(entry?.ready){stamp();return}if(entry){entry.queue.push(stamp);return}
 entry={img:null,ready:false,queue:[stamp]};baked.set(name,entry);const candidate=new Image();
 const done=ok=>{entry.img=ok?candidate:null;entry.ready=true;for(const cb of entry.queue)cb();entry.queue=[]};
 candidate.onload=()=>done(true);candidate.onerror=()=>done(false);candidate.src=new URL(name+'.webp',artBase).href;
}
function renderAll(scope){(scope||document).querySelectorAll('canvas[data-fruit]').forEach(c=>draw(c,c.dataset.fruit));}
root.FruitArt={renderAll,draw,raw,keys:catalog};if(typeof module==='object'&&module.exports)module.exports=root.FruitArt;
if(typeof document!=='undefined'){if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',()=>renderAll(),{once:true});else renderAll()}
})(typeof window!=='undefined'?window:globalThis);

