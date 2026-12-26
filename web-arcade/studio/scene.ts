import * as T from 'three'
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js'
import {live} from './live'
const params=new URL(location.href).searchParams
const kind=document.body.dataset.game||params.get('kind')||params.get('game')||location.pathname.split('/')[2]
const names:Record<string,string[]>={'lucky-fruit':['cherry','grapes','lemon','orange','strawberry','mango','watermelon','apple'],chess:[...'prnbqk'],ludo:['t','die'],carrom:['striker','coin'],domino:['domino'],wheel:['wheel'],'royal-gem-wheel':['royal']}
async function start(id:string){
 if(['chess','ludo','carrom','lucky-fruit'].includes(id))return live(id,names[id])
 const name=names[id][0],model=(await new GLTFLoader().loadAsync(new URL('./models/'+name+'.glb',import.meta.url).href)).scene
 const gl=new T.WebGLRenderer({alpha:true,antialias:true,powerPreference:'low-power'})
 const stage=new T.Scene(),cam=new T.OrthographicCamera(-1.05,1.05,1.05,-1.05,.01,20)
 cam.position.z=6
 const sun=new T.DirectionalLight(0xfff1d9,3.1),rim=new T.DirectionalLight(0xb9dcff,2.6)
 sun.position.set(-3,5,4);rim.position.set(3,1,-1)
 stage.add(new T.HemisphereLight(0xffffff,0x967050,1.65),sun,rim,model)
 const canvas=gl.domElement
 if(id==='domino'){
  cam.top=.56;cam.bottom=-.56;cam.updateProjectionMatrix()
  gl.setSize(192,102);gl.render(stage,cam)
  const tile=document.createElement('canvas');tile.width=192;tile.height=102
  tile.getContext('2d')!.drawImage(canvas,0,0)
  document.documentElement.style.setProperty('--tile-art','url("'+tile.toDataURL()+'")')
  const style=document.createElement('style');style.textContent='.dv-tile{background:var(--tile-art) center/100% 100% no-repeat!important;border:0!important}';document.head.append(style)
  Object.assign(window,{dominoBlank:tile})
  gl.dispose();gl.forceContextLoss();document.documentElement.dataset.glb='ready';return
 }
 const disc=document.querySelector<HTMLImageElement>('.assembly .disc'),host=disc?.parentElement||document.querySelector<HTMLElement>('.wheel-frame')
 if(!host)throw Error('wheel not mounted')
 const size=Math.max(240,Math.min(540,Math.ceil(host.clientWidth*1.25)))
 gl.setSize(size,size,false)
 canvas.style.cssText='position:absolute;pointer-events:none;z-index:2;aspect-ratio:1;height:auto;'+(disc?'inset:6.61%;width:86.78%;':'inset:2%;width:96%;')
 host.append(canvas)
 if(disc){
  await disc.decode()
  const atlas=new T.Texture(disc);atlas.colorSpace=T.SRGBColorSpace;atlas.needsUpdate=true
  // Sample the underlying dial through each facet, with wavelength-dependent bending.
  model.traverse(o=>{
   if(!(o instanceof T.Mesh)||o.geometry.attributes.position.count>30)return
   o.material=new T.ShaderMaterial({
    uniforms:{dial:{value:atlas},tint:{value:o.material.color}},
    vertexShader:`varying vec3 n; varying vec2 uvDial;
    void main(){
     n=normalize(normalMatrix*normal);
     vec4 p=modelMatrix*vec4(position,1.);
     uvDial=.5+p.xy/2.1;
     gl_Position=projectionMatrix*viewMatrix*p;
    }`,
    fragmentShader:`uniform sampler2D dial;uniform vec3 tint;varying vec3 n;varying vec2 uvDial;
    void main(){
     vec2 bend=refract(vec3(0.,0.,-1.),normalize(n),.63).xy*.14;
     vec3 rgb=vec3(texture2D(dial,uvDial+bend*.93).r,texture2D(dial,uvDial+bend).g,texture2D(dial,uvDial+bend*1.07).b);
     float glint=pow(max(0.,dot(normalize(n),normalize(vec3(-.6,.5,.7)))),10.);
     gl_FragColor=vec4(rgb*.55+tint*.66+vec3(glint),1.);
     #include <colorspace_fragment>
    }`})
  })
 }
 let raf=0
 function draw(){
  raf=0
  if(!host!.contains(canvas))host!.append(canvas)
  if(disc){
   const m=new DOMMatrixReadOnly(getComputedStyle(disc).transform)
   cam.rotation.z=Math.atan2(m.b,m.a)
   if(disc.getAnimations().some(a=>a.playState==='running'))wake()
  }else cam.rotation.z=(parseFloat(host!.style.getPropertyValue('--rotation'))||0)*Math.PI*2
  gl.render(stage,cam)
 }
 function wake(){if(!raf)raf=requestAnimationFrame(draw)}
 new MutationObserver(wake).observe(disc||host,{attributes:true,attributeFilter:['style'],childList:true})
 disc?.addEventListener('transitionend',wake)
 draw();document.documentElement.dataset.glb='live'
}
if(kind&&names[kind])start(kind).catch(()=>document.documentElement.dataset.glb='fallback')
