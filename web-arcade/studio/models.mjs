import * as T from 'three'
import {RoundedBoxGeometry} from 'three/addons/geometries/RoundedBoxGeometry.js'
import {GLTFExporter} from 'three/addons/exporters/GLTFExporter.js'
import {writeFile,mkdir} from 'node:fs/promises'
globalThis.FileReader=class{readAsArrayBuffer(b){b.arrayBuffer().then(a=>{this.result=a;this.onloadend()})}}
const out=new URL('./models/',import.meta.url);await mkdir(out,{recursive:true})
const pi=Math.PI,tau=pi*2
const mat=(color,metalness=.12,roughness=.28)=>new T.MeshStandardMaterial({color,metalness,roughness})
const gold=mat(0xe5aa46,.8,.21), bone=mat(0xffedc9),ink=mat(0x222235),red=mat(0xbb1736)
let root
function mesh(g,m,x=0,y=0,z=0){const o=new T.Mesh(g,m);o.position.set(x,y,z);root.add(o);return o}
function lathe(m,p){return mesh(new T.LatheGeometry(p.map(([r,y])=>new T.Vector2(r,y)),40),m)}
function band(r,y,b=.016,m=gold){mesh(new T.TorusGeometry(r,b,8,48),m,0,y).rotation.x=pi/2}
function slab(w,h,d,r,m,x=0,y=0,z=0){return mesh(new RoundedBoxGeometry(w,h,d,3,r),m,x,y,z)}
function profile(points,d,m){const s=new T.Shape(points.map(p=>new T.Vector2(...p)));return mesh(new T.ExtrudeGeometry(s,{depth:d,bevelSize:.025,bevelThickness:.025,bevelSegments:3}),m,0,0,-d/2)}
async function save(name,tilt=0){root.name=name;root.rotation.x=tilt;const buf=await new GLTFExporter().parseAsync(root,{binary:true});await writeFile(new URL(name+'.glb',out),new Uint8Array(buf))}
for(const kind of 'prnbqkt'){
 root=new T.Group()
 const body=mat(0xffffff);body.name='enamel'
 lathe(body,[[0,0],[.39,0],[.435,.035],[.45,.08],[.44,.115],[.385,.17],[.37,.205],[.39,.23],[.38,.26],[.325,.28],[.27,.34],[.2,.46],[.16,.6],[.15,.79],[.21,.86],[.26,.88],[.265,.92],[.24,.96],[0,.96]])
 band(.443,.08);band(.38,.235);band(.258,.91)
 if(kind==='n'){
  root.scale.y=.88
  profile([[-.33,.95],[-.24,1.14],[-.12,1.28],[-.32,1.21],[-.46,1.29],[-.43,1.39],[-.17,1.66],[-.18,1.85],[-.04,1.76],[.11,1.75],[.28,1.55],[.34,1.27],[.34,.95]],.29,body)
  for(let i=0;i<6;i++)slab(.09,.18,.37,.032,gold,.15+.033*i,1.67-i*.103).rotation.z=.6
  mesh(new T.SphereGeometry(.042,12,8),gold,-.14,1.54,.18)
 }else if(kind==='r'){
  lathe(body,[[.21,.92],[.26,1.22],[.35,1.3],[.35,1.45],[0,1.45]])
  band(.35,1.35)
  for(let i=0;i<6;i++){const a=i*tau/6;slab(.18,.17,.14,.018,body,.276*Math.sin(a),1.5,.276*Math.cos(a)).rotation.y=a}
 }else if(kind==='p'||kind==='t'){
  mesh(new T.SphereGeometry(.285,32,20),body,0,1.19)
  if(kind==='t')band(.27,1.28)
 }else if(kind==='b'){
  lathe(body,[[.16,.95],[.24,1.04],[.27,1.16],[.25,1.28],[.16,1.42],[.04,1.57],[0,1.58]])
  slab(.028,.26,.035,.012,gold,.048,1.29,.217).rotation.z=-.57
  mesh(new T.SphereGeometry(.08),gold,0,1.58)
 }else{
  lathe(body,[[.14,.94],[.17,1.1],[.29,1.4],[.33,1.48],[.31,1.52],[0,1.52]])
  band(.29,1.41);band(.18,1.12)
  if(kind==='k'){slab(.11,.44,.12,.02,gold,0,1.72);slab(.34,.098,.12,.02,gold,0,1.78)}
  else for(let i=0;i<8;i++){const a=i*tau/8;mesh(new T.SphereGeometry(.069,12,8),gold,.275*Math.sin(a),1.55,.275*Math.cos(a))}
 }
 await save(kind,.26)
}
root=new T.Group()
slab(2,.99,.32,.09,bone);slab(.025,.83,.016,.007,gold,0,0,.16);slab(1.97,.96,.04,.02,gold,0,0,-.08)
await save('domino',.16)
root=new T.Group();slab(1,1,1,.135,bone)
for(let i=0;i<6;i++){
 const g=new T.Group();root.add(g)
 for(const j of [[4],[0,8],[0,4,8],[0,2,6,8],[0,2,4,6,8],[0,2,3,5,6,8]][i]){
  const dot=new T.Mesh(new T.SphereGeometry(.079,16,10),i===0?red:ink);dot.scale.z=.23;dot.position.set((j%3-1)*.275,(1-Math.floor(j/3))*.275,.496);g.add(dot)
 }
 if(i<4)g.rotation.y=i*pi/2;else g.rotation.x=i===4?pi/2:-pi/2
}
await save('die')
for(const kind of ['coin','striker','wheel','royal']){
 root=new T.Group()
 if(kind==='coin'||kind==='striker'){
  const m=mat(0xffffff);m.name='enamel'
  lathe(m,[[0,0],[.94,0],[1,.048],[1,.18],[.955,.24],[.91,.25],[.87,.205],[.81,.24],[.73,.22],[.68,.24],[.38,.24],[.31,.19],[0,.2]])
  band(.8,.24,.021);band(.365,.233,.018)
  if(kind==='striker'){
   for(let i=0;i<10;i++){
    const a=i*pi/5
    const petal=mesh(new T.SphereGeometry(1,10,6),gold,.54*Math.sin(a),.242,.54*Math.cos(a))
    petal.scale.set(.079,.046,.214);petal.rotation.y=a
   }
   mesh(new T.SphereGeometry(.22,16,12),gold,0,.22).scale.y=.42
  }
 }else{
  for(const r of [.937,.977,1])band(r,0,.012)
  const gem=kind==='royal',count=gem?32:48
  for(let i=0;i<count;i++){
   const a=tau*i/count
   const piece=mesh(new T.OctahedronGeometry(gem?.036:.024),gem?[mat(0xff366e,.38,.16),mat(0x0adddc,.34,.14),mat(0xaa71ff,.38,.16),bone][i%4]:bone,.96*Math.cos(a),.013,.96*Math.sin(a))
   piece.rotation.y=-a
  }
 }
 await save(kind,pi/2)
}
for(const [name,color] of Object.entries({cherry:0xb50925,grapes:0x801bcc,lemon:0xffcf09,orange:0xff7004,strawberry:0xed1723,mango:0xff9912,watermelon:0x388537,apple:0x96cb29})){
 root=new T.Group()
 const skin=mat(color,.03,.24),leaf=mat(0x40952c,.04,.39)
 function berry(x,y,z,w,h,m=skin){
  const o=mesh(new T.SphereGeometry(1,24,16),m,x,y,z)
  o.scale.set(w,h,w);return o
 }
 if(name==='grapes'){
  for(let level=0;level<4;level++)for(let j=0;j<4-level;j++){
   berry((j-(3-level)/2)*.43,.45-level*.4,0,.285,.295)
   if(j<3-level)berry((j-(2-level)/2)*.43,.31-level*.4,.38,.269,.28)
  }
 }else if(name==='cherry'){
  for(const k of [-1,1]){
   berry(k*.43,-.32,-k*.12,.51,.48)
   berry(k*.2,.36,0,.037,.72,leaf).rotation.z=k*.36
  }
 }else if(name==='strawberry'){
  lathe(skin,[[0,-1],[.24,-.89],[.61,-.38],[.79,.2],[.72,.56],[.48,.71],[0,.71]])
  for(let i=0;i<6;i++)for(let j=0;j<12;j++){
   const a=(j+i*.5)*pi/6,r=[.32,.48,.62,.69,.77,.76][i]
   berry(r*Math.sin(a),-.77+i*.24,r*Math.cos(a),.026,.05,bone)
  }
 }else if(name==='watermelon'){
  berry(0,0,0,.89,.99)
  for(let i=0;i<10;i++){
   const a=i*pi/5
   const l=mesh(new T.SphereGeometry(1,8,24,a,.18),mat(0x97c83e))
   l.scale.set(.903,1,.903)
  }
 }else if(name==='apple'){
  lathe(skin,[[0,-.72],[.39,-.81],[.66,-.68],[.88,-.21],[.94,.29],[.8,.65],[.52,.79],[.2,.71],[0,.56]])
  berry(0,.74,0,.049,.25,mat(0x562914)).rotation.z=-.25
 }else{
  const o=berry(0,0,0,name==='orange'?.91:.74,1)
  o.rotation.z=name==='lemon'?1.13:name==='mango'?-.49:0
 }
 if(name!=='watermelon')berry(.26,name==='cherry'?1:.84,.13,.145,.42,leaf).rotation.z=-1.13
 await save(name,.12)
}
