import {RING} from '../../tabletop-games/model'
const game=document.documentElement.dataset.table!
const reduce=matchMedia('(prefers-reduced-motion: reduce)')
const shell=document.querySelector<HTMLElement>('.vu-boardgame,.tt-shell,.vu-cards')!
if(shell){
 const toggle=document.createElement('button')
 toggle.className='sfx';toggle.type='button'
 let muted=false
 try{muted=localStorage.getItem('vu-fx-off')==='1'}catch{}
 function icon(){
  toggle.setAttribute('aria-label',muted?'تشغيل الصوت':'كتم الصوت')
  toggle.setAttribute('aria-pressed',String(!muted))
  toggle.innerHTML='<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M3 9h4l5-4v14l-5-4H3z"/><path d="'+(muted?'M16 9l6 6m0-6-6 6':'M16 8q4 4 0 8m3-11q7 7 0 14')+'"/></svg>'
 }
 icon();shell.append(toggle)
 let audio:AudioContext|undefined,sample:AudioBuffer|undefined
 const bytes=fetch('./touch.wav').then(r=>r.arrayBuffer()).catch(()=>null)
 // Decode off the gesture path. The live output is created only on user interaction.
 let early:{rate:number;gain:number;at:number}|undefined
 void bytes.then(async b=>{
  if(!b)return
  const decoder=new OfflineAudioContext(1,1,32000)
  sample=await decoder.decodeAudioData(b)
  if(early&&performance.now()-early.at<180)play(early.rate,early.gain)
  early=undefined
 }).catch(()=>{})
 function unlock(){
  if(!audio&&window.AudioContext){
   audio=new AudioContext({latencyHint:'interactive'})

  }
  if(audio?.state==='suspended')void audio.resume().catch(()=>{})
 }
 function play(rate=1,gain=.48){
  if(!audio||muted||document.hidden)return
  if(!sample){early={rate,gain,at:performance.now()};return}
  const src=audio.createBufferSource(),vol=audio.createGain()
  src.buffer=sample;src.playbackRate.value=rate;vol.gain.value=gain
  src.connect(vol).connect(audio.destination);src.start()
 }
 toggle.onclick=()=>{muted=!muted;icon();try{localStorage.setItem('vu-fx-off',muted?'1':'0')}catch{};if(!muted){unlock();play()}}
 const burst=(x:number,y:number,n:number)=>{
  if(reduce.matches)return
  for(let i=0;i<n;i++){
   const s=document.createElement('i');s.className='sparkle'
   s.style.left=x+'px';s.style.top=y+'px';document.body.append(s)
   const a=i*2.4,d=n>8?65+i*3:16+i*4
   s.animate([{opacity:1,transform:'scale(.6)'},{opacity:0,transform:'translate('+Math.cos(a)*d+'px,'+Math.sin(a)*d+'px) rotate(135deg) scale(.1)'}],{duration:260+i*14,easing:'ease-out'}).finished.then(()=>s.remove())
  }
 }
 document.addEventListener('pointerdown',event=>{
  if(!muted)unlock()
  const button=(event.target as Element).closest('button')
  if(!button||button===toggle||button.disabled)return
  if(game==='carrom')return
  burst(event.clientX,event.clientY,5)
  if(game==='ludo'&&button.classList.contains('tt-primary')){
   play();if(!reduce.matches)document.querySelector('.tt-primary')?.animate([{transform:'scale(.94)'},{transform:'scale(1.03)'},{transform:'scale(1)'}],{duration:210})
  }else if(game!=='ludo')play(1.28,.22)
 },true)
 window.addEventListener('vu-carrom',event=>{
  const action=(event as CustomEvent).detail
  if(action==='release')play(1.22,.45)
  if(action==='impact')play(1.52,.23)
  if(action==='pocket'){play(.68,.58);setTimeout(()=>play(.53,.19),72)}
 })
 window.addEventListener('vu-played',event=>{
  if(game!=='ludo'&&game!=='carrom')play(.96)
  const finished=(event as CustomEvent).detail==='finished'
  const target=shell.querySelector('.cg-arena,.tt-stage,.vu-grid')
  if(!target||reduce.matches)return
  const r=target.getBoundingClientRect()
  if(finished)burst(r.x+r.width/2,r.y+r.height/2,32)
  if(game==='uno'||game==='domino'){
   shell.querySelector('.cg-canvas')?.animate([{transform:'translateY(8px) scale(.97)'},{transform:'none'}],{duration:170,easing:'ease-out'})
  }
 })
 if(game==='ludo'){
  const board=shell.querySelector<HTMLImageElement>('.tt-board')!
  const colors=['#cd173c','#008368','#fbb519','#2361cb']
  let svg='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 900 900"><defs>'
  for(const [i,c] of [...colors,'#fbe9be'].entries())svg+='<linearGradient id="c'+i+'" x2=".45" y2="1"><stop stop-color="#fff4bc"/><stop offset=".14" stop-color="'+c+'"/><stop offset=".8" stop-color="'+c+'"/><stop offset="1" stop-color="#815129"/></linearGradient>'
  svg+='</defs><rect width="900" height="900" fill="#442402"/>'
  for(let i=0;i<4;i++){
   svg+='<g transform="rotate('+90*i+' 450 450)"><rect x="544" y="4" width="352" height="352" rx="22" fill="url(#c'+i+')" stroke="#ffde8b" stroke-width="5"/><rect x="565" y="25" width="310" height="310" rx="90" fill="#100c374d" stroke="#ffedb8" stroke-width="4"/>'
   for(const x of [650,795])for(const y of [110,258])svg+='<circle cx="'+x+'" cy="'+y+'" r="51" fill="#13083580" stroke="#f7c165" stroke-width="7"/><circle cx="'+x+'" cy="'+y+'" r="42" fill="none" stroke="#fff1bb" stroke-width="2"/>'
   for(let j=1;j<=5;j++)svg+='<rect x="422" y="'+(j*60+2)+'" width="56" height="56" rx="8" fill="url(#c'+i+')"/>'
   svg+='<path d="M360 360H540L450 450Z" fill="url(#c'+i+')" stroke="#fed878" stroke-width="4"/></g>'
  }
  for(const [i,[r,c]] of RING.entries()){
   const start=i%13===0
   svg+='<rect x="'+(c*60+2)+'" y="'+(r*60+2)+'" width="56" height="56" rx="8" fill="url(#c'+(start?i/13:4)+')"/>'
   if(start||i%13===8)svg+='<path transform="translate('+(c*60+30)+' '+(r*60+30)+')" fill="'+(start?'#fff6bf':'#9b5b19')+'" d="M0-23L6-7L22-7L10 4L13 20L0 11L-13 20L-10 4L-22-7L-6-7Z"/>'
  }
  svg+='<circle cx="450" cy="450" r="26" fill="#113958" stroke="#fdd589" stroke-width="7"/></svg>'
  if(board)board.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(svg)
 }
}
