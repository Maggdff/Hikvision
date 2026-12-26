from pathlib import Path
import json,subprocess,os
from playwright.sync_api import sync_playwright, expect
root=Path('evidence/cat')
server=subprocess.Popen(['node','cat/preview/tools/cat-global-preview/serve.mjs'],stdout=subprocess.PIPE)
try:
 url=json.loads(server.stdout.readline())['origin']
 with sync_playwright() as pw:
  browser=pw.chromium.launch(executable_path=os.environ.get('ARCADE_CHROMIUM','C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'),args=['--enable-unsafe-swiftshader','--use-angle=swiftshader'])
  results=[]
  for width in (320,390,480):
   p=browser.new_page(viewport={'width':width,'height':640 if width==320 else 844},is_mobile=True,has_touch=True)
   errors=[];p.on('pageerror',lambda e:errors.append(str(e)))
   states=[]
   def receive(raw):
    data=json.loads(raw)
    if data['type']=='state':states.append(data['snapshot']['state'])
   p.on('websocket',lambda ws:ws.on('framereceived',receive))
   p.goto(url+'/preview');p.locator('button').first.tap()
   board=p.locator('.catboard')
   expect(board).to_have_attribute('data-art','ready',timeout=45000)
   ready=p.evaluate('performance.now()')
   expect(p.locator('[data-chip="1000"]')).to_be_hidden()
   expect(p.locator('[data-chip="5000"]')).to_be_hidden()
   for attempt in range(150):
    if states and states[-1]['phase']=='betting' and states[-1]['msLeft']>12500:break
    p.wait_for_timeout(250)
   else:raise TimeoutError('betting')
   old=states[-1]['balance'];before=states[-1]['myBets'][1]
   p.screenshot(path=root/f'cat{width}.png')
   p.locator('[data-chip="50"]').tap();p.locator('[data-item="1"]').tap()
   expect(p.locator('.account-balance')).to_have_text(format(old-50,','),timeout=6000)
   assert states[-1]['myBets'][1]==before+50,states[-1]
   fps=p.evaluate('new Promise(r=>requestAnimationFrame(a=>{let n=0;requestAnimationFrame(function tick(b){n++;if(b-a>=1500)r(1000*n/(b-a));else requestAnimationFrame(tick)})}))')
   p.screenshot(path=root/f'cat{width}-after.png')
   assert not errors,errors
   results.append(dict(width=width,ready=ready,fps=fps,before=old,after=old-50))
   print(results[-1],flush=True);(root/'touch.json').write_text(json.dumps(results));p.close()
  browser.close()
finally:server.terminate();server.wait()
