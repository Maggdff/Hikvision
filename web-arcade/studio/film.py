"""Record actual browser animation timestamps on the synthetic cat table."""
from pathlib import Path
from playwright.sync_api import sync_playwright,expect
import time,subprocess,base64,json,os
out=Path('evidence/cat');out.mkdir(exist_ok=True,parents=True)
server=subprocess.Popen(['node','cat/preview/tools/cat-global-preview/serve.mjs'],stdout=subprocess.PIPE)
try:
 assert server.stdout.readline().startswith(b'{"origin"')
 with sync_playwright() as pw:
  browser=pw.chromium.launch(executable_path=os.environ.get('ARCADE_CHROMIUM','C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'),args=['--enable-unsafe-swiftshader','--use-angle=swiftshader'])
  p=browser.new_page(viewport={'width':390,'height':844},has_touch=True,is_mobile=True)
  p.goto('http://127.0.0.1:48128/preview')
  p.locator('button').first.tap()
  board=p.locator('.catboard')
  expect(board).to_have_attribute('data-art','ready',timeout=45000)
  for w,h in [(320,640),(480,854),(390,844)]:
   p.set_viewport_size({'width':w,'height':h})
   p.screenshot(path=out/f'cat{w}.png')
   assert p.evaluate('document.documentElement.scrollWidth<=innerWidth')
  expect(p.locator('[data-chip="1000"]')).to_be_disabled()
  expect(p.locator('[data-chip="5000"]')).to_be_disabled()
  expect(board).to_have_attribute('data-phase','result',timeout=34000)
  expect(board).to_have_attribute('data-phase','betting',timeout=15000)
  c=p.context.new_cdp_session(p)
  frames=[]
  def frame(event):
   frames.append((event['metadata']['timestamp'],event['data']))
   c.send('Page.screencastFrameAck',{'sessionId':event['sessionId']})
  c.on('Page.screencastFrame',frame)
  c.send('Page.startScreencast',{'format':'jpeg','quality':87,'maxWidth':390,'maxHeight':844})
  p.locator('[data-chip="50"]').tap()
  p.locator('[data-item="1"]').tap()
  expect(p.locator('.account-balance')).to_have_text('950',timeout=8000)
  expect(board).to_have_attribute('data-phase','result',timeout=29000)
  p.screenshot(path=out/'reveal.png')
  p.wait_for_timeout(2800)
  c.send('Page.stopScreencast')
  expect(board).to_have_attribute('data-phase','betting',timeout=13000)
  browser.close()
  print('frames',len(frames),flush=True)
  assert len(frames)>5
  enc=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','image2pipe','-r','24','-vcodec','mjpeg','-i','-','-vf','scale=390:844','-pix_fmt','yuv420p','-c:v','libx264','-preset','veryfast','-movflags','+faststart',str(out/'gameplay.mp4')],stdin=subprocess.PIPE)
  count=0
  for i,(t,data) in enumerate(frames):
   end=frames[i+1][0] if i+1<len(frames) else t+.3
   while count<round((end-frames[0][0])*24):
    enc.stdin.write(base64.b64decode(data));count+=1
  enc.stdin.close();assert enc.wait()==0
  (out/'recording.json').write_text(json.dumps({'frames':len(frames),'seconds':count/24,'balanceAfterTap':950,'nextRound':True}))
finally:server.terminate();server.wait()
