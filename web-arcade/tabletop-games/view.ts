import './style.css';
import {boardArt} from './carrom-art';
import {mountDiscs,type Disc} from './discs';
import {canAct,carromPull,makeIntent,mayReplay,piecePos,rotateView,sampleShot,type Kind,type Snapshot,type Transport} from './model';
const palette=['red','green','yellow','blue'];
const colorName=['أحمر','أخضر','أصفر','أزرق'];
const asset=(name:string)=>new URL('art/'+name,document.baseURI).href;
const node=<K extends keyof HTMLElementTagNameMap>(tag:K,cn:string,text?:string)=>{const n=document.createElement(tag);n.className=cn;if(text!==undefined)n.textContent=text;return n;};
const button=(cn:string,label:string,cb:()=>void)=>{const b=node('button',cn,label);b.type='button';b.addEventListener('click',cb);return b;};
const clamp=(n:number,a:number,b:number)=>Math.min(b,Math.max(a,n));
export function installGame(kind:Kind,transport:Transport,mount:HTMLElement=document.body){
 const tree=node('section','tt-shell tt-'+kind);tree.dir='rtl';tree.lang='ar';
 const top=node('header','tt-top'),title=node('div',''),eyebrow=node('small','tt-kicker','VOICEUP • TABLE GAMES'),name=node('h1','',kind==='ludo'?'لودو الملكية':'نادي الكاروم'),clock=node('time','tt-clock','—');
 title.append(eyebrow,name);top.append(title,clock);
 const status=node('p','tt-status','بانتظار الاتصال باللعبة…');status.setAttribute('role','status');const stage=node('div','tt-stage'),players=node('div','tt-players'),controls=node('section','tt-controls'),feedback=node('div','tt-feedback');feedback.setAttribute('role','status');
 const actions=node('div','tt-actions'),resign=button('tt-plain','انسحاب',()=>{if(window.confirm('هل تريد الانسحاب من هذه المباراة؟'))void send({type:'resign'});});
 actions.append(resign);tree.append(top,status,stage,players,controls,feedback,actions);mount.replaceChildren(tree);
 let s:Snapshot|undefined,offset=0,dead=false,locked=false,frame=0,playingSeq:number|null=null;
 let x=.5,ang=0,power=0,lastRollTimer=0;
 let grab:{id:number;cx:number;cy:number;factor:number;boardId:string;version:number}|undefined;
 let preview:ReturnType<typeof carromPull>=null;
 let hit:HTMLButtonElement|undefined,rail:HTMLDivElement|undefined,hint:HTMLParagraphElement|undefined,charge:HTMLMeterElement|undefined;
 let clearPull=(_repaint=true)=>{};
 let reduced=window.matchMedia?.('(prefers-reduced-motion: reduce)').matches??false;
 function haptic(ms:number){if(!reduced&&navigator.userActivation?.hasBeenActive)navigator.vibrate?.(ms);}
 const dice=node('img','tt-dice'),roll=button('tt-primary','ارمِ النرد',()=>{void send({type:'roll'});}),pick=node('div','tt-pick');
 const pieces=new Map<string,HTMLButtonElement>();const waiting=node('p','tt-note','تظهر الحركات المتاحة عند بدء دورك.');
 const shoot=button('tt-primary','إطلاق الضربة',()=>{void shootIt();});const sliders:HTMLInputElement[]=[];
 let renderer:ReturnType<typeof mountDiscs>|undefined;
 const slider=(title:string,min:number,max:number,step:number,value:number,update:(n:number)=>void)=>{const wrap=node('label','tt-slider'),lbl=node('span','',title),v=node('output','');const el=node('input','');el.type='range';el.dir='ltr';el.min=String(min);el.max=String(max);el.step=String(step);el.value=String(value);el.setAttribute('aria-label',title);el.addEventListener('input',()=>{update(+el.value);v.value=el.value;renderStatic();});v.value=el.value;sliders.push(el);wrap.append(lbl,el,v);return wrap;};
 if(kind==='ludo'){const board=node('img','tt-board');board.src=asset('board.webp');board.alt='لوحة لودو بأربعة مسارات ملوّنة';board.draggable=false;stage.append(board);dice.src=asset('dice_1.png');dice.alt='النرد';controls.append(dice,roll,pick,waiting);}
 else{
  stage.innerHTML=boardArt();const surface=node('div','tt-surface');stage.append(surface);renderer=mountDiscs(surface);
  hit=button('tt-striker-hit','',()=>{});hit.setAttribute('aria-label','الضارب: اسحب نحو أسفل الشاشة ثم ارفع إصبعك');hit.title='اسحب الضارب للخلف؛ الإفلات يطلق الضربة';
  hit.setAttribute('aria-describedby','tt-carrom-help');surface.append(hit);
  rail=node('div','tt-place-rail');surface.insertBefore(rail,hit);
  hint=node('p','tt-note tt-pull-note','اسحب الضارب للخلف ثم اتركه. لتغيير موضعه، اضغط على الخط السفلي.');hint.id='tt-carrom-help';
  charge=node('meter','tt-charge');charge.min=0;charge.max=1;charge.value=0;charge.setAttribute('aria-label','قوة الضربة');
  const opts=node('details','tt-manual');const summary=node('summary','','تصويب يدوي');opts.append(summary,slider('زاوية التصويب',-83,83,1,0,v=>ang=v*Math.PI/180),slider('قوة الضربة',0,100,1,0,v=>power=v/100),shoot);
  controls.append(hint,charge,slider('موضع الضارب',0,100,1,50,v=>x=v/100),opts);
  // The baseline allows scrolling; only the 44px striker target captures a launch gesture.
  let place:{id:number;cx:number;cy:number}|undefined;
  rail.addEventListener('pointerdown',ev=>{if(ev.isPrimary&&ev.button===0&&canAct(s)&&!locked&&playingSeq===null&&!grab)place={id:ev.pointerId,cx:ev.clientX,cy:ev.clientY};});
  rail.addEventListener('pointercancel',()=>{place=undefined;});
  rail.addEventListener('pointerup',ev=>{const start=place;place=undefined;if(start?.id!==ev.pointerId||Math.hypot(ev.clientX-start.cx,ev.clientY-start.cy)>8||!canAct(s)||locked||playingSeq!==null||grab)return;
    const r=surface.getBoundingClientRect();x=clamp(((ev.clientX-r.left)*1000/r.width-150)/700,0,1);const el=sliders[2];el.value=String(Math.round(x*100));el.dispatchEvent(new Event('input'));
  });
  clearPull=(repaint=true)=>{const id=grab?.id;grab=undefined;preview=null;if(id!==undefined&&hit!.hasPointerCapture(id))hit!.releasePointerCapture(id);if(repaint)renderStatic();};
  const stillValid=()=>!!grab&&canAct(s)&&s!.game.id===grab.boardId&&s!.game.version===grab.version&&!locked&&playingSeq===null;
  const pull=(ev:PointerEvent)=>{if(!stillValid()||ev.pointerId!==grab?.id)return null;return carromPull((ev.clientX-grab.cx)*grab.factor,(ev.clientY-grab.cy)*grab.factor,grab.factor);};
  hit.addEventListener('pointerdown',ev=>{if(!ev.isPrimary||ev.button!==0||!canAct(s)||locked||playingSeq!==null||grab||blocked())return;
    ev.preventDefault();const width=surface.getBoundingClientRect().width;if(!width)return;
    grab={id:ev.pointerId,cx:ev.clientX,cy:ev.clientY,factor:1000/width,boardId:s!.game.id,version:s!.game.version};
    try{hit!.setPointerCapture(ev.pointerId);}catch{clearPull();return;}renderStatic();
  });
  hit.addEventListener('pointermove',ev=>{if(ev.pointerId!==grab?.id)return;preview=pull(ev);renderStatic();});
  hit.addEventListener('pointerup',ev=>{if(ev.pointerId!==grab?.id)return;const intent=pull(ev);clearPull(false);
    if(intent&&!blocked()){resetManual();void send({type:'shoot',x,...intent});}renderStatic();
  });
  hit.addEventListener('pointercancel',ev=>{if(ev.pointerId===grab?.id)clearPull();});
  hit.addEventListener('lostpointercapture',ev=>{if(ev.pointerId===grab?.id)clearPull();});
  window.addEventListener('blur',cancelOnBlur);
 }
 function cancelOnBlur(){if(grab)clearPull();}
 function resetManual(){power=0;if(sliders[1]){sliders[1].value='0';const output=sliders[1].nextElementSibling as HTMLOutputElement;output.value='0';}}

 async function send(input:Record<string,unknown>){const intent=makeIntent(s,input);if(!intent||locked||dead)return;locked=true;feedback.textContent='';renderControls();try{await transport.action(intent);}catch{feedback.textContent='لم تُقبل الحركة. انتظر تحديث المباراة ثم حاول مجددًا.';}finally{locked=false;if(!dead)renderControls();}}
 function blocked(){return !!s?.game.board?.coins?.some(c=>{const [a,b]=rotateView(c.x,c.y,s!.game.board!.mySide??0);return Math.hypot(a-150-x*700,b-835)<51;});}
 function shootIt(){if(blocked()||playingSeq!==null||grab||power<=0)return;const a={type:'shoot',x,angle:ang,power};resetManual();renderStatic();return send(a);}
 function renderClock(){const d=s?.game.deadlineMs;if(!s?.connected||!Number.isFinite(d)||s.game.status!=='playing'){clock.textContent='—';return;}const sec=Math.max(0,Math.ceil((d!-Date.now()-offset)/1000));clock.textContent=String(Math.floor(sec/60)).padStart(2,'0')+':'+String(sec%60).padStart(2,'0');}
 function renderStatic(){const b=s?.game.board;if(!b||!renderer||playingSeq!==null)return;
 const d:Disc[]=(b.coins??[]).map(c=>({...c,alpha:1}));const side=b.mySide??0;
 if(canAct(s)){const p=rotateView(150+x*700,835,4-side);d.push({id:-1,x:p[0],y:p[1],alpha:1});renderer.set(d,side,{x:150+x*700,y:835,a:preview?.angle??ang,power:preview?.power??power,blocked:blocked(),pulling:!!grab});}else renderer.set(d,side);
 renderControls();
 }
 function ludoView(prev?:Snapshot){const b=s?.game.board;if(!b)return;
 const contiguous=prev?.connected&&s?.connected&&prev.game.id===s.game.id&&prev.game.version+1===s.game.version;
 const fresh=b.roll&&contiguous&&b.roll.seq!==(prev?.game.board?.roll?.seq??0);
 if(fresh&&!reduced){haptic(12);clearTimeout(lastRollTimer);dice.src=asset('dice_rolling.webp');lastRollTimer=window.setTimeout(()=>{if(!dead)dice.src=asset('dice_'+(s?.game.board?.dice??s?.game.board?.roll?.value??1)+'.png');lastRollTimer=0;},480);}else if(!lastRollTimer){dice.src=asset('dice_'+(b.dice??b.roll?.value??1)+'.png');}dice.alt=b.roll?'النرد: '+b.roll.value:'النرد';
 const valid=new Set<string>();const piles=new Map<string,{key:string;p:HTMLButtonElement;seat:number;i:number;px:number;py:number;col:number}[]>();
 for(const [seat,row] of (b.pos??[]).entries())for(const [i,pos] of row.entries()){const col=b.colors?.[seat]??seat,k=seat+'-'+i;valid.add(k);let p=pieces.get(k);
 if(!p){p=button('tt-token','',()=>{if(s?.game.board?.you===seat)void send({type:'move',piece:i});});p.dataset.token=k;const img=node('img','');img.src=asset('token_'+palette[col]+'.png');img.alt='';img.draggable=false;p.append(img);pieces.set(k,p);stage.append(p);}
 p.setAttribute('aria-label','قطعة '+colorName[col]+' '+(i+1));p.classList.toggle('tt-out',!!b.out?.[seat]);const [px,py]=piecePos(col,i,pos),place=px+','+py;let arr=piles.get(place);if(!arr)piles.set(place,arr=[]);arr.push({key:k,p,seat,i,px,py,col});
 }
 for(const arr of piles.values())for(const [idx,t] of arr.entries()){const rad=arr.length>1?.23:0,theta=Math.PI*2*idx/arr.length;const xx=(t.px+rad*Math.cos(theta))/15*100,yy=(t.py+rad*Math.sin(theta))/15*100;t.p.style.left=xx+'%';t.p.style.top=yy+'%';t.p.classList.toggle('tt-stacked',arr.length>1);
 const change=b.last;if(contiguous&&!reduced&&change&&change.seq!==prev?.game.board?.last?.seq&&change.by===t.seat&&change.piece===t.i){const path:Keyframe[]=[];for(let p=change.from;p<=change.to;p++){const [a,b2]=piecePos(t.col,t.i,p);path.push({left:a/15*100+'%',top:b2/15*100+'%'});}if(path.length>=2)t.p.animate?.(path,{duration:Math.min(1000,Math.max(240,path.length*115)),easing:'ease-in-out'});}
 }
 for(const [k,v] of pieces)if(!valid.has(k)){v.remove();pieces.delete(k);}
 }
 function renderControls(){const b=s?.game.board,enabled=canAct(s)&&!locked;resign.disabled=!b||!s?.connected||s.game.status!=='playing'||!!b.over||b.you<0||!!b.out?.[b.you]||locked;
 if(kind==='ludo'){roll.disabled=!(enabled&&b?.canRoll);pick.replaceChildren();const legal=b?.legal??[];for(const [k,p] of pieces){const [seat,i]=k.split('-').map(Number);p.disabled=!(enabled&&seat===b?.you&&legal.includes(i));}
 for(const i of legal){const q=button('tt-choice','قطعة '+(i+1),()=>{void send({type:'move',piece:i});});q.disabled=!enabled;pick.append(q);}waiting.hidden=!!legal.length;
 }else{
  const walking=enabled&&playingSeq===null,obstructed=walking&&blocked();
  for(const el of sliders)el.disabled=!walking;
  shoot.disabled=!walking||obstructed||!!grab||power<=0;
  if(hit){hit.hidden=!walking;hit.disabled=obstructed;hit.style.left=(15+x*70)+'%';hit.classList.toggle('tt-is-pulling',!!grab);}
  if(rail)rail.hidden=!walking;
  if(charge){charge.value=preview?.power??power;charge.dataset.charging=String(!!grab);}
  if(hint)hint.textContent=obstructed?'الضارب فوق قرص. غيّر موضعه على الخط.':grab?(preview?'ارفع إصبعك لإطلاق الضربة • '+'\u2066'+Math.round(preview.power*100)+'%\u2069':'اسحب الضارب إلى الخلف لشحن الضربة'):'اسحب الضارب للخلف ثم اتركه. لتغيير موضعه، اضغط على الخط السفلي.';
 }}
 function update(ns:Snapshot){if(dead||ns?.game?.kind!==kind)return;if(s?.game.id===ns.game.id&&ns.game.version<s.game.version&&ns.connected)return;
 const prev=s;s=ns;if(grab&&(!canAct(ns)||ns.game.id!==grab.boardId||ns.game.version!==grab.version))clearPull(false);const b=ns.game.board;if(Number.isFinite(ns.game.serverTimeMs))offset=ns.game.serverTimeMs!-Date.now();
 const who=(uid:string|null|undefined)=>uid===ns.viewerUid?'أنت':'اللاعب '+((b?.players.indexOf(uid??'')??-1)+1);
 status.textContent=!ns.connected?'انقطع الاتصال • بانتظار المزامنة':ns.game.status==='finished'||b?.over?(b?.winnerUid?'الفائز: '+who(b.winnerUid):'انتهت المباراة'):!b||ns.game.status!=='playing'?'بانتظار اللاعبين':canAct(ns)?'دورك الآن':'الدور: '+who(b.turnUid);
 players.replaceChildren();for(const [i,u] of (b?.players??[]).entries()){const p=node('div','tt-seat'+(u===b?.turnUid?' tt-active':''));if(kind==='ludo'){const img=node('img','');img.src=asset('token_'+palette[b?.colors?.[i]??i]+'.png');img.alt='';p.append(img);}else{const c=node('span','tt-seat-disc '+(b?.teams?.[i]==='b'?'tt-black':''));p.append(c);}p.append(node('span','',u===ns.viewerUid?'أنت':'اللاعب '+(i+1)),node('strong','',kind==='ludo'?String((b?.pos?.[i]??[]).filter(p=>p===56).length)+'/4':String(b?.scores?.[i]??0)));players.append(p);}
 if(kind==='ludo')ludoView(prev);else{if(!ns.connected||!prev||prev.game.id!==ns.game.id||ns.game.version>prev.game.version){cancelAnimationFrame(frame);playingSeq=null;}
 const shot=b?.shot;if(shot&&shot.frames.length>1&&mayReplay(prev,ns)&&!reduced){const start=performance.now();let lastF=-1,lastHaptic=-100;playingSeq=shot.seq;const tick=(now:number)=>{if(dead||playingSeq!==shot.seq)return;const f=(now-start)*.03;const hit=shot.events?.some(e=>e.f>lastF&&e.f<=f&&e.p>.3), pocket=shot.pocketed?.some(e=>e.f>lastF&&e.f<=f);if((hit||pocket)&&now-lastHaptic>=90){haptic(pocket?22:9);lastHaptic=now;}lastF=f;if(f>=shot.frames.length-1){playingSeq=null;renderStatic();return;}renderer!.set(sampleShot(shot,f),b?.mySide??0);frame=requestAnimationFrame(tick);};tick(start);}else renderStatic();}
 renderControls();renderClock();
 }
 const unsub=transport.subscribe(update);const timer=window.setInterval(renderClock,500);renderControls();
 function destroy(){if(dead)return;dead=true;clearPull(false);window.removeEventListener('blur',cancelOnBlur);unsub();clearInterval(timer);clearTimeout(lastRollTimer);cancelAnimationFrame(frame);renderer?.destroy();tree.remove();}
 return Object.assign(destroy,{destroy});
}
