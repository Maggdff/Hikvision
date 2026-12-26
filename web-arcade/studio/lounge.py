"""Local-only launcher for disposable games. Run from web-arcade with Python 3.11+."""
import asyncio, json, sys, os
from pathlib import Path
from aiohttp import web
from aiohttp.test_utils import unused_port
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'new-games'))
from server.app import create_app, ENGINES
from server.fixture import FixtureAuthority
titles={'chess':'الشطرنج الملكي','orbit':'مدار 4','carrom':'الكيرم','ludo':'لودو الملكية','domino':'الدومينو','uno':'تحدي الألوان','wheel':'عجلة الحظ','cat':'القط الجشع','golden-dragon':'التنين الذهبي','lucky-fruit':'الفواكه المحظوظة','royal-gem-wheel':'عجلة الجواهر الملكية'}
async def main():
    children=[];runners=[];routes={}
    async def node(script,**env):
        proc=await asyncio.create_subprocess_exec('node',script,cwd=ROOT,stdout=asyncio.subprocess.PIPE,env={**os.environ,**env})
        children.append(proc)
        line=await asyncio.wait_for(proc.stdout.readline(),40)
        if not line:raise RuntimeError(script)
        return line.decode().strip()
    async def serve(app,port):
        r=web.AppRunner(app,access_log=None);runners.append(r);await r.setup()
        await web.TCPSite(r,'127.0.0.1',port).start()
    try:
        board=await node('studio/local.mjs')
        cat=json.loads(await node('cat/preview/tools/cat-global-preview/serve.mjs',CAT_PREVIEW_PORT=str(unused_port())))['origin']
        port=unused_port();origin=f'http://127.0.0.1:{port}'
        for slug in ENGINES:
            auth=FixtureAuthority(slug);n=unused_port();url=f'http://127.0.0.1:{n}'
            app=create_app(slug=slug,authority=auth,db_path=':memory:',static_dir=ROOT/'review'/slug,origin=url)
            await serve(app,n);routes[slug]=(url,auth)
        catalog=json.loads((ROOT/'review/catalog.json').read_text())
        assert set(titles)=={d['slug'] for d in catalog}
        async def index(req):
            if req.host!=origin[7:]:raise web.HTTPForbidden()
            body="""<!doctype html><html dir=rtl lang=ar><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>VoiceUp Arcade</title>
            <style>body{background:#0e1921;color:#ffedce;font:16px/1.8 Tahoma;margin:5vh auto;padding:16px;max-width:760px}aside{color:#8fdcd4}main{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:12px}article{padding:16px;border:1px solid #38535c;background:#142935;border-radius:16px}button{background:#efc67d;color:#141e2a;font:inherit;border:none;padding:6px 14px;border-radius:15px;cursor:pointer;margin:4px}form{display:inline}</style><aside>VOICEUP · ARCADE</aside><h1>صالة الألعاب</h1><p>معاينة محلية بأرصدة وهمية. افتح اللاعب الثاني في نافذة خاصة. اختَر هويتك داخل طاولة القط.</p><main>"""
            for row in catalog:
                slug=row['slug'];body+=f'<article><b>{titles[slug]}</b><p>'
                for player,label in ([('a','دخول الطاولة')] if slug=='cat' else [('a','اللاعب 1'),('b','اللاعب 2')]):
                    body+=f'<form action="/play/{slug}/{player}" method=post target="_blank" rel=noopener><button>{label}</button></form>'
                body+='</article>'
            return web.Response(text=body+'</main></html>',content_type='text/html',headers={'Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'",'Permissions-Policy':'camera=(), microphone=()'})
        async def play(req):
            slug=req.match_info['slug'];player=req.match_info['player']
            if req.host!=origin[7:] or req.headers.get('Origin')!=origin or slug not in titles:raise web.HTTPForbidden()
            if slug in routes:
                url,auth=routes[slug];target=url+'/preview-entry#'+auth.issue('fixture:'+player)
            elif slug=='cat':target=cat+'/preview'
            else:target=board+'/g/'+slug+'/review/'+('' if player=='a' else '?b')
            raise web.HTTPSeeOther(target,headers={'Cache-Control':'no-store','Referrer-Policy':'no-referrer'})
        lobby=web.Application();lobby.router.add_get('/',index);lobby.router.add_post('/play/{slug}/{player:[ab]}',play)
        await serve(lobby,port);print(origin,flush=True)
        await asyncio.sleep(1800)
    finally:
        for r in runners:await r.cleanup()
        for c in children:
            if c.returncode is None:c.terminate()
            await c.wait()
if __name__=='__main__':
    try:asyncio.run(main())
    except KeyboardInterrupt:pass
