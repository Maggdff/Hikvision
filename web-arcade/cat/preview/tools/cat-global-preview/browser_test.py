import json,os,time,argparse
from pathlib import Path
from playwright.sync_api import sync_playwright,expect

p=argparse.ArgumentParser(description="Two isolated synthetic players in same Cat public table")
p.add_argument('session',type=Path)
p.add_argument('evidence',type=Path)
a=p.parse_args()
a.evidence.mkdir(parents=True,exist_ok=True)
settings=json.loads(a.session.read_text())
received={uid:[] for _key,uid in settings['players']}
errors=[]
with sync_playwright() as pw:
    browser=pw.chromium.launch(executable_path=os.environ.get('ARCADE_CHROMIUM'),args=[
        '--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader'
    ])
    pages=[]
    for (key,uid),width in zip(settings['players'],[390,320]):
        c=browser.new_context(viewport={'width':width,'height':844},reduced_motion='reduce')
        page=c.new_page()
        page.on('pageerror',lambda e:errors.append(str(e)))
        def attach(ws,u=uid):
            def state(data):
                x=json.loads(data)
                if x.get('type')=='state':
                    received[u].append(x['snapshot'])
            ws.on('framereceived',state)
        page.on('websocket',attach)
        page.goto(settings['origin']+'/preview')
        page.get_by_role('button',name='دخول اللاعب التجريبي '+('أ' if uid=='sample-a' else 'ب')).click()
        page.wait_for_url('**/?game=cat')
        expect(page.locator('[data-item="1"]')).to_be_visible()
        expect(page.locator('.round-count')).to_be_visible()
        assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
        assert not page.get_by_role('button',name='جاهز',exact=True).count()
        pages.append(page)
    def wait_for(f,seconds=8):
        end=time.monotonic()+seconds
        while not f():
            assert time.monotonic()<end
            pages[0].wait_for_timeout(120)
    def screens():
        return [s[-1]['state'] for s in received.values() if s]
    wait_for(lambda:len(screens())==2 and len({s['roundId'] for s in screens()})==1 and all(s['phase']=='betting' and s['msLeft']>10000 for s in screens()),38)
    round_id=screens()[0]['roundId']
    pages[0].locator('[data-chip="50"]').click()
    pages[0].locator('[data-item="1"]').click()
    wait_for(lambda:screens()[0]['myBets'][1]==50)
    assert screens()[0]['balance']==950
    assert screens()[1]['myBets'][1]==0 and screens()[1]['balance']==1000
    received['sample-b'].clear()
    pages[1].reload()
    wait_for(lambda:len(screens())==2 and screens()[1]['roundId']==round_id)
    assert screens()[1]['myBets'][1]==0 and screens()[1]['balance']==1000
    pages[0].screenshot(path=str(a.evidence/'Cat-Global-390.png'),full_page=True)
    wait_for(lambda:all(s['phase']=='result' and s['last']['seq']==round_id for s in screens()),23)
    assert screens()[0]['last']['item']==screens()[1]['last']['item']
    winner=screens()[0]['last']['item']
    assert screens()[0]['balance']==(1200 if winner==1 else 950)
    pages[0].screenshot(path=str(a.evidence/'Cat-Global-Result-390.png'),full_page=True)
    wait_for(lambda:all(s['roundId']==round_id+1 and s['phase']=='betting' for s in screens()),12)
    assert all(sum(s['myBets'])==0 for s in screens())
    assert not errors,errors
    report={'rejoin':True,'viewers':2,'cssWidths':[390,320],'sharedWinner':winner,'automaticNextRound':True,
        'privateSelections':True,'readyButton':False,'ledger':'disposable synthetic only','consoleErrors':errors}
    (a.evidence/'cat-global-browser.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps(report))
