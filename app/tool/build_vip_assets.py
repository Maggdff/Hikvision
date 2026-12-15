"""Build true zlib/Protobuf SVGA 2.0 files, PNG fallbacks and animated GIF QA.
Uses shared transparent sprites, not frame-by-frame PNG duplication.
Run from repository root: python app/tool/build_vip_assets.py
"""
import hashlib, io, json, math, struct, zlib
from pathlib import Path
import cairosvg
from PIL import Image, ImageDraw, ImageFilter

ROOT=Path(__file__).resolve().parents[2]
SIZE=512
FPS=24
FRAMES=72

def vi(v):
    out=bytearray()
    while v>127:
        out.append((v&127)|128);v>>=7
    out.append(v)
    return bytes(out)
def integer(f,v):return vi(f<<3)+vi(v)
def blob(f,v):
    if isinstance(v,str):v=v.encode()
    return vi((f<<3)|2)+vi(len(v))+v
def fp(f,v):return vi((f<<3)|5)+struct.pack('<f',v)
def png(im):
    b=io.BytesIO();im.save(b,format='PNG',optimize=True);return b.getvalue()
def read_fields(data):
    def var(pos):
        val=shift=0
        while True:
            byte=data[pos];pos+=1;val|=(byte&127)<<shift
            if byte<128:return val,pos
            shift+=7
            if shift>63:raise ValueError('varint overflow')
    i=0
    while i<len(data):
        tag,i=var(i);f,w=tag>>3,tag&7
        if w==0:v,i=var(i)
        elif w==2:
            n,i=var(i);v=data[i:i+n];i+=n
            if len(v)!=n:raise ValueError('truncated field')
        elif w==5:v=struct.unpack_from('<f',data,i)[0];i+=4
        else:raise ValueError('unsupported wire')
        yield f,v

def frame(x,y,w,h,alpha):
    layout=b''.join(fp(i,v) for i,v in enumerate((0,0,w,h),1))
    tr=b''.join(fp(i,v) for i,v in enumerate((1,0,0,1,x,y),1))
    return blob(2,fp(1,alpha)+blob(2,layout)+blob(3,tr))
def sprite(key, states):return blob(4,blob(1,key)+b''.join(frame(*s) for s in states))
def sparkle():
    im=Image.new('RGBA',(64,64));d=ImageDraw.Draw(im)
    d.ellipse((19,19,45,45), fill=(255,222,151,210))
    im=im.filter(ImageFilter.GaussianBlur(7));d=ImageDraw.Draw(im)
    d.polygon([(32,2),(36,28),(62,32),(36,36),(32,62),(28,36),(2,32),(28,28)],fill=(255,248,222,230))
    d.ellipse((29,29,35,35),fill=(255,255,255,255))
    return im

def validate(data,level):
    fields=list(read_fields(zlib.decompress(data)))
    assert dict(fields)[1]==b'2.0'
    assert dict(read_fields(dict(fields)[2]))=={1:512.0,2:512.0,3:FPS,4:FRAMES}
    images={}
    for k,v in fields:
        if k==3:
            e=dict(read_fields(v));im=Image.open(io.BytesIO(e[2]));im.verify();images[e[1]]=e[2]
        if k==4:
            s=list(read_fields(v));assert sum(k==2 for k,_ in s)==FRAMES
            for k,f in s:
                if k==2:
                    a=dict(read_fields(f));assert 0<=a[1]<=1
    for k,v in fields:
        if k==4:assert dict(read_fields(v))[1] in images
    assert len(images)==2
    base=Image.open(io.BytesIO(images[b'frame'])).convert('RGBA')
    assert base.size==(512,512) and base.getpixel((256,256))[3]==0
    assert len(data)<600000,(level,len(data))
    return base

def build(level):
    name=f'vip{level:02d}'
    src=ROOT/'art-source'/'vip'/f'{name}.svg'
    out=ROOT/'remote-assets'/'frames'/'generated-v1'
    previews=ROOT/'asset-previews'/'vip'
    out.mkdir(parents=True,exist_ok=True);previews.mkdir(parents=True,exist_ok=True)
    base=Image.open(io.BytesIO(cairosvg.svg2png(url=str(src),output_width=SIZE,output_height=SIZE))).convert('RGBA')
    star=sparkle()
    images={'frame':png(base),'spark':png(star)}
    params=fp(1,SIZE)+fp(2,SIZE)+integer(3,FPS)+integer(4,FRAMES)
    raw=blob(1,'2.0')+blob(2,params)
    raw+=b''.join(blob(3,blob(1,k)+blob(2,v)) for k,v in images.items())
    raw+=sprite('frame',[(0,0,SIZE,SIZE,1)]*FRAMES)
    tracks=[]
    count=3+level//2
    for j in range(count):
        states=[]
        for t in range(FRAMES):
            a=2*math.pi*(t/FRAMES+j/count)
            r=190+5*math.sin(2*a)
            opacity=.12+.78*(.5+.5*math.cos(3*a+j))**3
            side=18+2*(level//3)+8*(.5+.5*math.sin(2*a+j))
            states.append((256+r*math.cos(a)-side/2,256+r*math.sin(a)-side/2,side,side,opacity))
        tracks.append(states)
        raw+=sprite('spark',states)
    data=zlib.compress(raw,9)
    validate(data,level)
    (out/f'{name}.svga').write_bytes(data)
    (out/f'{name}.png').write_bytes(images['frame'])
    gifs=[]
    for i in range(0,FRAMES,2):
        im=base.copy()
        for states in tracks:
            x,y,w,h,alpha=states[i]
            st=star.resize((round(w),round(h)),Image.Resampling.LANCZOS)
            st.putalpha(st.getchannel('A').point(lambda a:round(a*alpha)))
            im.alpha_composite(st,(round(x),round(y)))
        # QA background is deliberately visible; shipped PNG and SVGA retain transparency.
        bg=Image.new('RGBA',im.size,(24,29,42,255));bg.alpha_composite(im)
        gifs.append(bg.resize((256,256),Image.Resampling.LANCZOS).convert('RGB'))
    gifs[0].save(previews/f'{name}.gif',save_all=True,append_images=gifs[1:],duration=round(2000/FPS),loop=0,optimize=True)
    return {'level':level,'source':str(src.relative_to(ROOT)),'framePath':f'frames/generated-v1/{name}.svga','pngPath':f'frames/generated-v1/{name}.png','preview':str((previews/f'{name}.gif').relative_to(ROOT)),'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'fps':FPS,'frames':FRAMES,'status':'format-validated; app playback and visual acceptance pending'}

if __name__=='__main__':
    rows=[build(i) for i in range(1,13)]
    p=ROOT/'asset-previews'/'vip'/'manifest.json'
    p.write_text(json.dumps(rows,indent=2)+'\n')
    print(json.dumps(rows,indent=2))
