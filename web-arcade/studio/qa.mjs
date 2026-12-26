import {chromium} from 'playwright-core'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {mkdirSync,writeFileSync} from 'node:fs'
import {strict as assert} from 'node:assert'
const server=spawn(process.execPath,['studio/local.mjs'],{stdio:['ignore','pipe','inherit']})
const origin=String((await once(server.stdout,'data'))[0]).trim()
const browser=await chromium.launch({executablePath:process.env.ARCADE_CHROMIUM||'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',args:[...(process.env.QA_FILM||process.env.QA_CPU?['--disable-gpu-compositing']:[]),'--enable-unsafe-swiftshader','--use-angle=swiftshader','--disable-background-timer-throttling','--disable-renderer-backgrounding','--disable-backgrounding-occluded-windows']})
const width=Number(process.env.QA_WIDTH||390);const out=process.env.QA_FILM?'evidence/motion':(process.env.QA_CPU?'evidence/cpu':'evidence/royal')+width;mkdirSync(out,{recursive:true})
const tests=process.argv.slice(2)
for(const game of tests.length?tests:['chess','orbit','carrom','ludo','domino','uno','wheel']){
 const report={game,layouts:[],errors:[]}
 const pages=[]
 try{
  for(const id of ['','?b']){
   const p=await browser.newPage({viewport:{width,height:width===320?640:844},hasTouch:true,isMobile:true})
   pages.push(p)
   p.setDefaultTimeout(30000)
   p.on('pageerror',e=>report.errors.push(e.message))
   p.on('response',r=>{if(r.status()>399)report.errors.push(r.url())})
   await p.addInitScript(()=>{
    window.effects=[]
    const play=AudioBufferSourceNode.prototype.start
    AudioBufferSourceNode.prototype.start=function(...args){
     window.effects.push({time:performance.now(),duration:this.buffer?.duration,rate:this.playbackRate.value})
     return play.apply(this,args)
    }
   })
   await p.goto(origin+'/g/'+game+'/review/'+id)
   await p.waitForFunction(()=>window.qaState?.connected);if(!['orbit','uno'].includes(game))await p.waitForFunction(()=>document.documentElement.dataset.glb);if(id==='')report.ready=await p.evaluate(()=>performance.now())
  }
  const [one,two]=pages
  await Promise.all(pages.map(p=>p.waitForFunction(()=>window.qaState?.game?.status==='playing')))
  const state=p=>p.evaluate(()=>window.qaState)
  let s=await state(one),turn=s.game.board.turnUid||s.game.board.white
  let p=turn==='Bob'?two:one,other=p===one?two:one
  await p.bringToFront()
  if(!['orbit','uno'].includes(game))await p.waitForFunction(()=>document.documentElement.dataset.glb,undefined,{timeout:20000})
  report.glb=await p.evaluate(()=>document.documentElement.dataset.glb)
  if(report.glb==='fallback')throw Error('GLB failed');report.ms=await p.evaluate(()=>performance.getEntriesByType('navigation')[0].loadEventEnd)
  if(['domino','uno'].includes(game)){
   const a=(await state(one)).game.board,b=(await state(two)).game.board
   assert.notDeepEqual(a.you?.hand??a.hand,b.you?.hand??b.hand)
   assert(a.players.concat(b.players).every(x=>!x.hand&&!x.tiles));report.private=true
  }
  for(const w of [width]){
   await p.setViewportSize({width,height:width===320?640:844});await p.waitForTimeout(260)
   report.layouts.push(await p.evaluate(()=>({w:innerWidth,scroll:document.documentElement.scrollWidth,height:document.documentElement.scrollHeight,buttons:document.querySelectorAll('button').length})))
   await p.screenshot({path:out+'/'+game+width+'.png'})
  }
  await p.evaluate(()=>{window.ticks=[];requestAnimationFrame(function step(t){window.ticks.push(t);if(t-window.ticks[0]<2300)requestAnimationFrame(step)})})
  const frames=[]
  const capture=process.env.QA_FILM?await p.context().newCDPSession(p):null
  if(capture){
   capture.on('Page.screencastFrame',e=>{
    frames.push([e.metadata.timestamp,e.data])
    capture.send('Page.screencastFrameAck',{sessionId:e.sessionId}).catch(()=>{})
   })
   report.epoch=await p.evaluate(()=>performance.timeOrigin)
   await capture.send('Page.startScreencast',{format:'jpeg',quality:90,maxWidth:390,maxHeight:844})
   await p.waitForTimeout(700)
  }
  const tap=sel=>p.locator(sel).first().tap({timeout:3200})
  if(game==='chess'){assert.equal(await p.locator('.dial').count(),2);await tap('[data-square=e2]');await tap('[data-square=e4]')}
  if(game==='orbit')await tap('[data-column="3"]:enabled')
  if(game==='wheel')await tap('.spin:enabled')
  if(game==='ludo')await tap('.tt-primary:enabled')
  if(game==='carrom'){
   assert.equal(await p.locator('.tt-manual').count(),0)
   const hit=p.locator('.tt-striker-hit')
   const first=await hit.boundingBox(),rail=p.locator('.tt-place-rail'),bar=await rail.boundingBox()
   await rail.tap({position:{x:bar.width*.27,y:bar.height/2}})
   assert.ok(Math.abs((await hit.boundingBox()).x-first.x)>9)
   await hit.tap()
   const r=await hit.boundingBox(),x=r.x+r.width/2,y=r.y+r.height/2
   const cd=await p.context().newCDPSession(p)
   const touch=(type,dy=0)=>cd.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchStart'||type==='touchMove'?[{x,y:y+dy}]:[]})
   await touch('touchStart');await touch('touchMove',31);await touch('touchCancel')
   await p.waitForTimeout(220);assert.equal((await state(p)).game.version,s.game.version)
   await touch('touchStart');await touch('touchMove',58)
   await p.waitForFunction(()=>document.querySelector('.tt-charge').value>0,null,{timeout:1800})
   assert.equal((await state(p)).game.version,s.game.version)
   await p.screenshot({path:out+'/aim.png'});await touch('touchEnd')
  }
  if(['uno','domino'].includes(game)){
   const sel='.hand-item:enabled'
   await tap((await p.locator(sel).count())?sel:'.cg-main:enabled')
   if(await p.locator('.cg-side:enabled,.cg-color:enabled').count())await tap('.cg-side:enabled,.cg-color:enabled')
  }
  await other.waitForFunction(v=>window.qaState.game.version>v,s.game.version,{timeout:4000})
  report.shared=(await state(other)).game.version;assert.equal(report.shared,s.game.version+1)
  report.raf=await p.evaluate(()=>new Promise(resolve=>requestAnimationFrame(first=>{let n=0;function f(t){n++;if(t-first>=1100)resolve(1000*n/(t-first));else requestAnimationFrame(f)}requestAnimationFrame(f)})))
  await p.screenshot({path:out+'/'+game+'-after.png'});report.active=await p.evaluate(()=>1000*(ticks.length-1)/(ticks.at(-1)-ticks[0]))
  if(capture){
   await p.waitForTimeout(800)
   await capture.send('Page.stopScreencast')
   writeFileSync('studio/out/'+game+'-capture.json',JSON.stringify(frames))
   report.frames=frames.length
  }
  report.effects=await p.evaluate(()=>window.effects)
  if(['chess','ludo','carrom','domino','uno'].includes(game)){
   assert(report.effects.length>0,'missing audio')
   await p.locator('.sfx').tap()
   assert.equal(await p.locator('.sfx').getAttribute('aria-pressed'),'false')
   report.mute=true
  }
  await other.reload();await other.waitForFunction(v=>window.qaState?.game.version===v,report.shared);report.rejoin=true
 }catch(e){report.errors.push(e.message.slice(0,300));await pages.at(-1)?.screenshot({path:out+'/'+game+'-problem.png'}).catch(()=>{})}
 finally{for(const p of pages)await p.close();writeFileSync(out+'/'+game+'.json',JSON.stringify(report,null,2));console.log(JSON.stringify(report))}
}
await browser.close();server.kill()
