import {CatSession,type Transport,type Action} from './model';import {buildScene} from './stage';import {bowlCoords,foods,values,chipXs,GW,GH} from './layout';import './style.css';
const fmt=new Intl.NumberFormat('en-US'),fmtS=(n:number)=>(n>0?'+':'')+fmt.format(n);
function el<T extends keyof HTMLElementTagNameMap>(k:T,cl='',value=''){const n=document.createElement(k);n.className=cl;n.textContent=value;return n}
function place(n:HTMLElement,x:number,y:number,w:number,h:number){Object.assign(n.style,{left:(100*x/GW)+'%',top:(100*y/GH)+'%',width:(100*w/GW)+'%',height:(100*h/GH)+'%'});return n}
const artUrl=(f:string)=>new URL('./assets/'+f,document.baseURI).href;
export function mountGlobalCat(transport:Transport,mount:HTMLElement){
 const session=new CatSession(transport);const board=el('article','catboard');board.dir='ltr';board.setAttribute('aria-label','Greedy Cat · القط الجشع');
 const canvasHost=el('div','drawing'),hud=el('div','hud');board.append(canvasHost,hud);mount.replaceChildren(board);
 const paint=buildScene(canvasHost);let selected:number|null=null,muted=true,music=false,paused=false,dead=false,visual='',observed=-1,revealing=false,lit=-1,raf=0,shape='',lastAudio=-100;
 const sounds:Record<string,HTMLAudioElement>={};const audioSrc=document.querySelector<HTMLMetaElement>('meta[name=voiceup-cat-music]')?.content;
 let musicAudio:HTMLAudioElement|null=null;
 if(audioSrc){const u=new URL(audioSrc,document.baseURI);if(u.origin===location.origin){musicAudio=new Audio(u.href);musicAudio.loop=true;musicAudio.preload='none';musicAudio.volume=.2}}
 function play(n:string){if(muted||paused||document.hidden)return;try{const a=sounds[n]??=new Audio(artUrl(n+'.wav'));a.volume=n==='win'?.26:.19;a.currentTime=0;void a.play().catch(()=>{})}catch{}}
 const node=(cls:string,x:number,y:number,w:number,h:number,t='')=>{const n=el('span',cls,t);place(n,x,y,w,h);hud.append(n);return n};
 const button=(label:string,x:number,y:number,w:number,h:number,cb:()=>void,cls='')=>{
  const b=el('button','hit '+cls);b.title=label;b.setAttribute('aria-label',label);b.type='button';place(b,x,y,w,h);b.onclick=cb;hud.append(b);return b};
 const clock=node('timer',253,424,70,55,'—'),round=node('round-count',48,144,149,20,'—'),bal=node('account-balance',467,48,73,35,'—');
 const status=node('status',223,498,130,53,'بانتظار الاتصال');status.dir='rtl';status.setAttribute('role','status');
 const lower=node('ledger',138,825,299,35),reserved=el('b','reserved','المحدد: —'),avail=el('b','available','النقاط: —');lower.append(avail,reserved);
 const nohistory=node('empty-history',79,947,261,37,'بانتظار أول نتيجة');
 const money=document.documentElement.dataset.wallet==='coin';
 const mode=el('span','sandbox-note',money?'طاولة COIN':'معاينة محلية · رصيد تجريبي');hud.append(mode);
 const sheet=el('dialog','info-dialog');sheet.dir='rtl';const sheetTitle=el('h2'),sheetBody=el('div','detail-content'),sheetClose=el('button','dialog-close','رجوع');
 sheetClose.type='button';sheetClose.onclick=()=>sheet.close();sheet.append(sheetTitle,sheetBody,sheetClose);board.append(sheet);
 function open(title:string,lines:string[],opts:{label:string;cb:()=>void}[]=[]){sheetTitle.textContent=title;sheetBody.replaceChildren(...lines.map(t=>el('p','',t)));
  for(const {label,cb} of opts){const a=el('button','modal-action',label);a.onclick=()=>{sheet.close();cb()};sheetBody.append(a)}
  if(!sheet.open)sheet.showModal();sheetClose.focus()}
 const exit=button('خروج',21,21,69,69,()=>open('مغادرة المزرعة',['الجولة العامة تستمر بعد خروجك.'],[{label:'خروج',cb:()=>{
    paused=true;musicAudio?.pause();board.hidden=true;const back=el('button','return-game','العودة إلى المزرعة');mount.append(back);
    back.onclick=()=>{back.remove();board.hidden=false;paused=false;if(music)void musicAudio?.play().catch(()=>{});show()};
    window.dispatchEvent(new CustomEvent('voiceup:game-exit',{detail:{game:'cat'}}))}}]),'exit');
 button('طريقة اللعب',86,21,67,69,()=>open('طريقة اللعب',['اختر قيمة مرة واحدة، ثم المس طبقًا لوضع تلك القيمة. يمكنك اختيار أكثر من طبق قبل انتهاء العداد.','السلطة تختار مجموعة الخضار والبيتزا مجموعة اللحوم. تكلفة المجموعة أربع مرات قيمة الاختيار.',money?'يُخصم الرهان من محفظة COIN ويُضاف العائد عند الفوز.':'الجولة والنتيجة والرصيد تأتي من خادم الطاولة العامة التجريبي.'],session.allowed({type:'clear'})?[{label:'مسح اختيارات هذه الجولة',cb:()=>send({type:'clear'})}]:[]),'help');
 const mBtn=button('الموسيقى',151,21,64,69,()=>{if(!musicAudio){open('الموسيقى',['لا توجد مقطوعة معتمدة لهذه اللعبة بعد. مؤثرات الأطباق والنتائج لها زر مستقل.']);return}music=!music;mBtn.setAttribute('aria-pressed',String(music));
  if(music)void musicAudio.play().catch(()=>{music=false;mBtn.setAttribute('aria-pressed','false')});else musicAudio.pause()},'music');mBtn.setAttribute('aria-pressed','false');
 const sBtn=button('الصوت',215,21,64,69,()=>{muted=!muted;sBtn.setAttribute('aria-pressed',String(!muted));sBtn.title=muted?'تشغيل المؤثرات':'إيقاف المؤثرات';if(!muted)play('tap')},'sound');sBtn.setAttribute('aria-pressed','false');
 function send(a:Action){void session.send(a).then(ok=>{if(!dead&&ok&&a.type!=='clear')play('tap')})}
 const plates=bowlCoords.map(([cx,cy],i)=>{const p=button(foods[i]!,cx-53,cy-63,106,106,()=>{if(selected!==null)send({type:'bet',amount:selected,item:i})},'plate');
   p.dataset.item=String(i);const m=node('mult',cx+26,cy-58,40,39,'—'),a=node('amount',cx-31,cy+13,62,22);
   return {p,m,a}});
 const chips=values.map((n,i)=>{const b=button(fmt.format(n),chipXs[i]!-30,725,60,65,()=>{if(!b.disabled){selected=n;show()}},'chip');
 b.dataset.chip=String(n);return b});
 const group=(g:'meat'|'veg')=>{if(selected!==null)send({type:'betGroup',group:g,amount:selected})};
 const veg=button('السلطة · أطباق الخضار',64,643,115,88,()=>group('veg'),'group-veg'),meat=button('البيتزا · أطباق اللحوم',398,643,113,88,()=>group('meat'),'group-meat');
 const clear=button('مسح الاختيارات',124,818,147,49,()=>{if(session.allowed({type:'clear'}))open('مسح الاختيارات',['تريد إلغاء كل اختياراتك في هذه الجولة؟'],[{label:'مسح',cb:()=>send({type:'clear'})}])},'clear');
 button('سجل جولاتي',388,918,161,49,()=>{const b=session.snap?.state;const rows=b?.log.filter(x=>!revealing||x.round!==b.roundId).slice().reverse().map(x=>'جولة '+fmt.format(x.round)+' · '+b.items[x.item]!.n+' · '+fmtS(x.delta));open('سجل جولاتي',rows?.length?rows:['لا توجد جولات مكتملة.'])},'history-button');
 button('ترتيب اللاعبين',388,966,161,47,()=>{const b=session.snap?.state;const w=!revealing?b?.winners.map((x,i)=>(x.uid===session.snap?.uid?'أنت':'مشارك '+(i+1))+' · '+fmt.format(x.payout)):[];open('ترتيب اللاعبين',w?.length?w:['لا توجد نتائج لهذه الجولة بعد.'])},'rank-button');
 const resultDetail=button('تفاصيل نتيجة الجولة',221,498,134,55,()=>{const snap=session.snap?.state,last=snap?.last;if(!snap||snap.phase!=='result'||last?.seq!==snap.roundId||revealing)return;
   open('نتيجة الجولة',['الطبق: '+snap.items[last.item]!.n+'  ×'+snap.items[last.item]!.m, 'صافي هذه الجولة: '+fmtS(last.delta)+' نقطة','جولة #'+fmt.format(last.seq)]);
   const icon=paint.icon('food/'+foods[last.item]);if(icon){icon.className='result-icon';sheetBody.prepend(icon)}},'result-detail');resultDetail.hidden=true;
 const history=el('span','sr-history');history.setAttribute('role','list');hud.append(history);
 function renderArt(){const b=session.snap?.state,current=b?.last&&b.last.seq===b.roundId?b.last:null;
  paint.render({allowed:b?.chips??[],selected,myBets:b?.myBets??[],history:(revealing?b?.history.slice(0,-1):b?.history)??[],phase:b?.phase??null,betting:b?.phase==='betting',reveal:lit,winning:!revealing&&b?.phase==='result'&&!!current&&current.delta>0})}
 function light(i:number){lit=i;plates.forEach(({p},j)=>p.classList.toggle('lit',i===j));renderArt()}
 function reveal(target:number,animate:boolean,positive:boolean,remaining:number){
  cancelAnimationFrame(raf);revealing=false;if(!animate||remaining<350||matchMedia('(prefers-reduced-motion: reduce)').matches||document.hidden){light(target);return}
  const start=performance.now(),steps=24+target,d=Math.min(1900,remaining-100);revealing=true;let prev=-2;
  function advance(now:number){if(dead)return;const k=Math.min(1,(now-start)/d),i=Math.floor((1-(1-k)**2.5)*steps)%8;
   if(i!==prev){light(i);prev=i;if(now-lastAudio>100){play('tap');lastAudio=now}}
   if(k<1&&!document.hidden)raf=requestAnimationFrame(advance);else{revealing=false;light(target);if(positive)play('win');show()}}
  raf=requestAnimationFrame(advance)
 }
 function show(){if(dead)return;const snap=session.snap,b=snap?.state,ms=b?Math.max(0,b.serverTimeMs+b.msLeft-session.now()):null;
  if(b){if(selected===null||!b.chips.includes(selected))selected=b.chips[0]!;
    const key=b.roundId+':'+b.phase+':'+(b.phase==='result'?b.last?.seq:'');
    if(key!==visual){visual=key;if(b.phase==='betting'){observed=b.roundId;reveal(-1,false,false,0)}
     else if(b.last?.seq===b.roundId)reveal(b.last.item,observed===b.roundId&&!!snap?.connected,b.last.delta>0,ms??0);else reveal(-1,false,false,0)}}
  clock.textContent=ms===null?'—':String(Math.ceil(ms/1000))+'s';
  const signature=JSON.stringify([b?.roundId,b?.phase,b?.myBets,b?.balance,b?.chips,b?.history,b?.hot,b?.items,b?.winners,b?.last,snap?.connected,session.error,session.pending,ms===0,revealing,selected]);
  if(signature===shape)return;shape=signature;const total=b?.myBets.reduce((s,n)=>s+n,0)??0,current=b?.last&&b.last.seq===b.roundId?b.last:null;
  round.textContent=b?'#'+fmt.format(b.roundId):'—';round.dir='ltr';bal.textContent=b?fmt.format(b.balance):'—';avail.textContent=b?'النقاط المتاحة: '+fmt.format(b.balance):'النقاط: —';reserved.textContent=b?'المحدد: '+fmt.format(total):'المحدد: —';
  status.textContent=!snap?.connected?'بانتظار الاتصال':session.error?'لم يُؤكَّد الاختيار':revealing?'يُكشف الطبق الآن':b?.phase==='result'?(current?'النتيجة: '+b.items[current.item]!.n:'بانتظار النتيجة'):ms===0?'بانتظار الخادم':'اختر طبقًا قبل انتهاء الوقت';
  resultDetail.hidden=!(!!current&&b?.phase==='result'&&!revealing);
  chips.forEach((p,i)=>{const n=values[i]!;const enabled=b?.chips.includes(n);p.hidden=!enabled;if(enabled&&b)place(p,258+72*(b.chips.indexOf(n)-(b.chips.length-1)/2),725,60,65);p.disabled=!enabled||!snap?.connected||b?.phase!=='betting'||ms===0;p.title=enabled?fmt.format(n):fmt.format(n)+' · غير متاح لهذه الطاولة'; p.setAttribute('aria-pressed',String(n===selected));p.setAttribute('aria-label',p.title)});
  plates.forEach(({p,m,a},i)=>{const it=b?.items[i],n=b?.myBets[i]??0;p.disabled=selected===null||!session.allowed({type:'bet',amount:selected,item:i});p.dataset.result=String(b?.phase==='result'&&!revealing&&current?.item===i);p.setAttribute('aria-label',(it?.n??foods[i])+(it?' ×'+it.m:'')+(n?' · '+fmt.format(n):''));
   a.textContent=n?fmt.format(n):'';a.hidden=!n;m.textContent=it?'×'+it.m:'—'});
  veg.disabled=selected===null||!session.allowed({type:'betGroup',amount:selected,group:'veg'});meat.disabled=selected===null||!session.allowed({type:'betGroup',amount:selected,group:'meat'});clear.disabled=!session.allowed({type:'clear'});
  const hs=(revealing?b?.history.slice(0,-1):b?.history)?.slice(-5)??[];history.replaceChildren(...hs.map(n=>{const e=el('span','',b!.items[n]!.n);e.setAttribute('role','listitem');return e}));nohistory.hidden=hs.length>0;
  board.dataset.round=String(b?.roundId??'');board.dataset.phase=b?.phase??'';board.dataset.connected=String(!!snap?.connected);
  if(!b){visual='';observed=-1;reveal(-1,false,false,0)}renderArt()
 }
 const off=session.on(show),interval=setInterval(show,200);
 const visibility=()=>{if(document.hidden)musicAudio?.pause();else if(music&&!paused)void musicAudio?.play().catch(()=>{})};document.addEventListener('visibilitychange',visibility);
 return{ready:paint.ready,destroy(){dead=true;clearInterval(interval);cancelAnimationFrame(raf);off();session.destroy();Object.values(sounds).forEach(a=>a.pause());musicAudio?.pause();document.removeEventListener('visibilitychange',visibility);paint.destroy();board.remove()}}
}
