import * as T from 'three'
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js'
const params=new URL(location.href).searchParams
const kind=document.body.dataset.game||params.get('kind')||params.get('game')||location.pathname.split('/')[2]||document.body.dataset.game
const names:Record<string,string[]>={chess:[...'prnbqk'],ludo:['t','die'],carrom:['striker','coin'],domino:['domino'],wheel:['wheel'],'royal-gem-wheel':['royal']}
const light=(navigator.hardwareConcurrency||2)<=4
async function start(id:string){
 const gl=new T.WebGLRenderer({alpha:true,antialias:!light,preserveDrawingBuffer:true,powerPreference:'low-power'})
 const loader=new GLTFLoader(), stage=new T.Scene(), cam=new T.OrthographicCamera(-1,1,1,-1,.01,20)
 cam.position.z=6
 const sun=new T.DirectionalLight(0xfff1d9,3.1),rim=new T.DirectionalLight(0xb9dcff,2.6)
 sun.position.set(-3,5,4);rim.position.set(3,1,-1)
 stage.add(new T.HemisphereLight(0xffffff,0x967050,1.65),sun,rim)
 const maps=new Map<string,HTMLCanvasElement>()
 function render(root:T.Object3D,key:string,color:number,w=144,h=w){
  stage.add(root)
  root.traverse(o=>{if(o instanceof T.Mesh && o.material.name==='enamel')o.material.color.setHex(color)})
  const box=new T.Box3().setFromObject(root,true),size=box.getSize(new T.Vector3()),p=box.getCenter(new T.Vector3())
  const span=Math.max(size.y,size.x*h/w)*.518
  cam.position.set(p.x,p.y,6);cam.left=-(cam.right=span*w/h);cam.bottom=-(cam.top=span);cam.updateProjectionMatrix()
  gl.setSize(w,h);gl.render(stage,cam)
  const c=document.createElement('canvas');c.width=w;c.height=h;c.getContext('2d')!.drawImage(gl.domElement,0,0)
  maps.set(key,c);stage.remove(root);return c
 }
 function apply(){
  for(const img of document.querySelectorAll<HTMLImageElement>('.vu-cell img,.tt-token img,.tt-seat img,.tt-dice')){
   const key=img.src.split('/').pop()!.split('.')[0],canvas=maps.get(key)
   if(canvas && img.dataset.glb!==key){img.dataset.glb=key;img.style.opacity='0'
    const copy=canvas.cloneNode() as HTMLCanvasElement;copy.getContext('2d')!.drawImage(canvas,0,0)
    copy.style.cssText='position:absolute;inset:0;margin:auto;width:98%;height:98%;pointer-events:none;filter:drop-shadow(0 2px 1px #24150770)'
    const container=img.parentElement!
    if(img.classList.contains('tt-dice')||container.classList.contains('tt-seat')){
     img.style.opacity='';img.style.content='url("'+canvas.toDataURL()+'")'
    }else{
     if(getComputedStyle(container).position==='static')container.style.position='relative'
     container.querySelector('canvas')?.remove();container.append(copy)
    }
   }else if(!canvas && img.dataset.glb){img.style.content='';delete img.dataset.glb}
  }
 }
 try{
  for(const name of names[id]){
   const model=(await loader.loadAsync(new URL('./models/'+name+'.glb',import.meta.url).href)).scene
   if(id==='chess'){
    for(const [code,tone] of [['w',0xffebcc],['b',0x302b38]] as const)render(model,code+name,tone)
   }else if(name==='t'){
    for(const [color,tone] of Object.entries({red:0xce2f44,blue:0x307bd4,yellow:0xffbe24,green:0x119568}))render(model,'token_'+color,tone)
   }else if(name==='die'){
    for(let i=0;i<6;i++){
     const axis=new T.Quaternion().setFromEuler(new T.Euler(i===4?-Math.PI/2:i===5?Math.PI/2:0,i<4?-i*Math.PI/2:0,0))
     model.quaternion.setFromEuler(new T.Euler(.12,-.12,0)).multiply(axis)
     render(model,'dice_'+(i+1),0)
    }
   }else if(id==='carrom'){
    for(const [key,color] of Object.entries(name==='coin'?{'0':0xc92e36,'1':0xffe3ab,'10':0x343144}:{'-1':0xd78c2d})){
     const c=render(model,key,color)
     window.dispatchEvent(new CustomEvent('arcade-disc',{detail:{key:Number(key),canvas:c}}))
    }
   }else if(id==='domino'){
    const tile=render(model,name,0,192,102)
    document.documentElement.style.setProperty('--tile-art','url("'+tile.toDataURL()+'")')
    const style=document.createElement('style');style.textContent='.dv-tile{background:var(--tile-art) center/100% 100% no-repeat!important;border:0!important}';document.head.append(style)
    Object.assign(window,{dominoBlank:tile})
   }else{
    const ring=render(model,name,0,light?384:768)
    const disc=document.querySelector<HTMLElement>('.assembly .disc'),host=disc?.parentElement||document.querySelector<HTMLElement>('.wheel-frame')
    if(host){
     ring.style.cssText='position:absolute;pointer-events:none;z-index:2;aspect-ratio:1;height:auto;'+(disc?'inset:6.61%;width:86.78%;':'inset:2%;width:96%;transform:rotate(var(--rotation,0turn))')
     if(disc){const sync=()=>{ring.style.transition=getComputedStyle(disc).transition;ring.style.transform=disc.style.transform};sync();new MutationObserver(sync).observe(disc,{attributes:true,attributeFilter:['style']})}
     host.append(ring)
     new MutationObserver(()=>{if(!host.contains(ring))host.append(ring)}).observe(host,{childList:true})
    }
   }
   model.traverse(o=>{if(o instanceof T.Mesh){o.geometry.dispose();o.material.dispose()}})
   apply()
  }
  if(id==='chess'||id==='ludo')new MutationObserver(apply).observe(document.body,{childList:true,subtree:true,attributes:true,attributeFilter:['src']})
  document.documentElement.dataset.glb='ready'
 }finally{gl.dispose();gl.forceContextLoss()}
}
if(kind&&names[kind])start(kind).catch(()=>document.documentElement.dataset.glb='fallback')

