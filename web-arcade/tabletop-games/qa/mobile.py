"""Isolated Chromium mobile-viewport test. Native authoritative engines, synthetic users."""
import os,subprocess,time,pathlib,urllib.request,json,tempfile,math,base64
from playwright.sync_api import sync_playwright
root=pathlib.Path(__file__).resolve().parent.parent
evidence=root/'evidence';evidence.mkdir(exist_ok=True)
port=18849
cmd=subprocess.Popen(['node','qa/serve.mjs'],cwd=root,env={**os.environ,'PORT':str(port)})
url=f'http://127.0.0.1:{port}'
init="""(()=>{
 const k=location.pathname.split('/')[2],base='/fixture/'+k+location.search;let listener;
 window.actions=[];
 window.voiceUpGameTransport={subscribe(f){listener=f;fetch(base).then(r=>r.json()).then(s=>{window.snap=s;f(s)});return ()=>{listener=null}},
 async action(a){window.actions.push(a);const r=await fetch(base,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(a)});if(!r.ok)throw Error('rejected');window.snap=await r.json();listener(window.snap)}};
 window.refresh=async()=>{window.snap=await(await fetch(base)).json();listener(window.snap)};
 window.offline=()=>listener({...window.snap,connected:false});
})()"""
try:
 for _ in range(70):
  try: urllib.request.urlopen(url+'/fixture/ludo').read();break
  except Exception: time.sleep(.1)
 with sync_playwright() as p:
  browser=p.chromium.launch(executable_path=os.environ.get('CHROMIUM','/usr/bin/chromium'),args=['--no-sandbox','--enable-unsafe-swiftshader','--disable-dev-shm-usage'])
  ctx=browser.new_context(viewport={'width':390,'height':844},device_scale_factor=1,is_mobile=True,has_touch=True)
  ctx.add_init_script(init); errors=[]; results=[]
  for k in ['ludo','carrom']:
   page=ctx.new_page();page.on('pageerror',lambda exc: errors.append(str(exc)));other=ctx.new_page();other.on('pageerror',lambda exc: errors.append(str(exc)));
   page.goto(url+'/g/'+k+'/');other.goto(url+'/g/'+k+'/?peer=2');
   page.wait_for_function('window.snap?.game?.version===1');other.wait_for_function('window.snap?.game?.version===1');
   control='.tt-primary' if k=='ludo' else '.tt-striker-hit'
   assert page.locator(control).is_enabled()
   if k=='ludo': assert not other.locator(control).is_enabled()
   else: assert not other.locator(control).is_visible()
   for w in [320,390,480]:
    page.set_viewport_size({'width':w,'height':844});assert page.evaluate('document.documentElement.scrollWidth<=innerWidth'),(k,w)
    if w==390:page.screenshot(path=str(evidence/(k+'-390.png')))
   page.set_viewport_size({'width':390,'height':844})
   if k=='ludo':
    assert page.locator('[data-token]').count()==8
    page.locator('.tt-primary').click();page.wait_for_function('window.snap.game.version===2'); assert page.locator('.tt-choice').count()==4
    page.locator('.tt-choice').nth(1).click();page.wait_for_function('window.snap.game.version===3')
    assert page.evaluate('window.snap.game.board.pos[0][1]')==0
    other.evaluate('window.refresh()');assert other.evaluate('window.snap.game.board.pos[0][1]')==0
   else:
    cdp=ctx.new_cdp_session(page)
    def touch(kind,x=0,y=0):
     cdp.send('Input.dispatchTouchEvent',{'type':kind,'touchPoints':[{'x':x,'y':y,'id':1}] if kind in ('touchStart','touchMove') else []})
    def center():
     r=page.locator('.tt-striker-hit').bounding_box();return r['x']+r['width']/2,r['y']+r['height']/2
    x,y=center()
    # Away from the target, a normal board scroll cannot launch a shot.
    touch('touchStart',x+75,y-125);touch('touchMove',x+75,y-50);touch('touchEnd');assert page.evaluate('window.actions.length')==0
    page.touchscreen.tap(x,y);assert page.evaluate('window.actions.length')==0
    touch('touchStart',x,y);touch('touchMove',x+50,y);touch('touchEnd');assert page.evaluate('window.actions.length')==0
    touch('touchStart',x,y);touch('touchMove',x,y-50);touch('touchEnd');assert page.evaluate('window.actions.length')==0
    touch('touchStart',x,y);touch('touchMove',x,y+50);touch('touchCancel');assert page.evaluate('window.actions.length')==0
    touch('touchStart',x,y);touch('touchMove',x,y+54);page.evaluate('window.offline()');touch('touchEnd');assert page.evaluate('window.actions.length')==0
    page.evaluate('window.refresh()');x,y=center();touch('touchStart',x-53,y);touch('touchEnd');newx,y=center()
    assert newx<x-45 and page.evaluate('window.actions.length')==0
    touch('touchStart',x,y);touch('touchEnd');x,y=center()
    page.screenshot(path=str(evidence/'carrom-ready-390.png'))
    stream=[]
    def frame(msg):
     stream.append((msg['metadata'].get('timestamp') or time.time(),base64.b64decode(msg['data'])))
     cdp.send('Page.screencastFrameAck',{'sessionId':msg['sessionId']})
    if os.environ.get('VIDEO'):
     cdp.on('Page.screencastFrame',frame);cdp.send('Page.startScreencast',{'format':'jpeg','quality':80,'maxWidth':390,'maxHeight':844});page.wait_for_timeout(350)
    touch('touchStart',x,y)
    for i in range(1,7):
     touch('touchMove',x+4*i/6,y+61*i/6);page.wait_for_timeout(75)
    assert float(page.locator('.tt-charge').evaluate('(e)=>e.value'))>.65
    assert page.evaluate('window.actions.length')==0
    page.screenshot(path=str(evidence/'carrom-pull-charged-390.png'))
    page.wait_for_timeout(450)
    touch('touchEnd');page.wait_for_function('window.snap.game.version===2')
    shot=page.evaluate('window.actions[0]')
    assert page.evaluate('window.actions.length')==1 and shot['type']=='shoot' and shot['version']==1
    assert math.isclose(shot['angle'],math.atan2(-4,61),abs_tol=.005) and .72<shot['power']<.8
    assert page.evaluate('window.snap.game.board.shot.frames.length')>10
    page.screenshot(path=str(evidence/'carrom-replay-390.png'))
    other.evaluate('window.refresh()');assert page.evaluate('window.snap.game.board.shot.frames.length')==other.evaluate('window.snap.game.board.shot.frames.length')
    results.append({'renderer':page.locator('[data-renderer]').get_attribute('data-renderer'),'authoritativeShotFrames':page.evaluate('window.snap.game.board.shot.frames.length'),'signedAim':shot['angle'],'power':shot['power']})
    if os.environ.get('VIDEO'):
     page.wait_for_timeout(1200);cdp.send('Page.stopScreencast')
     if len(stream)>12:
      with tempfile.TemporaryDirectory() as td:
       start=stream[0][0];j=0
       for i in range(max(60,math.ceil((stream[-1][0]-start)*24))+10):
        while j+1<len(stream) and stream[j+1][0]-start<=i/24:j+=1
        (pathlib.Path(td)/f'{i:04}.jpg').write_bytes(stream[j][1])
       subprocess.run(['ffmpeg','-loglevel','error','-y','-framerate','24','-i',td+'/%04d.jpg','-c:v','libx264','-pix_fmt','yuv420p','-movflags','+faststart',str(evidence/'carrom-touch-shot.mp4')],check=True)
   page.evaluate('window.offline()')
   if k=='ludo': assert not page.locator(control).is_enabled()
   else: assert not page.locator(control).is_visible()
   other.close();page.close()
  assert not errors,errors
  print(json.dumps({'passed':['2 peer turn locking','3 mobile widths per game','Ludo dice/legal piece/server move','carrom trusted touch: tap, sideways, upward, cancellation and stale-turn guards; exact signed shot and replay','disconnected controls lock'],'errors':errors,'details':results}));browser.close()
finally:cmd.terminate();cmd.wait(timeout=3)
