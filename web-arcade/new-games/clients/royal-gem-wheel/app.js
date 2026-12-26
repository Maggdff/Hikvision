"use strict";
const ids = ['ruby', 'sapphire', 'emerald', 'amethyst', 'citrine', 'opal', 'aquamarine', 'tourmaline'];
const names = ['ياقوت', 'زفير', 'زمرد', 'أميثست', 'سترين', 'أوبال', 'أكوامارين', 'تورمالين وردي'];
const el = (selector) => document.querySelector(selector);
let state = null, offset = 0, stake = 10, pick = 0, angle = 0, lastShown = 0, muted = false, live = false, busy = false, stopped = false;
let sock, again = 0, gen = 0, sound, settle = 0;
const timers = [];
const skewNow = () => performance.now() + offset;
function note(f, d = .12) { if (muted || !sound || sound.state !== 'running')
    return; const o = sound.createOscillator(), g = sound.createGain(), t = sound.currentTime; o.frequency.value = f; g.gain.setValueAtTime(.001, t); g.gain.exponentialRampToValueAtTime(.042, t + .01); g.gain.exponentialRampToValueAtTime(.001, t + d); o.connect(g); g.connect(sound.destination); o.start(t); o.stop(t + d + .02); }
document.addEventListener('pointerdown', () => { try {
    sound ?? (sound = new AudioContext());
    void sound.resume();
}
catch { } }, { once: true });
try {
    muted = localStorage.getItem('rgw.mute') === '1';
}
catch { }
function soundLabel() { el('#sound').setAttribute('aria-pressed', String(muted)); el('#sound').textContent = muted ? '♩' : '♫'; }
soundLabel();
el('#sound').onclick = () => { muted = !muted; soundLabel(); try {
    localStorage.setItem('rgw.mute', muted ? '1' : '0');
}
catch { } note(740); };
const cards = names.map((label, i) => { const b = document.createElement('button'); b.className = 'card'; const img = document.createElement('img'); img.src = 'assets/g' + i + '.webp'; img.alt = ''; const title = document.createElement('b'); title.textContent = label; b.append(img, title); b.onclick = () => { pick = i; note(460 + 55 * i); paint(); }; el('#grid').append(b); return b; });
function burst() { const box = el('.sparks'); box.replaceChildren(); for (let i = 0; i < 30; i++) {
    const p = document.createElement('i');
    p.style.setProperty('--x', Math.cos(i * 2.4) * 145 + 'px');
    p.style.setProperty('--y', Math.sin(i * 2.4) * 145 + 'px');
    p.style.setProperty('--delay', i % 4 * .055 + 's');
    box.append(p);
} }
function showReveal(s, first) {
    const i = ids.indexOf(s.round.outcome || '');
    if (i < 0 || lastShown === s.round.id)
        return;
    lastShown = s.round.id;
    const remaining = Math.max(0, s.round.endsAt - skewNow());
    const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const ms = first || document.hidden ? 0 : Math.min(remaining * .84, reduced ? 180 : 4300);
    const disc = el('.disc');
    disc.style.transitionDuration = ms + 'ms';
    const target = (22.5 - i * 45 + 360) % 360;
    angle += 360 * (ms > 250 ? 5 : 0) + (target - angle % 360 + 360) % 360;
    disc.style.transform = 'rotate(' + angle + 'deg)';
    timers.splice(0).forEach(clearTimeout);
    if (ms > 250)
        for (let n = 0; n < 14; n++)
            timers.push(window.setTimeout(() => note(1000, .03), ms * (n / 14) ** 1.7));
    const rid = s.round.id;
    settle = performance.now() + ms;
    timers.push(window.setTimeout(() => { if (state?.round.id !== rid)
        return; if (s.player.history.some(r => r.roundId === rid && r.won)) {
        burst();
        note(800, .3);
    } paint(); }, ms));
}
function apply(s, first = false) {
    if (!s || !s.player || !s.round)
        return;
    if (!first && state && (s.serverNow < state.serverNow || (s.serverNow === state.serverNow && s.revision < state.revision)))
        return;
    state = s;
    offset = s.serverNow - performance.now();
    if (s.player.entries.length) {
        const e = s.player.entries[0];
        pick = ids.indexOf(e.fruit);
        stake = e.points;
    }
    else
        stake = Math.max(5, Math.min(stake, Math.floor(s.player.balance / 5) * 5));
    if (s.round.phase === 'reveal')
        showReveal(s, first);
    const result = el('#results');
    result.replaceChildren();
    for (const e of s.history.slice(0, 5)) {
        const i = ids.indexOf(e.outcome);
        if (i < 0)
            continue;
        const img = document.createElement('img');
        img.src = 'assets/g' + i + '.webp';
        img.alt = names[i];
        result.append(img);
    }
    if (!result.children.length)
        result.textContent = 'ستظهر النتائج هنا';
    paint();
}
function paint() {
    const s = state, can = !!s && live && !busy && s.round.phase === 'open' && s.round.closesAt > skewNow() && s.player.entries.length === 0;
    cards.forEach((b, i) => { b.classList.toggle('selected', pick === i); b.setAttribute('aria-pressed', String(pick === i)); b.disabled = !can; });
    const button = el('#enter');
    button.disabled = !can;
    el('#plus').disabled = !can || !s || stake + 5 > s.player.balance;
    el('#minus').disabled = !can || stake <= 5;
    el('#stake').textContent = String(stake);
    if (!s)
        return;
    el('#round').textContent = String(s.round.id).padStart(2, '0');
    el('#balance').textContent = String(s.player.balance);
    el('#clock').textContent = String(Math.max(0, Math.ceil(((s.round.phase === 'open' ? s.round.closesAt : s.round.endsAt) - skewNow()) / 1000))).padStart(2, '0');
    const win = s.player.history.find(r => r.roundId === s.round.id);
    el('#status').textContent = !live ? 'جارٍ إعادة الاتصال…' : s.round.phase === 'reveal' ? (performance.now() < settle ? 'العجلة تدور…' : (win?.won ? 'فزت! · ' : 'النتيجة · ') + names[ids.indexOf(s.round.outcome)]) : s.player.entries.length ? 'تم تسجيل مشاركتك' : 'الجولة مفتوحة';
    button.textContent = !live ? 'غير متصل' : s.round.phase === 'reveal' ? 'كشف النتيجة' : s.player.entries.length ? 'تم التسجيل' : s.player.balance < 5 ? 'رصيد مجاني' : 'شارك في الجولة';
}
el('#minus').onclick = () => { stake = Math.max(5, stake - 5); paint(); };
el('#plus').onclick = () => { if (state && stake + 5 <= state.player.balance)
    stake += 5; paint(); };
el('#enter').onclick = async () => {
    if (!state || !live || busy)
        return;
    const s = state;
    busy = true;
    paint();
    const fill = s.player.balance < 5;
    const tapId = Array.from(crypto.getRandomValues(new Uint8Array(16)), b => b.toString(16).padStart(2, '0')).join('');
    try {
        const r = await fetch(fill ? '/api/refill' : '/api/enter', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(fill ? {} : { roundId: s.round.id, fruit: ids[pick], points: stake, tapId }) });
        if (!r.ok) {
            const rr = await fetch('/api/session', { cache: 'no-store' });
            if (rr.ok)
                apply(await rr.json());
            return;
        }
        apply((await r.json()).state);
        note(600);
    }
    catch {
        sock?.close();
    }
    finally {
        busy = false;
        paint();
    }
};
function modal(history) {
    const d = el('dialog'), body = el('#details');
    el('article h2').textContent = history ? 'سجل الجولات' : 'طريقة اللعب';
    body.replaceChildren();
    if (history) {
        for (const r of state?.player.history ?? []) {
            const p = document.createElement('p');
            p.textContent = '#' + r.roundId + ' · ' + names[ids.indexOf(r.outcome)] + ' · ' + (r.delta > 0 ? '+' : '') + r.delta;
            body.append(p);
        }
        if (!body.children.length)
            body.textContent = 'تظهر نتائج مشاركاتك هنا.';
    }
    else
        body.textContent = 'اختر جوهرة ونقاط الجولة قبل انقضاء الوقت. تدور العجلة تلقائياً نحو نتيجة السيرفر نفسها لكل اللاعبين. التطابق يمنحك ثمانية أضعاف نقاط المشاركة.';
    d.showModal();
}
el('#history').onclick = () => modal(true);
el('#help').onclick = () => modal(false);
el('.close').onclick = () => el('dialog').close();
async function connect() {
    const id = ++gen;
    clearTimeout(again);
    if (stopped)
        return;
    try {
        const r = await fetch('/api/session', { cache: 'no-store' });
        if (!r.ok) {
            if (r.status === 401) {
                el('#status').textContent = 'افتح اللعبة من رابط جلسة صالح';
                return;
            }
            throw Error();
        }
        apply(await r.json(), true);
        const w = sock = new WebSocket((location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/ws');
        w.onmessage = e => { if (id !== gen)
            return; const msg = JSON.parse(e.data); if (msg.type === 'state') {
            live = true;
            apply(msg.state);
        } };
        w.onclose = () => { if (id !== gen || stopped)
            return; live = false; paint(); again = window.setTimeout(connect, 1300); };
        w.onerror = () => w.close();
    }
    catch {
        live = false;
        paint();
        if (!stopped)
            again = window.setTimeout(connect, 1800);
    }
}
window.addEventListener('pagehide', () => { stopped = true; clearTimeout(again); sock?.close(); });
window.addEventListener('pageshow', e => { if (e.persisted) {
    stopped = false;
    void connect();
} });
setInterval(paint, 250);
void connect();
