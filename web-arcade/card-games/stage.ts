import type {Card,DominoView,UnoView} from './model';
export const inks:Record<string,string>={R:'#c43946',Y:'#d69d28',G:'#247e58',B:'#2b69a9',W:'#25262a'};
export const symbols:Record<string,string>={S:'⊘',R:'⇄',D:'+2',F:'+4',W:'✦'};
const W=720,H=340;
function round(c:CanvasRenderingContext2D,x:number,y:number,w:number,h:number,r:number,fill:string|CanvasGradient,stroke?:string){c.beginPath();c.roundRect(x,y,w,h,r);c.fillStyle=fill;c.fill();if(stroke){c.strokeStyle=stroke;c.lineWidth=2;c.stroke()}}
function text(c:CanvasRenderingContext2D,t:string,x:number,y:number,size:number,color:string,weight='700'){c.fillStyle=color;c.font=weight+' '+size+'px system-ui,sans-serif';c.textAlign='center';c.textBaseline='middle';c.fillText(t,x,y)}
const foil=new Image()
if(document.documentElement.dataset.table==='uno')foil.src='./sky.webp'
function drawCard(c:CanvasRenderingContext2D,v:Card|null,w=100){
 const h=w*1.46,ink=v?inks[v.c]!:'#20223a'
 c.save();c.shadowColor='#08021bbb';c.shadowBlur=8;c.shadowOffsetY=6
 round(c,-w/2,-h/2,w,h,12,'#ffd985');c.shadowColor='transparent'
 round(c,-w/2+3,-h/2+3,w-6,h-6,10,ink)
 if(foil.naturalWidth){c.globalAlpha=v?.34:1;c.drawImage(foil,-w/2+5,-h/2+5,w-10,h-10);c.globalAlpha=1}
 if(v){
  const s=symbols[v.v]??v.v
  c.shadowColor='#0b092b';c.shadowBlur=5;c.shadowOffsetY=2
  if(v.c==='W')for(let j=0;j<4;j++){c.fillStyle=inks[['R','B','Y','G'][j]!]!;c.beginPath();c.moveTo(0,0);c.arc(0,0,w*.36,j*Math.PI/2,(j+1)*Math.PI/2);c.fill()}
  text(c,s,0,1,w*.48,'white','900');text(c,s,-w*.32,-h*.34,w*.18,'white')
  c.rotate(Math.PI);text(c,s,-w*.32,-h*.34,w*.18,'white')
 }
 c.restore()
}
const pips=[[],[4],[0,8],[0,4,8],[0,2,6,8],[0,2,4,6,8],[0,2,3,5,6,8]];
function drawTile(c:CanvasRenderingContext2D,t:string,x:number,y:number,w:number){const h=w*.52;const blank=(window as Window & {dominoBlank?:HTMLCanvasElement}).dominoBlank;if(blank)c.drawImage(blank,x-1,y-1,w+2,h+3);else{const gr=c.createLinearGradient(0,y,0,y+h);gr.addColorStop(0,'#fff9e6');gr.addColorStop(1,'#dbc59e');round(c,x,y+3,w,h,4,'#836e50');round(c,x,y,w,h,4,gr);}c.strokeStyle='#a08d70';c.lineWidth=1;c.beginPath();c.moveTo(x+w/2,y+h*.15);c.lineTo(x+w/2,y+h*.85);c.stroke();Array.from(t).forEach((d,j)=>{for(const n of pips[Number(d)]!){c.fillStyle='#273731';c.beginPath();c.arc(x+w*(.125+j*.5)+n%3*w*.12,y+h*.23+Math.floor(n/3)*h*.265,Math.max(1.2,w*.035),0,2*Math.PI);c.fill()}})}
type Board=UnoView|DominoView;
export function stage(root:HTMLElement){
  const sheet=document.createElement('canvas');sheet.width=W*1.5;sheet.height=H*1.5;sheet.setAttribute('aria-hidden','true');sheet.dataset.renderer='canvas';const c=sheet.getContext('2d')!;root.replaceChildren(sheet);
  let removed=false,refresh:(()=>void)|undefined,dispose:(()=>void)|undefined;
  let previous='';
  void (async()=>{try{const {Application,Sprite,Texture}=await import('pixi.js');if(removed)return;
    const app=new Application();try{await app.init({width:W,height:H,resolution:1,backgroundAlpha:0,preference:'webgl',antialias:false,autoStart:false,sharedTicker:false});}catch{if(app.renderer)app.destroy({removeView:true});return}
    if(removed){app.destroy({removeView:true});return}
    const tex=Texture.from(sheet),s=new Sprite(tex);s.width=W;s.height=H;app.stage.addChild(s);app.canvas.dataset.renderer='pixi';app.canvas.setAttribute('aria-hidden','true');root.replaceChildren(app.canvas);
    refresh=()=>{tex.source.update();app.render()};dispose=()=>{app.destroy({removeView:true},{children:true,texture:true,textureSource:true})};refresh()
  }catch{/* The same board already renders on Canvas when GPU paths are unavailable. */}})();
  return {paint(b:Board|null){
    const key=JSON.stringify(b?(b.kind==='uno'?['u',b.top,b.deckCount,b.dir,b.color]:['d',b.chain]):null);
    if(previous===key)return;previous=key;c.setTransform(1.5,0,0,1.5,0,0);c.clearRect(0,0,W,H);
    c.save();c.globalAlpha=.42;c.strokeStyle='#c4bb84';c.lineWidth=1.5;c.setLineDash([5,10]);c.beginPath();c.roundRect(20,20,W-40,H-40,36);c.stroke();c.restore();
    if(b?.kind==='uno'){
      c.save();c.translate(W*.64,H*.54);c.rotate(.11);for(let i=0;i<4;i++){c.save();c.translate(i*1.5,-i*2);drawCard(c,null);c.restore()}c.restore();
      c.save();c.translate(W*.39,H*.49);c.rotate(-.12);drawCard(c,b.top,123);c.restore();
    } else if(b?.kind==='domino'&&b.chain.length){
      const n=b.chain.length,cols=Math.min(7,n),rows=Math.ceil(n/cols),width=Math.min(95,(W-92)/cols-5);
      b.chain.forEach((tile,i)=>{let row=Math.floor(i/cols),j=i%cols;const backwards=row%2===1;
        const x=(W-cols*(width+5))/2+(backwards?cols-1-j:j)*(width+5);
        const y=(H-rows*(width*.52+9))/2+row*(width*.52+9);
        drawTile(c,backwards?tile.charAt(1)+tile.charAt(0):tile,x,y,width);});
    }else if(b){text(c,'◇',W/2,H/2,62,'#d1ca8d77')}
    refresh?.()
  },destroy(){removed=true;dispose?.();root.replaceChildren()}}
}
