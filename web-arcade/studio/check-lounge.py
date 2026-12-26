"""Check every bundled client through the local lobby, without a real account."""
import asyncio,contextlib,io,json
from urllib.parse import urlsplit
from aiohttp import ClientSession, CookieJar
import lounge
async def check():
 capture=io.StringIO()
 with contextlib.redirect_stdout(capture):
  run=asyncio.create_task(lounge.main())
  try:
   async with asyncio.timeout(65):
    while not capture.getvalue():
     if run.done():await run
     await asyncio.sleep(.1)
   origin=capture.getvalue().strip()
   async with ClientSession(cookie_jar=CookieJar(unsafe=True)) as client:
    home=await client.get(origin);assert home.status==200
    html=await home.text();assert html.count('<article>')==11
    for slug in lounge.titles:
     launch=await client.post(origin+'/play/'+slug+'/a',headers={'Origin':origin},allow_redirects=False)
     assert launch.status==303,(slug,launch.status)
     target=launch.headers['Location'];url=urlsplit(target)
     assert url.hostname=='127.0.0.1'
     if slug in lounge.ENGINES:
      base='http://'+url.netloc
      data={'grant':url.fragment,'slug':slug,'version':lounge.FixtureAuthority.version}
      async def exchange():
       return await client.post(base+'/arcade/session',headers={'Origin':base},data=data,allow_redirects=False)
      assert (await exchange()).status==303
      assert (await exchange()).status==401
      assert (await client.get(base+'/api/session')).status==200
      target=base+'/'
     elif slug=='cat':
      assert (await client.get(target)).status==200
      target='http://'+url.netloc+'/'
     page=await client.get(target)
     assert page.status==200 and 'script' in await page.text(),slug
     assert 'microphone=()' in page.headers['Permissions-Policy']
     print(slug,'ok',file=__import__('sys').stderr)
  finally:
   run.cancel()
   with contextlib.suppress(asyncio.CancelledError):await run
asyncio.run(check())
