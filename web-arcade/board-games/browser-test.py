"""Two browser contexts; original server engines with synthetic identities; no production facilities."""
import os,subprocess,pathlib
from playwright.sync_api import sync_playwright,expect
here=pathlib.Path(__file__).resolve().parent
server=subprocess.Popen(['node','engine-fixture.mjs'],cwd=here,stdout=subprocess.PIPE,text=True)
try:
 root=server.stdout.readline().strip()
 assert root.startswith('http://127.0.0.1:')
 out=here/'evidence';out.mkdir(exist_ok=True)
 with sync_playwright() as p:
  chrome=p.chromium.launch(executable_path=os.getenv('ARCADE_CHROMIUM'),headless=True,args=['--no-sandbox','--disable-dev-shm-usage'])
  contexts=[chrome.new_context(viewport={'width':w,'height':844},reduced_motion='reduce') for w in (390,320)]
  pages=[c.new_page() for c in contexts];errors=[];failed=[]
  for page in pages:
   page.on('pageerror',lambda e:errors.append(str(e)));page.on('requestfailed',lambda r:failed.append(r.url))
  def go(kind):
   for pg,u in zip(pages,['Alice','Bob']):
    pg.goto(root+'/index.html?kind='+kind+'&viewer='+u,wait_until='domcontentloaded')
    expect(pg.locator('.vu-grid button').first).to_be_visible()
    assert pg.evaluate('document.documentElement.scrollWidth<=innerWidth')
  a,b=pages;go('chess')
  assert a.locator('[data-square]').first.get_attribute('data-square')=='a8'
  assert b.locator('[data-square]').first.get_attribute('data-square')=='h1'
  expect(b.locator('[data-square=e7]')).to_be_disabled()
  a.locator('[data-square=e2]').click();a.locator('[data-square=e4]').click()
  expect(b.locator('[data-square=e4] img')).to_have_attribute('src',__import__('re').compile(r'wp.svg$'))
  b.locator('[data-square=e7]').click();b.locator('[data-square=e5]').click()
  expect(a.locator('[data-square=e5] img')).to_have_attribute('src',__import__('re').compile(r'bp.svg$'))
  a.screenshot(path=str(out/'chess-390.png'));b.screenshot(path=str(out/'chess-320.png'))
  a.get_by_role('button',name='عرض التعادل').click();b.get_by_role('button',name='قبول التعادل').click()
  for pg in pages:expect(pg.locator('.vu-meta')).to_contain_text('تعادل بالاتفاق')
  go('orbit');b.locator('[data-column="0"]').click();expect(a.locator('[data-cell="0"] .rose')).to_have_count(1)
  a.locator('[data-column="1"]').click();b.get_by_role('button',name='سحب من الأسفل').click();b.locator('[data-column="0"]').click()
  expect(a.locator('[data-cell="0"] .vu-jewel')).to_have_count(0)
  for col in (2,3,4):
   a.locator(f'[data-column="{col}"]').click()
   if col!=4:b.locator('[data-column="6"]').click()
  for pg in pages:expect(pg.locator('.vu-slot.win')).to_have_count(4);expect(pg.locator('.vu-meta')).to_contain_text('اكتمل خط')
  a.screenshot(path=str(out/'orbit-390.png'));b.screenshot(path=str(out/'orbit-320.png'))
  b.reload();expect(b.locator('.vu-slot.win')).to_have_count(4)
  assert not errors,errors
  print('PASS: 2 game engines, 2 isolated browser contexts, 390/320 CSS px. Chess move/draw, Orbit drop/pull/win/reload. Page errors: 0')
  chrome.close()
finally: server.terminate();server.wait()
