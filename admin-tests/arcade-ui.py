"""Browser UI smoke with a local fixture, no Firebase calls, real accounts or hosting."""
import argparse,functools,http.server,os,threading
from pathlib import Path
from playwright.sync_api import sync_playwright
args=argparse.ArgumentParser();args.add_argument('--screenshot');options=args.parse_args()
root=Path(__file__).resolve().parents[1]/'backend'/'public'
class Quiet(http.server.SimpleHTTPRequestHandler):
 def log_message(self,*args):pass
server=http.server.ThreadingHTTPServer(('127.0.0.1',0),functools.partial(Quiet,directory=str(root)))
threading.Thread(target=server.serve_forever,daemon=True).start()
base=f'http://127.0.0.1:{server.server_port}'
calls=[]
game={'slug':'wheel','title':'عجلة الحظ','active_version':'1.0','is_enabled':True,'is_visible':True,'sort_order':3,'legacy_finished':12,'session_users':2,'settings':{}}
releases=[{'state':'verified','version':v,'sha256':'01'*32} for v in ['2.0','1.0']]
def fixture(route):
 from urllib.parse import urlsplit
 p=urlsplit(route.request.url)
 if p.hostname=='accounts.google.com' and p.path=='/gsi/client':
  return route.fulfill(content_type='text/javascript',body="window.google={accounts:{id:{initialize(o){this.submit=o.callback},renderButton(host){const b=document.createElement('button');b.textContent='Local owner';b.onclick=()=>this.submit({credential:'synthetic'});host.append(b)}}}}")
 if p.hostname=='identitytoolkit.googleapis.com': result={'idToken':'synthetic-owner','expiresIn':900}
 elif p.path=='/api/config':result={'key':'local-test-only','googleClientId':'fixture'}
 elif p.path=='/v1/admin/session': result={'role':'owner','sections':['arcade']}
 elif p.path=='/v1/admin/arcade': result={'games':[game],'known':['wheel','ludo'],'artifactPipeline':True}
 elif p.path=='/v1/admin/arcade/wheel/releases':result={'rows':releases,'more':False}
 elif p.path=='/v1/admin/arcade/wheel/control':
  data=route.request.post_data_json
  calls.append(data)
  if data['action']=='release':game['active_version']=data['version']
  if data['action']=='enabled':game['is_enabled']=data['value']
  result={'ok':True}
 elif p.hostname=='127.0.0.1' and p.path.startswith('/admin/'):return route.continue_()
 else:return route.abort()
 route.fulfill(json=result)
try:
 with sync_playwright() as pw:
  browser=pw.chromium.launch(executable_path=os.getenv('CHROMIUM_BIN','/usr/bin/chromium'),args=['--no-sandbox'])
  phone=browser.new_context(viewport={'width':390,'height':844},device_scale_factor=2,is_mobile=True,has_touch=True)
  phone.route('**/*',fixture)
  page=phone.new_page()
  errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
  page.goto(base+'/admin/index.html')
  page.locator('#google-login button').click()
  page.locator('nav [data-key=arcade]').click()
  page.get_by_text('جولات مكتملة في النظام السابق: 12').wait_for()
  page.get_by_role('button',name='سجل الإصدارات').click()
  page.get_by_role('button',name='تعيين هذا الإصدار').click()
  page.get_by_role('button',name='تأكيد',exact=True).click()
  page.get_by_text('wheel · 2.0').wait_for()
  page.get_by_role('button',name='إيقاف',exact=True).click()
  page.get_by_role('button',name='تأكيد',exact=True).click()
  page.get_by_text('متوقفة · ظاهرة · ترتيب 3').wait_for()
  page.get_by_role('button',name='سجل الإصدارات').click();page.get_by_text('2.0 · النشط').wait_for()
  assert calls==[{'action':'release','version':'2.0','expected':'1.0'},{'action':'enabled','value':False}],calls
  assert page.locator('body').evaluate('e=>e.scrollWidth<=window.innerWidth'), 'horizontal overflow'
  assert not errors,errors
  if options.screenshot:page.screenshot(path=options.screenshot,full_page=True)
  print('PASS: 390x844 DPR2 RTL; selected verified 2.0, stopped game, re-read correct active version, no page errors/overflow. Synthetic account and API.')
  browser.close()
finally:server.shutdown()
