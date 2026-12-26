"""Prove each packaged page loads and subscribes before data. No real network or login."""
import argparse,json,mimetypes,os,zipfile
from pathlib import Path
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright
cli=argparse.ArgumentParser();cli.add_argument('out',type=Path);args=cli.parse_args()
group=json.loads((args.out/'candidates.json').read_bytes())['artifacts']
with sync_playwright() as pw:
 browser=pw.chromium.launch(executable_path=os.getenv('CHROMIUM_BIN','/usr/bin/chromium'),args=['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader'])
 for release in group:
  slug,v=release['slug'],release['version'];host=slug+'.games.example.test';prefix='/g/'+slug+'/'+v+'/'
  with zipfile.ZipFile(args.out/(slug+'-'+v+'.zip')) as bundle:
   ctx=browser.new_context(viewport={'width':390,'height':844});errors=[];websockets=[]
   def file_route(route):
    url=urlsplit(route.request.url); key=url.path.removeprefix(prefix)
    if url.hostname!=host or not url.path.startswith(prefix) or key not in bundle.namelist():
     errors.append('unexpected '+url.path);return route.abort()
    route.fulfill(body=bundle.read(key),content_type='application/javascript' if key.endswith(('.js','.mjs')) else mimetypes.guess_type(key)[0] or 'application/octet-stream')
   ctx.route('**/*',file_route);ctx.route_web_socket('**/*',lambda ws:websockets.append(ws.url))
   page=ctx.new_page();page.on('pageerror',lambda e:errors.append(str(e)))
   page.goto('https://'+host+prefix+release['entryPath']);page.wait_for_load_state('networkidle')
   assert websockets==['wss://'+host+'/arcade/socket'],(slug,websockets)
   assert not errors,(slug,errors)
   assert page.evaluate('!!window.voiceUpArcadeTransport'),slug
   print('PASS load and same-origin subscription:',slug)
   ctx.close()
 browser.close()
