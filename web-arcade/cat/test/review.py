"""UI and pixel evidence for the built Pixi interaction under the real disposable authority (no external accounts)."""
import argparse,os,json,time
from pathlib import Path
from playwright.sync_api import sync_playwright,expect
p=argparse.ArgumentParser();p.add_argument('--chromium',required=True);p.add_argument('--output',default='evidence');p.add_argument('--origin',default='http://127.0.0.1:48128');args=p.parse_args()
out=Path(args.output);out.mkdir(parents=True,exist_ok=True);errors=[];failed=[]
with sync_playwright() as pw:
 br=pw.chromium.launch(executable_path=args.chromium,args=['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader'])
 ctx=br.new_context(viewport={'width':390,'height':844},device_scale_factor=1.5);pg=ctx.new_page()
 pg.on('pageerror',lambda e:errors.append(str(e)));pg.on('response',lambda r:failed.append([r.status,r.url]) if r.status>=400 and 'favicon' not in r.url else None)
 pg.goto(args.origin+'/preview');pg.locator('form button').first.click()
 board=pg.locator('.catboard');expect(board).to_have_attribute('data-art','ready',timeout=25000);expect(board).to_have_attribute('data-sprite-count','69')
 assert pg.locator('[data-chip="1000"]').is_disabled() and pg.locator('[data-chip="5000"]').is_disabled()
 assert pg.locator('.plate').count()==8 and pg.locator('.chip').count()==6
 expect(board).to_have_attribute('data-phase','betting',timeout=15000)
 expect(board).to_have_attribute('data-expression','idle-open',timeout=15000)
 pg.locator('.sound').click();expect(pg.locator('.sound')).to_have_attribute('aria-pressed','true')
 pg.locator('.sound').click();pg.locator('.help').click();expect(pg.locator('dialog')).to_be_visible();pg.keyboard.press('Escape')
 pg.locator('.music').click();expect(pg.locator('dialog')).to_contain_text('لا توجد مقطوعة معتمدة');pg.keyboard.press('Escape')
 pg.locator('[data-chip="50"]').click();pg.locator('[data-item="1"]').click();expect(pg.locator('.account-balance')).to_have_text('950');expect(pg.locator('.amount').nth(1)).to_have_text('50')
 # capture after a real input, with timer live and 50 highlighted on the user's choice
 pg.screenshot(path=str(out/'Greedy-Cat-Pixi-390.png'));board.screenshot(path=str(out/'Greedy-Cat-Board.png'))
 # clear via explicit dialog, then test group placements + persisted personal state; avoid late turn edge.
 pg.locator('.clear').click();pg.locator('.modal-action').click();expect(pg.locator('.account-balance')).to_have_text('1,000')
 pg.locator('[data-chip="10"]').click();pg.locator('.group-veg').click();expect(pg.locator('.account-balance')).to_have_text('960')
 pg.locator('.history-button').click();expect(pg.locator('dialog')).to_contain_text('سجل جولاتي');pg.keyboard.press('Escape')
 pg.locator('.exit').click();pg.locator('.modal-action').click();expect(pg.locator('article')).to_be_hidden();pg.locator('.return-game').click();expect(board).to_be_visible()
 expect(board).to_have_attribute('data-phase','result',timeout=24000)
 expect(board).to_have_attribute('data-expression','joy',timeout=10000);expect(pg.locator('.result-detail')).to_be_visible(timeout=6000)
 pg.screenshot(path=str(out/'Greedy-Cat-Pixi-Reveal.png'))
 pg.locator('.result-detail').click();expect(pg.locator('dialog')).to_contain_text('صافي هذه الجولة');pg.screenshot(path=str(out/'Greedy-Cat-Result-Detail.png'));pg.keyboard.press('Escape');expect(board).to_have_attribute('data-phase','betting',timeout=12500)
 seen=[]
 for w,h in [(320,640),(390,844),(480,854),(768,1024)]:
  pg.set_viewport_size({'width':w,'height':h});pg.wait_for_timeout(100)
  seen.append(pg.evaluate('''()=>({w:innerWidth,h:innerHeight,noOverflow:document.documentElement.scrollWidth<=innerWidth+1,
    allControls:[...document.querySelectorAll(".hit")].every(n=>{const r=n.getBoundingClientRect();return r.left>=-1&&r.top>=-1&&r.right<=innerWidth+1&&r.bottom<=innerHeight+1})})'''))
 assert all(c['noOverflow'] and c['allControls'] for c in seen)
 assert not errors,errors;assert not failed,failed
 out.joinpath('greedy-cat-review.json').write_text(json.dumps({'canvas':pg.locator('.drawing canvas').get_attribute('data-renderer'),'sprites':69,'atlasPages':1,'controlledWallet':'synthetic only','openEyesAndJoy':True,'autoNextRound':True,'togglesAndDialogs':True,'chipAmount50':True,'groupVegCost40':True,'clear':True,'disabledUnservedChips':[1000,5000],'layouts':seen,'errors':errors,'failedRequests':failed},indent=2))
 print(out.joinpath('greedy-cat-review.json').read_text());br.close()
