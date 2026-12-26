"""Export reviewed files and local synthetic runtime without user config or private databases."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import sys, json, subprocess, hashlib, io, tempfile
root=Path(__file__).resolve().parents[2]
web=root/'web-arcade'
out=Path(sys.argv[1]).resolve()
out.mkdir(exist_ok=True,parents=True)
def folder(z,base,prefix=None):
 for f in base.rglob('*'):
  if f.is_file() and not f.is_symlink() and '__pycache__' not in f.parts and f.suffix not in ('.db','.log','.pyc') and not f.name.startswith('.'):
   z.write(f, f.relative_to(root) if prefix is None else Path(prefix)/f.relative_to(base))
def archive(path):return ZipFile(path,'w',ZIP_DEFLATED,compresslevel=5)
catalog=json.loads((web/'review/catalog.json').read_text())
with archive(out/'VoiceUp-11-Packages.zip') as z:
 for item in catalog:
  buf=io.BytesIO()
  with archive(buf) as sub:folder(sub,web/'review'/item['slug'],'')
  data=buf.getvalue()
  assert len(data)<8388608
  with ZipFile(buf) as sub:assert 'index.html' in sub.namelist() and sub.testzip() is None
  item.update(sha256=hashlib.sha256(data).hexdigest(),bytes=len(data))
  z.writestr(item['slug']+'.zip',data)
 z.writestr('catalog.json',json.dumps(catalog,indent=2))
runtime=out/'VoiceUp-Local.zip'
with archive(runtime) as z:
 for path in ('review','new-games/server','cat/preview/backend/migrations','cat/preview/tools/cat-global-preview','cat/preview/tools/arcade-local-preview/node_modules/@electric-sql/pglite','cat/preview/tools/arcade-local-preview/node_modules/ws'):
  folder(z,web/path)
 for name in ('lounge.py','check-lounge.py','local.mjs'):z.write(web/'studio'/name,'web-arcade/studio/'+name)
 for path in ['ws','chess.js']:folder(z,root/'backend/node_modules'/path)
 for name in ('registry','chess','carrom','carrom-physics','ludo','cat','cat-table','uno','uno-engine','orbit','wheel','domino'):
  z.write(root/f'backend/dist/games/{name}.js',f'backend/dist/games/{name}.js')
 for path in ['backend/dist/errors.js','backend/dist/rooms/notices.js','backend/package.json','THIRD_PARTY_LICENSES.md']:z.write(root/path,path)
 for lib in ['three','cat/node_modules/pixi.js']:
  base=web/('node_modules/three' if lib=='three' else lib)
  for license in base.glob('LICENSE*'):z.write(license,'licenses/'+base.name+'-'+license.name)
 z.writestr('Start.cmd','@echo off\r\ncd /d "%~dp0web-arcade"\r\npython studio/lounge.py\r\npause\r\n')
 z.writestr('README.txt','''VoiceUp Arcade • معاينة معزولة
فك الضغط في مسار قصير ثم شغّل Start.cmd وافتح رابط 127.0.0.1 المطبوع. استخدم نافذة خاصة للاعب الثاني.
يلزم Node.js 24 وPython 3.11 أو أحدث مع aiohttp. على هذا الجهاز تم اختبار الأدوات المثبّتة.
تنتهي المعاينة بعد 30 دقيقة أو بالضغط على Ctrl+C. أعد التشغيل لبدء تجربة نظيفة.
كل الأرصدة وهمية وتُمسح عند الإغلاق. لا تربط هذه الخوادم بالإنترنت أو بحساب حقيقي.
''')
if '--test' in sys.argv:
 with tempfile.TemporaryDirectory(dir=web/'studio/out') as tmp:
  with ZipFile(runtime) as z:z.extractall(tmp)
  subprocess.run([sys.executable,'studio/check-lounge.py'],cwd=Path(tmp)/'web-arcade',check=True)
print('runtime verified' if '--test' in sys.argv else 'packed')
