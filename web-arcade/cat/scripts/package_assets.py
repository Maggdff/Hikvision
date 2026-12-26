"""Bundle the *existing* individually approved/cut artwork. No drawing or illustration generation."""
from pathlib import Path
import json,math,shutil
from PIL import Image
HERE=Path(__file__).resolve().parents[1]; art=HERE.parent/'art'; out=HERE/'public/assets/scene'; out.mkdir(parents=True,exist_ok=True)
def r(p):return json.loads(p.read_text())
mf=dict(pages=[],sprites={},groups={})
imgs={}
for g,metakey,filename in [('farm','layers','layers.json'),('wheel','files','manifest.json'),('cat','layers','rig.json'),('food','items','manifest.json'),('ui','assets','manifest.json')]:
 d=r(art/g/filename); raw=d[metakey]; records=[dict(v,id=k) for k,v in raw.items()] if isinstance(raw,dict) else raw
 if g=='cat' and 'head-idle' in d.get('variants',{}):records=list(records)+[d['variants']['head-idle']]
 group=mf['groups'][g]=[]
 for f in records:
  k=f['id']
  if k=='result-panel':
   shutil.copyfile(art/g/'result-panel.webp',out.parent/'panel.webp');continue
  img=Image.open(art/g/f.get('png',k+'.png')).convert('RGBA');imgs[g+'/'+k]=img
  bb=f.get('bbox',f.get('bounds',f.get('register')))
  if not bb:bb=(f['x'],f['y'],f.get('width',f.get('w')),f.get('height',f.get('h')))
  l=dict(id=k,x=bb[0],y=bb[1],w=bb[2],h=bb[3])
  if g=='farm':
   if k.startswith('clouds-'):l['motion']='cloud'
   if k=='water-reflection':l['motion']='reflection'
   if k=='windmill-blades':
    l['pivot']=[f['pivotSource'][0]*576,f['pivotSource'][1]*1024];l['motion']='windmill'
  if g=='food' and 'anchor' in f:l['anchor']=f['anchor']
  if g=='cat':
   l['pivot']=f['pivot'];l['parent']=f['parent']
   if k.startswith('ear-'):l['motion']='ear'
   if k in ('tail','arm-wave'):l['motion']='tail' if k=='tail' else 'paw'
  group.append(l)
 if g=='farm':
  # Render narrow top/bottom strips from native layers only; these gently extend the stage on tall phones.
  composite=Image.new('RGBA',(576,1024));
  for fd in records:composite.alpha_composite(imgs['farm/'+fd['id']],dest=tuple(fd['bounds'][:2]))
  for name,box in [('farm-sky-edge',(0,0,576,1)),('farm-grass-edge',(0,1023,576,1024))]:composite.crop(box).convert('RGB').save(out.parent/(name+'.webp'),lossless=True)
 if g=='wheel':
  mf['wheelPlateCenter']=[d['plateCenters'][0][a] for a in ('x','y')]
  # Existing wheel highlights and textures are retained. A dozen registered movable originals animate at the hub.
  mf['bulbs']=[[round(d['pivot']['x']+129.8*math.sin(j*math.pi/16),2),round(d['pivot']['y']-129.8*math.cos(j*math.pi/16),2)] for j in range(0,32,4)]
# Native resolution; keep clear gutters for linear texture sampling; alpha stays unpremultiplied in WebP.
for required in ['ui/wood-stage','ui/salad-plaque','ui/pizza-plaque','wheel/plate-front','wheel/stand-front','cat/head-idle','ui/timer-medallion','ui/token-rim']:
 if required not in imgs: raise ValueError('Missing completed separated source before packing: '+required)
S=2048;pad=3;pages=[]
for name,I in sorted(imgs.items(),key=lambda e:-e[1].height):
 W,H=I.size;w=W+pad*2;h=H+pad*2
 if max(w,h)>S:raise ValueError(name)
 choice=None
 for n,p in enumerate(pages):
  for ri,(x,y,rw,rh) in enumerate(p['free']):
   if w<=rw and h<=rh:
    score=(min(rw-w,rh-h),max(rw-w,rh-h),n,ri)
    if choice is None or score<choice:choice=score
 if choice is None:
  pages.append({'im':Image.new('RGBA',(S,S)),'free':[(0,0,S,S)],'mx':0,'my':0});n=len(pages)-1;ri=0
 else:_,_,n,ri=choice
 p=pages[n];x,y,rw,rh=p['free'].pop(ri);p['free'].extend([(x+w,y,rw-w,h),(x,y+h,rw,rh-h)])
 p['im'].paste(I,(x+pad,y+pad));mf['sprites'][name]=[n,x+pad,y+pad,W,H];p['mx']=max(p['mx'],x+w);p['my']=max(p['my'],y+h)
for n,p in enumerate(pages):
 name='atlas-%02d.webp'%n;p['im'].crop((0,0,p['mx'],p['my'])).save(out/name,quality=94,method=4,alpha_quality=100,exact=True);mf['pages'].append(name)
(out/'manifest.json').write_text(json.dumps(mf,separators=(',',':'),ensure_ascii=False))
print(f"Packed {len(imgs)} verified transparent/opaque game textures in {len(pages)} native resolution pages of {[(p['mx'],p['my']) for p in pages]}")
