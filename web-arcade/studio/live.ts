import {mergeGeometries} from 'three/addons/utils/BufferGeometryUtils.js'
import * as T from 'three'
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js'

// One shared, demand-driven camera. DOM controls retain focus and hit testing.
export async function live(id:string,files:string[]){
 const gl=new T.WebGLRenderer({alpha:true,antialias:true,powerPreference:'low-power'})
 const layer=gl.domElement,scene=new T.Scene(),camera=new T.OrthographicCamera(0,1,1,0,.1,2000)
 camera.position.z=1000
 const key=new T.DirectionalLight(0xffefd4,2.7),edge=new T.DirectionalLight(0xcceaff,3)
 key.position.set(-4,5,4);edge.position.set(3,2,-1)
 scene.add(key,edge,new T.HemisphereLight(0xfffaff,0x9d7660,1.8))
 const models=new Map<string,T.Group>(),loader=new GLTFLoader()
 await Promise.all(files.map(async name=>{
  const model=(await loader.loadAsync(new URL('./models/'+name+'.glb',import.meta.url).href)).scene
  // Batch static components by material once, keeping each playing piece movable.
  model.updateMatrixWorld(true)
  const batches=new Map<T.Material,T.BufferGeometry[]>()
  model.traverse(m=>{
   if(!(m instanceof T.Mesh))return
   const list=batches.get(m.material)??[]
   const g=m.geometry.index?m.geometry.toNonIndexed():m.geometry.clone()
   list.push(g.applyMatrix4(m.matrixWorld));batches.set(m.material,list)
  })
  model.clear();model.rotation.set(0,0,0);model.scale.setScalar(1)
  for(const [material,list] of batches)model.add(new T.Mesh(mergeGeometries(list),material))
  const box=new T.Box3().setFromObject(model,true),s=box.getSize(new T.Vector3())
  model.position.sub(box.getCenter(new T.Vector3()))
  const group=new T.Group();group.add(model);group.scale.setScalar(1/Math.max(s.x,s.y))
  models.set(name,group)
 }))
 const colors:Record<string,number>={w:0xffedcf,b:0x302b38,red:0xce2f44,blue:0x307bd4,yellow:0xffbe24,green:0x119568,coin:0xffe3ab,black:0x343144,striker:0x02b4a9}
 const pool=new Map<string,T.Group>()
 function place(k:string,name:string,x:number,y:number,size:number,color='',angle=0){
  let o=pool.get(k)
  if(!o){
   const model=models.get(name)!.clone()
   model.traverse(m=>{if(m instanceof T.Mesh&&m.material.name==='enamel'){
    m.material=m.material.clone();m.material.color.setHex(colors[color])
   }})
   o=new T.Group();o.add(model);scene.add(o);pool.set(k,o)
  }
  o.visible=true;o.position.set(x,innerHeight-y,0);o.scale.setScalar(size);o.rotation.set(0,angle,0)
  return o
 }
 layer.style.cssText='position:fixed;left:0;top:0;pointer-events:none;z-index:9'
 layer.setAttribute('aria-hidden','true');document.body.append(layer)
 const selector=id==='chess'?'.vu-cell img':id==='ludo'?'.tt-token img,.tt-dice':id==='carrom'?'.tt-discs:not(.tt-guide)':'.fruit img'
 const style=document.createElement('style')
 style.textContent=selector.split(',').map(x=>'html[data-glb=live] '+x).join(',')+'{opacity:0!important}'
 document.head.append(style)
 let raf=0,until=0,active='',start=0,dead=false
 const reduced=matchMedia('(prefers-reduced-motion: reduce)').matches
 function resize(){
  gl.setPixelRatio(Math.min(devicePixelRatio,1.5));gl.setSize(innerWidth,innerHeight)
  camera.right=innerWidth;camera.top=innerHeight;camera.updateProjectionMatrix();wake()
 }
 function wake(){if(dead)return;if(!raf)raf=requestAnimationFrame(draw)}
 function animate(){until=performance.now()+(reduced?0:650);wake()}
 function draw(t:number){
  raf=0
  for(const o of pool.values())o.visible=false
  const count:Record<string,number>={}
  if(id==='carrom'){
   const surface=document.querySelector<HTMLElement>('.tt-surface')
   const r=surface?.getBoundingClientRect(),discs=(surface as any)?.arcadeDiscs
   if(!r||!discs)return
   for(const [n,x,y,a] of discs){
    const o=place('disc'+n,n<0?'striker':'coin',r.x+x*r.width/1000,r.y+y*r.height/1000,(n<0?58:44)*r.width*a/1000,n<0?'striker':n===0?'red':n<=9?'coin':'black')
    o.rotation.z=(x+y)/50
   }
  }else for(const img of document.querySelectorAll<HTMLImageElement>(selector)){
   const r=img.getBoundingClientRect(),file=img.src.split('/').pop()!.split('.')[0]
   if(!r.width||!r.height)continue
   const x=r.x+r.width/2,y=r.y+r.height/2,size=Math.min(r.width,r.height)
   const k=file+':'+(count[file]=(count[file]||0)+1)
   if(id==='chess'){
    const selected=img.closest('.sel')
    place(k,file[1],x,y-(selected?3:0),size*(file[1]==='p'?.74:.97),file[0],selected?.38:0)
   }else if(id==='ludo'){
    if(file.startsWith('token_'))place(k,'t',x,y,size,file.slice(6))
    else{
     const o=place('die','die',x,y,size*.78),i=Number(file.slice(5))-1
     if(Number.isNaN(i))o.rotation.set(t*.015,t*.019,t*.007)
     else o.quaternion.setFromEuler(new T.Euler(.12,-.12,0)).multiply(new T.Quaternion().setFromEuler(new T.Euler(i===4?-Math.PI/2:i===5?Math.PI/2:0,i<4?-i*Math.PI/2:0,0)))
    }
   }else{
    const u=active===file&&!reduced?Math.min(1,Math.max(0,(t-start)/600)):0
    const o=place(k,file,x,y-6*Math.sin(Math.PI*u),size*.91,'',u*Math.PI*2)
    o.rotation.z=.16*Math.sin(2*Math.PI*u)
   }
  }
  gl.render(scene,camera);document.documentElement.dataset.glb='live'
  if(id!=='carrom'&&t<until)wake()
 }
 const observer=new MutationObserver(records=>{
  if(id==='carrom'||id==='lucky-fruit')return
  if(id==='chess'&&!document.querySelector('.travel')){wake();return}
  if(records.some(m=>m.target instanceof Element&&m.target.closest('.vu-grid,.tt-stage,.tt-controls,.cockpit')))animate()
 })
 observer.observe(document.body,{childList:true,subtree:true,attributes:true,attributeFilter:['src','class','style']})
 document.addEventListener('pointerdown',e=>{active=(e.target as Element).closest<HTMLElement>('.fruit')?.dataset.item||'';start=performance.now();if(active)animate()},true)
 window.addEventListener('arcade-discs',wake);window.addEventListener('scroll',wake,true);window.addEventListener('resize',resize)
 layer.addEventListener('webglcontextlost',()=>{dead=true;observer.disconnect();layer.remove();document.documentElement.dataset.glb='fallback'})
 new ResizeObserver(wake).observe(document.body)
 document.fonts.ready.then(wake)
 resize();wake()
}
