import {chromium} from 'playwright-core'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {mkdirSync,writeFileSync} from 'node:fs'
import {strict as assert} from 'node:assert'
const server=spawn(process.execPath,['studio/local.mjs'],{stdio:['ignore','pipe','inherit']})
const origin=String((await once(server.stdout,'data'))[0]).trim()
const browser=await chromium.launch({executablePath:process.env.ARCADE_CHROMIUM||'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',args:['--enable-unsafe-swiftshader','--use-angle=swiftshader','--disable-background-timer-throttling','--disable-renderer-backgrounding','--disable-backgrounding-occluded-windows']})
const out='evidence/boards';mkdirSync(out,{recursive:true})
const tests=process.argv.slice(2)
for(const game of tests.length?tests:['chess','orbit','carrom','ludo','domino','uno','wheel']){
 const report={game,layouts:[],errors:[]}
 const pages=[]
 try{
  for(const id of ['','?b']){
   const p=await browser.newPage({viewport:{width:390,height:844},hasTouch:true,isMobile:true})
   pages.push(p)
   p.setDefaultTimeout(30000)
   p.on('pageerror',e=>report.errors.push(e.message))
   p.on('response',r=>{if(r.status()>399)report.errors.push(r.url())})
   await p.goto(origin+'/g/'+game+'/review/'+id)
   await p.waitForFunction(()=>window.qaState?.connected)
  }
  const [one,two]=pages
  const state=p=>p.evaluate(()=>window.qaState)
  let s=await state(one),turn=s.game.board.turnUid||s.game.board.white
  let p=turn==='Bob'?two:one,other=p===one?two:one
  await p.bringToFront()
  if(!['orbit','uno'].includes(game))await p.waitForFunction(()=>document.documentElement.dataset.glb,undefined,{timeout:20000})
  report.glb=await p.evaluate(()=>document.documentElement.dataset.glb)
  report.ms=await p.evaluate(()=>performance.getEntriesByType('navigation')[0].loadEventEnd)
  if(['domino','uno'].includes(game)){
   const a=(await state(one)).game.board,b=(await state(two)).game.board
   assert.notDeepEqual(a.you?.hand??a.hand,b.you?.hand??b.hand)
   assert(a.players.concat(b.players).every(x=>!x.hand&&!x.tiles));report.private=true
  }
  for(const width of [320,480,390]){
   await p.setViewportSize({width,height:width===320?640:844});await p.waitForTimeout(260)
   report.layouts.push(await p.evaluate(()=>({w:innerWidth,scroll:document.documentElement.scrollWidth,height:document.documentElement.scrollHeight,buttons:document.querySelectorAll('button').length})))
   await p.screenshot({path:out+'/'+game+width+'.png'})
  }
  const tap=sel=>p.locator(sel).first().tap({timeout:3200})
  if(game==='chess'){await tap('[data-square=e2]');await tap('[data-square=e4]')}
  if(game==='orbit')await tap('[data-column="3"]:enabled')
  if(game==='wheel')await tap('.spin:enabled')
  if(game==='ludo')await tap('.tt-primary:enabled')
  if(game==='carrom'){
   const hit=p.locator('.tt-striker-hit');await hit.tap()
   const r=await hit.boundingBox(),x=r.x+r.width/2,y=r.y+r.height/2
   const cd=await p.context().newCDPSession(p)
   const touch=(type,dy=0)=>cd.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchStart'||type==='touchMove'?[{x,y:y+dy}]:[]})
   await touch('touchStart');await touch('touchMove',31);await touch('touchCancel')
   await p.waitForTimeout(220);assert.equal((await state(p)).game.version,s.game.version)
   await touch('touchStart');await touch('touchMove',58);await p.screenshot({path:out+'/aim.png'});await touch('touchEnd')
  }
  if(['uno','domino'].includes(game)){
   const sel='.hand-item:enabled'
   await tap((await p.locator(sel).count())?sel:'.cg-main:enabled')
   if(await p.locator('.cg-side:enabled,.cg-color:enabled').count())await tap('.cg-side:enabled,.cg-color:enabled')
  }
  await other.waitForFunction(v=>window.qaState.game.version>v,s.game.version,{timeout:4000})
  report.shared=(await state(other)).game.version
  report.raf=await p.evaluate(()=>new Promise(resolve=>requestAnimationFrame(first=>{let n=0;function f(t){n++;if(t-first>=1100)resolve(1000*n/(t-first));else requestAnimationFrame(f)}requestAnimationFrame(f)})))
  await p.screenshot({path:out+'/'+game+'-after.png'})
  await other.reload();await other.waitForFunction(v=>window.qaState?.game.version===v,report.shared);report.rejoin=true
 }catch(e){report.errors.push(e.message.slice(0,300));await pages.at(-1)?.screenshot({path:out+'/'+game+'-problem.png'}).catch(()=>{})}
 finally{for(const p of pages)await p.close();writeFileSync(out+'/'+game+'.json',JSON.stringify(report,null,2));console.log(JSON.stringify(report))}
}
await browser.close();server.kill()
