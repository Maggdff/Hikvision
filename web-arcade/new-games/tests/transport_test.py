"""Real loopback HTTP and WebSocket with two players; controlled game clock."""
import asyncio, unittest, sys, tempfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from aiohttp import web, ClientSession, CookieJar
from aiohttp.test_utils import unused_port
from server.app import create_app, RUNTIME
from server.fixture import FixtureAuthority
ROOT=Path(__file__).resolve().parents[1]

class Integration(unittest.IsolatedAsyncioTestCase):
 async def exercise(self,slug,pick):
    with tempfile.TemporaryDirectory() as tmp:
        db=Path(tmp)/"g.db";now=[1000000];port=unused_port();url=f"http://127.0.0.1:{port}";headers={"Origin":url}; auth=FixtureAuthority(slug)
        async def boot():
            app=create_app(slug=slug,authority=auth,db_path=db,static_dir=ROOT/"clients"/slug,origin=url,clock_ms=lambda:now[0],open_ms=900,reveal_ms=600,tick_interval=.015)
            runner=web.AppRunner(app,access_log=None);await runner.setup();await web.TCPSite(runner,'127.0.0.1',port).start();return runner
        async def mint(c,uid):
            form=dict(grant=auth.issue('fixture:'+uid),version=auth.version,slug=slug)
            self.assertEqual((await c.post(url+"/arcade/session",data=form,headers=headers,allow_redirects=False)).status,303)
            self.assertEqual((await c.post(url+"/arcade/session",data=form,headers=headers,allow_redirects=False)).status,401)
        async def event(ws,cond):
            async with asyncio.timeout(3):
                while True:
                    s=(await ws.receive_json())["state"]
                    if cond(s):return s
        r=await boot()
        try:
            async with ClientSession(cookie_jar=CookieJar(unsafe=True)) as a, ClientSession(cookie_jar=CookieJar(unsafe=True)) as b:
                self.assertEqual((await a.get(url+"/api/session")).status,401);await mint(a,'alpha');await mint(b,'beta')
                async with a.ws_connect(url+'/ws',origin=url) as wa,b.ws_connect(url+'/ws',origin=url) as wb:
                    x,y=await asyncio.gather(event(wa,lambda s:True),event(wb,lambda s:True))
                    self.assertEqual(x['round'],y['round']);self.assertIsNone(x['round']['outcome']);rid=x['round']['id'];balance=x['player']['balance'];amount=15 if slug=='royal-gem-wheel' else 10
                    action=dict(roundId=rid,fruit=pick,points=amount,tapId='e'*32)
                    async def send(): return await a.post(url+'/api/enter',json=action,headers=headers)
                    for _ in range(2):
                        result=await send();self.assertEqual(result.status,200);self.assertEqual((await result.json())['state']['player']['balance'],balance-amount)
                    now[0]+=901
                    x,y=await asyncio.gather(event(wa,lambda s:s['round']['phase']=='reveal'),event(wb,lambda s:s['round']['phase']=='reveal'))
                    self.assertEqual(x['round'],y['round']);self.assertEqual(y['player']['balance'],balance)
                    self.assertEqual(x['player']['balance'],balance-amount+(amount*x['round']['multipliers'][pick] if x['round']['outcome']==pick else 0))
                    self.assertEqual((await send()).status,409);settled=x['player']['balance'];self.assertEqual(len(x['player']['history']),1)
                    now[0]+=601
                    x,y=await asyncio.gather(event(wa,lambda s:s['round']['id']>rid),event(wb,lambda s:s['round']['id']>rid))
                    self.assertEqual(x['round'],y['round'])
                await r.cleanup(); now[0]+=3000;auth=FixtureAuthority(slug);r=await boot()
                self.assertEqual((await a.get(url+"/api/session")).status,401);await mint(a,'alpha')
                s=await (await a.get(url+'/api/session')).json();self.assertEqual(s['player']['balance'],settled);self.assertEqual(len(s['player']['history']),1);self.assertGreater(s['round']['id'],rid+1)
        finally:await r.cleanup()
 async def test_dragon(self):await self.exercise('golden-dragon','ruby')
 async def test_fruit(self):await self.exercise('lucky-fruit','cherry')
 async def test_wheel(self):await self.exercise('royal-gem-wheel','sapphire')
if __name__=='__main__':unittest.main()
