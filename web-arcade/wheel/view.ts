import { WheelSession, type Motion, type WheelTransport } from "./model";
import { mountRenderer } from "./render";

const number = new Intl.NumberFormat("en-US");
export function installWheel(transport: WheelTransport, mount: HTMLElement = document.getElementById("wheel")!) {
  if(!mount) throw new Error("wheel_mount_missing");
  mount.innerHTML = `<header class="hero"><span class="tag">VOICEUP PLAY</span>
    <h1>عجلة الحظ</h1><p>3 لفّات لكل لاعب · نقاط الجولة فقط</p></header>
    <section class="table" aria-label="طاولة عجلة الحظ">
      <div class="tabletop"><p class="state">بانتظار اتصال اللعبة</p><p class="time" dir="ltr" aria-label="الوقت المتبقي">—</p></div>
      <div class="wheel-frame" role="img" aria-label="العجلة تدور إلى القطاع الذي يختاره السيرفر"></div>
      <button type="button" class="spin" disabled>لُفّ العجلة</button>
      <p class="result" role="status" aria-live="polite">لن تُحدّد نتيجة قبل اتصال السيرفر.</p>
      <p class="error" role="alert" hidden></p>
    </section>
    <section class="score"><h2>نقاط اللاعبين</h2><ul class="players" aria-label="قائمة النقاط"></ul></section>
    <button type="button" class="again" hidden>لعبة جديدة</button>`;
  const el = <T extends HTMLElement>(selector:string) => mount.querySelector<T>(selector)!;
  const state=el(".state"), time=el(".time"), result=el(".result"), error=el(".error");
  const players=el<HTMLUListElement>(".players"), button=el<HTMLButtonElement>(".spin"), again=el<HTMLButtonElement>(".again");
  const session=new WheelSession(transport);
  const renderer=mountRenderer(el(".wheel-frame"));
  const reduce=matchMedia("(prefers-reduced-motion: reduce)");
  let observed=-Infinity, observedVersion=-1, observedId="", receivedMono=performance.now();
  let seen:Motion | undefined, angle=0, raf=0, animating=false, dead=false, restarting=false;
  function serverNow(){return observed+(performance.now()-receivedMono);}
  function updateControls(){
    const game=session.snapshot?.game;
    const left=game?.deadlineMs==null||!Number.isFinite(observed) ? null : Math.max(0,Math.ceil((game.deadlineMs-serverNow())/1000));
    time.textContent=left===null?"—":`00:${String(left).padStart(2,"0")}`;
    button.disabled=animating||!session.canSpin(serverNow());
    if(restarting) again.disabled=true;
    else again.disabled=!session.snapshot?.connected;
  }
  function move(motion: Motion){
    if(seen===motion) return;
    seen=motion;cancelAnimationFrame(raf);
    const from=angle;
    if(dead || !motion.revolutions || reduce.matches){
      animating=false;angle=motion.target;renderer.draw(angle);return;
    }
    animating=true;
    const start=performance.now();
    function frame(now:number){
      if(dead) return;
      const t=Math.min(1,(now-start)/3600);
      angle=from+(motion.target-from)*(1-(1-t)**3);
      renderer.draw(angle);
      if(t<1)raf=requestAnimationFrame(frame);
      else {animating=false;updateControls();}
    }
    raf=requestAnimationFrame(frame);
  }
  function name(uid: string){
    const s=session.snapshot;
    if(uid===s?.viewerUid)return "أنت";
    const idx = s?.game.board?.players.findIndex(p=>p.uid===uid)??-1;
    const nick = idx<0 ? null : s?.game.board?.players[idx]?.name;
    return nick || (idx>=0 ? `اللاعب ${idx+1}` : "لاعب");
  }
  function render(){
    const s=session.snapshot, g=s?.game, b=g?.board;
    if(g && (g.id!==observedId || g.version!==observedVersion || g.serverTimeMs!==observed)){
      observedId=g.id;observedVersion=g.version;observed=g.serverTimeMs;receivedMono=performance.now();
    }
    if(b) renderer.setSegments(b.segments);
    move(session.motion);
    state.textContent=!g ? "بانتظار اتصال اللعبة" : !s.connected ? "انقطع الاتصال" : g.status==="lobby" ?
      "بانتظار بدء المضيف" : g.status==="cancelled" ? "أُغلقت الطاولة" : b?.over ? "انتهت اللعبة" :
      b ? `الجولة ${b.round} من ${b.rounds}` : "بانتظار الجولة";
    if(!s?.connected && g) result.textContent="سنعرض الحالة المحدثة عند عودة الاتصال.";
    else if(b?.over) result.textContent=b.winnerUid===null?"انتهت بتعادل.":`الفائز: ${name(b.winnerUid)}`;
    else if(b?.last) {
      const gained=b.last.gained;
      result.textContent=`${name(b.last.uid)}: ${gained>0?"+":""}${number.format(gained)} نقطة`;
    } else if (g?.status==="playing") result.textContent=b?.turnUid===s?.viewerUid?"دورك الآن.":"اللاعب صاحب الدور يلفّ العجلة.";
    else if(g?.status==="lobby") result.textContent="ستظهر العجلة بعد بدء اللعبة.";
    error.hidden=session.error===null;
    error.textContent=session.error ? "ما تم تأكيد اللفة. راجع حالة الجولة وحاول من جديد." : "";
    players.replaceChildren(...(b?.players??[]).map(p=>{
      const item=document.createElement("li");
      item.className=p.uid===b?.turnUid?"active":"";
      const marker=document.createElement("span");
      marker.className="marker";marker.setAttribute("aria-hidden","true");
      const label=document.createElement("span");label.className="player";label.textContent=name(p.uid);
      const score=document.createElement("b");score.dir="ltr";score.textContent=number.format(p.score);
      item.append(marker,label,score);return item;
    }));
    again.hidden=!(b?.over && g?.hostUid===s?.viewerUid && transport.restart);
    updateControls();
  }
  const unsubscribe=session.subscribe(render);
  const tick=window.setInterval(updateControls,250);
  button.addEventListener("click",()=>{if(!animating)void session.spin(serverNow());});
  again.addEventListener("click",async ()=>{
    const id=session.snapshot?.game.id;
    if(!id||again.disabled||!transport.restart) return;
    restarting=true;updateControls();
    try {await transport.restart(id);}
    catch {error.textContent="تعذّر فتح طاولة جديدة.";error.hidden=false;}
    finally {restarting=false;updateControls();}
  });
  return { destroy(){dead=true;clearInterval(tick);cancelAnimationFrame(raf);unsubscribe();session.destroy();renderer.destroy();mount.replaceChildren();} };
}
