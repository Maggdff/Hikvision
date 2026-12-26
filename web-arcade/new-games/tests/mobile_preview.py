"""Interactive mobile browser emulation (not physical Android). Real taps and authoritative settlement."""
import argparse, asyncio, json, sys, tempfile, time, os
from pathlib import Path
from aiohttp import web
from aiohttp.test_utils import unused_port
from playwright.async_api import async_playwright
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT))
from server.app import create_app
from server.fixture import FixtureAuthority
async def wait_state(page, predicate):
 async with asyncio.timeout(12):
    while True:
        s=await page.evaluate("async()=>(await fetch('/api/session')).json()")
        if predicate(s):return s
        await asyncio.sleep(.12)
async def run(chrome,results):
 results.mkdir(parents=True,exist_ok=True)
 async with async_playwright() as pw:
    browser=await pw.chromium.launch(executable_path=chrome,headless=True,args=['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader'])
    async def game(slug,pick,selector,ctx):
        with tempfile.TemporaryDirectory() as tmp:
            offset=[0]; url=f'http://127.0.0.1:{unused_port()}'; localclock=lambda:int(time.time()*1000)+offset[0]
            auth=FixtureAuthority(slug); app=create_app(slug=slug,authority=auth,db_path=Path(tmp)/'test.db',static_dir=ROOT.parent/'review'/slug,origin=url,clock_ms=localclock,open_ms=60000,reveal_ms=5000)
            r=web.AppRunner(app,access_log=None);await r.setup();await web.TCPSite(r,'127.0.0.1',int(url.rsplit(':',1)[1])).start()
            p=await ctx.new_page();errs=[];p.on('pageerror',lambda e:errs.append(str(e))); t=auth.issue('fixture:tester')
            try:
                await p.goto(url+'/preview-entry#'+t);await p.get_by_role('button').click();await p.wait_for_url(url+'/');assert p.url==url+'/',(p.url,await p.locator('body').inner_text(),errs)
                await p.wait_for_selector(selector+':not(:disabled)',timeout=30000)
                if slug!='golden-dragon':await p.wait_for_function("['live','ready'].includes(document.documentElement.dataset.glb)",timeout=15000)
                ready=await p.evaluate('performance.now()')
                fps=await p.evaluate('new Promise(r=>{requestAnimationFrame(t=>{let n=0;function a(v){n++;if(v-t>1500)r(n*1000/(v-t));else requestAnimationFrame(a)}requestAnimationFrame(a)})})')
                if slug=='royal-gem-wheel':await p.locator('.grid button').nth(1).click()
                async with p.expect_response(lambda res:res.url.endswith('/api/enter') and res.request.method=='POST') as resp:
                    await p.locator(selector).first.tap()
                answer=await (await resp.value).json();assert answer['ok'],answer
                s=answer['state'];rid=s['round']['id'];assert s['player']['entries'][0]['fruit']==pick
                await p.screenshot(path=str(results/(slug+str(width)+'-open.png')))
                offset[0]=s['round']['closesAt']-int(time.time()*1000)+20
                await wait_state(p, lambda x:x['round']['id']==rid and x['round']['phase']=='reveal')
                await p.wait_for_timeout(500)
                await p.screenshot(path=str(results/(slug+str(width)+'-reveal.png')))
                offset[0]+=5000
                await wait_state(p, lambda x:x['round']['id']>rid)
                await p.wait_for_function("id=>document.getElementById('round').textContent.includes(String(id+1))",arg=rid,timeout=5000)
                await p.reload();await p.wait_for_selector('body');s=await p.evaluate("async()=>(await fetch('/api/session')).json()")
                assert s['round']['id']>rid and any(h['roundId']==rid for h in s['player']['history'])
                assert not errs,errs
                return {"ready":ready,"fps":fps,"slug":slug,"tap":pick,"oldRound":rid,"nextRound":s['round']['id'],"outcome":s['history'][0]['outcome'],"width":await p.evaluate('document.documentElement.clientWidth'),"scrollWidth":await p.evaluate('document.documentElement.scrollWidth'),"pageErrors":errs}
            finally:await p.close();await r.cleanup()
    specs=[('golden-dragon','ruby','[data-treasure=ruby]'),('lucky-fruit','cherry','[data-item=cherry]'),('royal-gem-wheel','sapphire','#enter')]
    out=[]
    for width in map(int,os.environ.get('WIDTHS','390,320,480').split(',')):
     for slug,pick,selector in specs:
        if os.environ.get('GAME') and slug!=os.environ['GAME']:continue
        c=await browser.new_context(viewport={"width":width,"height":844},device_scale_factor=1,is_mobile=True,has_touch=True)
        try:
            out.append(await game(slug,pick,selector,c));print(json.dumps(out[-1]),flush=True)
            (results/(slug+str(width)+'.json')).write_text(json.dumps(out[-1]))
        except Exception as exc:
            print(slug,width,str(exc)[:230],flush=True)
        finally:await c.close()
    await browser.close()
    (results/'mobile-chromium.json').write_text(json.dumps(out,indent=2))
    assert len(out)==len(os.environ.get('WIDTHS','390,320,480').split(','))*(1 if os.environ.get('GAME') else 3)
if __name__=='__main__':
 a=argparse.ArgumentParser();a.add_argument('--chromium',required=True);a.add_argument('--out',type=Path,default=ROOT/'evidence');args=a.parse_args();asyncio.run(run(args.chromium,args.out))
