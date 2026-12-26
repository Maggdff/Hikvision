import argparse,json,os,pathlib,time
from playwright.sync_api import sync_playwright,expect
parser=argparse.ArgumentParser(description='Verify two simulated users on the loopback-only Wheel preview.')
parser.add_argument('session_file',type=pathlib.Path)
parser.add_argument('output_directory',type=pathlib.Path)
args=parser.parse_args()
settings=json.loads(args.session_file.read_text())
testart=args.output_directory; testart.mkdir(exist_ok=True,parents=True)
orig=settings['origin']
browser_executable=os.getenv('ARCADE_CHROMIUM')
def scores(page): return page.locator('.players b').all_text_contents()
with sync_playwright() as p:
    browser=p.chromium.launch(executable_path=browser_executable,headless=True,args=['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader'])
    pages=[]; stream={}; errors=[]
    for width,(key,uid) in zip((390,320),settings['players']):
        ctx=browser.new_context(viewport={'width':width,'height':844})
        ctx.add_cookies([{'name':'preview','value':key,'url':orig}])
        page=ctx.new_page()
        page.on('pageerror', lambda exc: errors.append(str(exc)))
        stream[uid]=[]
        def record_socket(sock,u=uid):
            def frame(data):
                x=json.loads(data)
                if x.get('type')=='snapshot': stream[u].append(x['payload'])
            sock.on('framereceived',frame)
        page.on('websocket',record_socket)
        page.goto(orig,wait_until='networkidle')
        expect(page.locator('.players li')).to_have_count(2)
        expect(page.locator('canvas')).to_have_count(1)
        assert page.evaluate('document.documentElement.scrollWidth <= innerWidth')
        pages.append(page)
    for i in range(1,7):
        page=next(x for x in pages if x.locator('.spin').is_enabled())
        page.locator('.spin').click()
        expect(page.locator('.spin')).to_be_disabled()
        limit=time.monotonic()+8
        while not all(s and s[-1]['game']['board']['last'] and s[-1]['game']['board']['last']['seq']==i for s in stream.values()):
            assert time.monotonic()<limit, (i,{u:len(s) for u,s in stream.items()})
            page.wait_for_timeout(60)
        ss=[x[-1] for x in stream.values()]
        assert ss[0]['game']['board']==ss[1]['game']['board']
        assert ss[0]['game']['version']==ss[1]['game']['version']==i+1
        assert scores(pages[0])==scores(pages[1])
        if i==1:
            page.wait_for_timeout(3900)
            pages[0].screenshot(path=str(testart/'wheel-390-after-spin.png'),full_page=True)
        if i==3:
            p2=pages[1]; p2.reload(wait_until='networkidle')
            expect(p2.locator('.players li')).to_have_count(2)
            assert scores(pages[0])==scores(p2)
        if i<6:
            limit=time.monotonic()+8
            while not any(x.locator('.spin').is_enabled() for x in pages):
                assert time.monotonic()<limit
                page.wait_for_timeout(100)
    for width,page in zip((390,320),pages):
        expect(page.locator('.state')).to_have_text('انتهت اللعبة')
        page.screenshot(path=str(testart/f'wheel-{width}-final.png'),full_page=True)
    assert not errors,errors
    renderers=[page.locator('canvas').get_attribute('data-renderer') for page in pages]
    report={'spins':6,'clients':2,'widths':[390,320],'reconnect':'same seq and scores','result':'identical server board','renderers':renderers,'consoleErrors':errors}
    print(json.dumps(report))
    (testart/'wheel-qa.json').write_text(json.dumps(report,indent=2)+'\n')
