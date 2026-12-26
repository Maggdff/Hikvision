"""Test local built ports with a fixture server invoking the existing engines; not on-device WebView/RTC."""
from pathlib import Path
import json, os, subprocess
from playwright.sync_api import sync_playwright
here=Path(__file__).resolve().parent
server=subprocess.Popen(['node',str(here/'browser-fixture.mjs')],stdout=subprocess.PIPE,text=True)
try:
    url='http://127.0.0.1:'+server.stdout.readline().strip()
    with sync_playwright() as pw:
        opts={'headless':True,'args':['--no-sandbox','--enable-unsafe-swiftshader']}
        if os.getenv('CHROMIUM'): opts['executable_path']=os.environ['CHROMIUM']
        browser=pw.chromium.launch(**opts)
        err=[]
        def visit(k,uid,w):
            p=browser.new_page(viewport={'width':w,'height':740},is_mobile=True,has_touch=True,device_scale_factor=1)
            p.on('pageerror',lambda e: err.append(str(e)));p.goto(url+'/g/'+k+'/?viewer='+uid);p.wait_for_selector('article .cg-meta:not(:empty)')
            p.wait_for_timeout(250)
            assert p.evaluate('document.documentElement.scrollWidth===innerWidth')
            return p
        pa=visit('uno','alice',390);pb=visit('uno','bob',320);pwild=pa.locator('[data-index="0"]')
        assert pa.locator('.hand-item').count()==6 and pb.locator('.hand-item').count()==2
        assert pb.locator('.hand-item:enabled').count()==0
        pa.screenshot(path=str(here.parent/'evidence'/'uno-390.png'))
        pwild.click();pa.locator('[data-color="G"]').click();pa.wait_for_function("document.querySelectorAll('.hand-item').length===5");pb.wait_for_function("document.querySelector('.cg-turn').textContent.includes('دورك')")
        assert 'أخضر' in pb.locator('.cg-meta').inner_text()
        pb.locator('[data-index="0"]').click();pa.wait_for_function("document.querySelector('.cg-turn').textContent.includes('دورك')")
        pa.close();pb.close()
        a=visit('domino','alice',320);b=visit('domino','bob',390);w=visit('domino','watch',390)
        assert a.locator('.hand-item').count()==5 and w.locator('.hand-item').count()==0
        assert w.locator('button:enabled').count()==0
        a.screenshot(path=str(here.parent/'evidence'/'domino-320.png'))
        a.locator('[data-tile="12"]').click();a.locator('[data-side="left"]').click();b.wait_for_function("document.querySelector('.cg-turn').textContent.includes('دورك')");w.wait_for_function("document.querySelector('.cg-reader').textContent.includes('21')")
        assert a.locator('.hand-item').count()==4 and b.locator('.hand-item').count()==2
        b.reload();b.wait_for_selector('.cg-arena .cg-meta:not(:empty)');assert '21' in b.locator('.cg-reader').inner_text()
        assert not err,err
        print(json.dumps({'uno':'two identities; legal wildcard -> selected green -> opposite player confirmed legal response','domino':'two identities + spectator; orientation; refreshed projected view','widths':[320,390],'horizontal_overflow':False,'page_errors':err,'renderer':b.locator('canvas').get_attribute('data-renderer')},ensure_ascii=False))
        browser.close()
finally: server.terminate(); server.wait(timeout=3)
