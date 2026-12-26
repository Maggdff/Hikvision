import os, time, json
from pathlib import Path
from playwright.sync_api import sync_playwright, expect
origin='https://127.0.0.1:48113'
art=Path(os.environ.get('ARCADE_EVIDENCE','/tmp/voiceup-stage-evidence'));art.mkdir(parents=True,exist_ok=True)
with sync_playwright() as p:
    browser=p.chromium.launch(executable_path=os.getenv('ARCADE_CHROMIUM'),
        args=['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader',
        '--no-proxy-server'])
    pages=[]; errors=[]
    for uid,width in [('preview-a',390),('preview-b',320)]:
        ctx=browser.new_context(ignore_https_errors=True,viewport={'width':width,'height':844},reduced_motion='reduce')
        page=ctx.new_page()
        page.on('pageerror',lambda ex:errors.append(str(ex)))
        page.goto(origin+'/fixture/'+uid)
        page.get_by_role('button',name='Launch synthetic player').click()
        expect(page.locator('.players li')).to_have_count(2)
        assert not page.evaluate("document.cookie.includes('voiceup_arcade')")
        assert page.url==origin+'/g/wheel/pilot-v2/index.html',page.url
        assert ctx.cookies()[0]['secure'] and ctx.cookies()[0]['httpOnly']
        expected=125 if uid=='preview-a' else 70
        assert page.evaluate("fetch('/arcade/wallet').then(r=>r.json())")=={'currency':'COIN','balance':expected}
        pages.append(page)
    for i in range(6):
        page=next(q for q in pages if q.locator('.spin').is_enabled())
        page.locator('.spin').click()
        if i in (1,3):
            pages[1].reload(wait_until='networkidle')
            expect(pages[1].locator('.players li')).to_have_count(2)
        if i<5:
            until=time.monotonic()+7
            while not any(q.locator('.spin').is_enabled() for q in pages):
                assert time.monotonic()<until
                page.wait_for_timeout(150)
        else:
            for q in pages: expect(q.locator('.state')).to_have_text('انتهت اللعبة')
        assert pages[0].locator('.players b').all_text_contents()==pages[1].locator('.players b').all_text_contents()
    assert not errors,errors
    for page,width in zip(pages,[390,320]):
        page.screenshot(path=str(art/f'wheel-https-{width}.png'),full_page=True)
    report={'completedTurns':6,'users':2,'existingCoinWalletReads':[125,70],'transport':'HTTPS one-time grant, HttpOnly cookie, real WSS',
        'reconnect':'same scores','database':'disposable PGlite','firebase':'synthetic fixture identities','physicalAndroid':False}
    (art/'wheel-https-qa.json').write_text(json.dumps(report,indent=2))
    print(json.dumps(report))
