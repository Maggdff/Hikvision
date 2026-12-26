"""Build deterministic local release candidates; never deploy or approve. Python 3.11+ / POSIX."""
import argparse,hashlib,io,json,os,re,stat,zipfile
from contextlib import contextmanager
from html.parser import HTMLParser
from pathlib import Path

SOURCES={'wheel':'wheel','chess':'board-games','orbit':'board-games','uno':'card-games','domino':'card-games','ludo':'tabletop-games','carrom':'tabletop-games'}
ZIP_LIMIT=8*1024*1024
TREE_LIMIT=48*1024*1024
INJECT='<script type="module" src="./voiceup-arcade/boot.mjs"></script>\n'
def compact(obj):return (json.dumps(obj,sort_keys=True,ensure_ascii=False,separators=(',',':'))+'\n').encode()
@contextmanager
def opendir(parent,name):
 fd=os.open(name,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW,dir_fd=parent)
 try:yield fd
 finally:os.close(fd)
def readfile(parent,name,limit):
 with os.fdopen(os.open(name,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK,dir_fd=parent),'rb') as f:
  st=os.fstat(f.fileno())
  if not stat.S_ISREG(st.st_mode) or st.st_size>limit:raise ValueError('non-regular or oversized file: '+name)
  b=f.read(limit+1)
  if len(b)!=st.st_size:raise ValueError('file size changed: '+name)
  return b
def files(rootfd):
 out={}; lower=set();used=0
 def walk(fd,prefix=''):
  nonlocal used
  for name in sorted(os.listdir(fd)):
   if not re.fullmatch('[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}',name) or name.endswith('.'):raise ValueError('invalid filename in dist')
   key=prefix+name
   if len(key)>250 or key.casefold() in lower or key.split('/')[0].casefold()=='voiceup-arcade':raise ValueError('duplicate or reserved archive path')
   lower.add(key.casefold())
   if len(lower)>4096:raise ValueError('too many entries')
   mode=os.stat(name,dir_fd=fd,follow_symlinks=False).st_mode
   if stat.S_ISDIR(mode):
    with opendir(fd,name) as sub:walk(sub,key+'/')
   elif stat.S_ISREG(mode):
    if key.endswith('.d.ts'):continue
    if not re.fullmatch(r'.+\.(?:html|js|mjs|css|json|wasm|webp|svg|gif|png|jpe?g|woff2?|ttf|ico|txt|mp3|opus|ogg|wav|webm|glb|ktx2)',key,re.I):raise ValueError('unexpected file in distribution: '+key)
    out[key]=readfile(fd,name,TREE_LIMIT-used);used+=len(out[key])
   else:raise ValueError('non-regular entry in distribution: '+key)
 walk(rootfd)
 return out

class Scripts(HTMLParser):
 def __init__(self):super().__init__();self.scripts=[]
 def handle_starttag(self,tag,attrs):
  if tag=='base':raise ValueError('base URL override unsupported')
  if tag=='script':self.scripts.append((self.getpos(),dict(attrs)))
def inject(buf,members):
 doc=buf.decode('utf8')
 p=Scripts();p.feed(doc);p.close()
 if not p.scripts:raise ValueError('no application entry script')
 for _,attrs in p.scripts:
  src=attrs.get('src','')
  if attrs.get('type')!='module' or 'async' in attrs or not src or src.removeprefix('./') not in members or '?' in src or '#' in src:raise ValueError('non-local/async/non-module app script')
 if INJECT.strip() in doc:raise ValueError('ambiguous existing bootstrap')
 (lineno,col),_=p.scripts[0];off=sum(len(x) for x in doc.splitlines(keepends=True)[:lineno-1])+col
 return (doc[:off]+INJECT+doc[off:]).encode()
def zipbytes(items):
 buf=io.BytesIO()
 with zipfile.ZipFile(buf,'w') as z:
  for key,content in sorted(items.items()):
   zi=zipfile.ZipInfo(key,date_time=(1980,1,1,0,0,0));zi.create_system=3;zi.external_attr=(stat.S_IFREG|0o444)<<16
   z.writestr(zi,content,compress_type=zipfile.ZIP_DEFLATED,compresslevel=9)
 if buf.tell()>ZIP_LIMIT:raise ValueError('ZIP exceeds admin upload limit')
 return buf.getvalue()
def make(repo,version,names):
 if not re.fullmatch('[A-Za-z0-9][A-Za-z0-9._-]{0,63}',version):raise ValueError('invalid version')
 archives={};candidates=[];sourcecache={}
 with opendir(None,str(repo)) as r,opendir(r,'web-arcade') as arcade,opendir(arcade,'browser') as bf:
  boot={f'voiceup-arcade/{name}':readfile(bf,name,256*1024) for name in ['boot.mjs','transport.mjs']}
  for slug in sorted(names):
   folder=SOURCES[slug]
   if folder not in sourcecache:
    with opendir(arcade,folder) as g,opendir(g,'dist') as d:sourcecache[folder]=files(d)
   items=dict(sourcecache[folder])
   if 'index.html' not in items:raise ValueError(f'missing built entry: {slug}/index.html')
   items['index.html']=inject(items['index.html'],items)
   desc={'slug':slug,'version':version,'sdkVersion':1,'entryPath':'index.html'}
   items.update(boot);items['voiceup-arcade/package.json']=compact(desc)
   payload=zipbytes(items);digest=hashlib.sha256(payload).hexdigest();archives[slug+'-'+version+'.zip']=payload
   candidates.append({**desc,'sha256':digest})
 return archives,{'status':'candidates_only','artifacts':candidates,'excluded':sorted(set(SOURCES)-set(names))}
def main():
 cli=argparse.ArgumentParser(description=__doc__)
 cli.add_argument('--repo',type=Path,default=Path(__file__).resolve().parents[2])
 cli.add_argument('--version',required=True);cli.add_argument('--out',required=True,type=Path);cli.add_argument('--games',choices=sorted(SOURCES),nargs='+',default=list(SOURCES))
 a=cli.parse_args()
 if len(set(a.games))!=len(a.games):cli.error('duplicate game')
 if a.out.exists() or a.out.is_symlink():cli.error('output must not already exist')
 for name in ['browser',*set(SOURCES.values())]:
  if a.out.resolve().is_relative_to((a.repo/'web-arcade'/name).resolve()):cli.error('output must be outside application and SDK sources')
 try:
  archives,summary=make(a.repo,a.version,a.games)
  a.out.mkdir(mode=0o700)
  for name,b in archives.items():
   with (a.out/name).open('xb') as f:f.write(b)
  with (a.out/'candidates.json').open('xb') as f:f.write(compact(summary))
 except (OSError,ValueError) as exc:
  cli.exit(1,'Not complete. No release approved: '+str(exc)+'\n')
 print(f'{len(archives)} candidates; no upload, trust or deployment: {a.out}')
if __name__=='__main__':main()
