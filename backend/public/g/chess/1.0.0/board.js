import { available, canAct, chessCells, orbitCell, parseFen, subsequent, validate } from './model.js';
const names = { k: 'ملك', q: 'وزير', r: 'قلعة', b: 'فيل', n: 'حصان', p: 'بيدق' };
const reasons = { checkmate: 'كش مات', stalemate: 'تعادل بالخنق', draw: 'تعادل', resign: 'انسحاب', timeout: 'انتهاء الوقت', agreement: 'تعادل بالاتفاق', line: 'اكتمل خط من أربع جواهر' };
const elem = (tag, cl = '', str = '') => { const e = document.createElement(tag); if (cl)
    e.className = cl; e.textContent = str; return e; };
const symbol = (i) => i === 0 ? '✦' : '◆';
export function installGame(k, t, m) {
    if (k !== 'chess' && k !== 'orbit')
        throw Error('invalid game');
    m.replaceChildren();
    m.classList.add('vu-boardgame');
    m.setAttribute('dir', 'rtl');
    m.dataset.kind = k;
    const kick = elem('div', 'vu-kicker', k === 'chess' ? 'VOICEUP  /  CHESS' : 'VOICEUP  /  ORBIT 4');
    const title = elem('h1', '', k === 'chess' ? 'الشطرنج الملكي' : 'مدار 4');
    const sub = elem('p', 'vu-status', k === 'chess' ? 'اختر القطعة ثم المربع المضيء' : 'صِل أربع جواهر، أو اسحب جوهرتك من أسفل العمود');
    const meta = elem('div', 'vu-meta'), phase = elem('span', '', 'بانتظار الاتصال'), clock = elem('span', 'vu-time', '—');
    clock.dir = 'ltr';
    meta.append(phase, clock);
    const players = elem('div', 'vu-players'), grid = elem('div', 'vu-grid ' + k), buttons = elem('div', 'vu-actions'), notes = elem('p', 'vu-note'), history = elem('div', 'vu-history'), modal = elem('aside', 'vu-panel');
    grid.setAttribute('aria-label', k === 'chess' ? 'رقعة الشطرنج' : 'شبكة مدار');
    modal.hidden = true;
    modal.setAttribute('aria-label', 'تأكيد الحركة');
    m.append(kick, title, sub, meta, players, grid, buttons, modal, history, notes);
    notes.setAttribute('role', 'status');
    phase.setAttribute('aria-live', 'polite');
    let s = null, sel = '', pull = false, fromSquare = '', toSquare = '', promptType = '', inflight = 0, epoch = 0, base = 0, received = 0, dead = false, expired = false;
    function now() { return base + performance.now() - received; }
    function label(id, b) { if (!s || !id)
        return ''; if (id === s.viewerUid)
        return 'أنت'; if ('fen' in b)
        return id === b.white ? 'الأبيض' : 'الأسود'; return id === b.players[0] ? 'اللاعب 1' : 'اللاعب 2'; }
    function button(parent, txt, f, enabled = true, clazz = '') {
        const node = elem('button', clazz, txt);
        node.type = 'button';
        node.disabled = !enabled;
        node.onclick = f;
        parent.append(node);
        return node;
    }
    function allowed(a) { return !!s && !inflight && available(s, a, now()); }
    async function send(a) {
        if (!allowed(a) || !s)
            return;
        const version = s.game.version, token = ++epoch;
        inflight = token;
        sel = '';
        promptType = '';
        notes.textContent = 'بانتظار تأكيد السيرفر…';
        render(false);
        try {
            await t.action({ ...a, version });
        }
        catch {
            if (!dead && inflight === token) {
                inflight = 0;
                notes.textContent = 'تعذرت الحركة. تحقّق من الاتصال وحاول مجددًا.';
                render(false);
            }
        }
    }
    function panel() {
        modal.replaceChildren();
        modal.hidden = !promptType;
        if (!promptType)
            return;
        modal.append(elem('strong', '', promptType === 'promo' ? 'اختر قطعة الترقية' : 'هل تنسحب؟ سيُحتسب الفوز لمنافسك.'));
        const row = elem('div', 'vu-actions');
        modal.append(row);
        if (promptType === 'promo') {
            for (const p of ['q', 'r', 'b', 'n'])
                button(row, names[p], () => void send({ type: 'move', from: fromSquare, to: toSquare, promotion: p }), allowed({ type: 'move', from: fromSquare, to: toSquare, promotion: p }));
        }
        else
            button(row, 'تأكيد الانسحاب', () => void send({ type: 'resign' }), allowed({ type: 'resign' }));
        button(row, 'رجوع', () => { promptType = ''; render(false); });
    }
    function chess(b, anim) {
        const pieces = parseFen(b.fen);
        const flipped = s.viewerUid === b.black;
        const order = chessCells(flipped);
        const lm = b.lastMove, targets = b.legal[sel] ?? [], canMove = s.connected && !inflight && !promptType && canAct(s, now()) && b.turnUid === s.viewerUid;
        for (const [i, square] of order.entries()) {
            const r = Number(square[1]), c = 'abcdefgh'.indexOf(square[0]), p = pieces[square], white = p && p.toUpperCase() === p;
            const el = elem('button', 'vu-cell');
            el.type = 'button';
            el.dataset.square = square;
            el.classList.toggle('dark', (c + r) % 2 === 1);
            el.classList.toggle('sel', sel === square);
            el.classList.toggle('last', lm?.from === square || lm?.to === square);
            el.classList.toggle('in-check', !!b.inCheck && p === (b.turn === 'w' ? 'K' : 'k'));
            el.classList.toggle('target', targets.includes(square));
            el.classList.toggle('capture', !!p);
            el.setAttribute('aria-label', square + (p ? ' ' + names[p.toLowerCase()] + (white ? ' أبيض' : ' أسود') : ''));
            el.disabled = !canMove || (!(b.legal[square]?.length) && !targets.includes(square));
            if (p) {
                const img = elem('img');
                img.src = new URL('assets/' + (white ? 'w' : 'b') + p.toLowerCase() + '.svg', import.meta.url).href;
                img.alt = '';
                img.draggable = false;
                if (anim && lm?.to === square) {
                    const prev = order.indexOf(lm.from);
                    if (prev >= 0) {
                        img.style.setProperty('--dx', ((prev % 8) - (i % 8)) * 106.38 + '%');
                        img.style.setProperty('--dy', ((prev >> 3) - (i >> 3)) * 106.38 + '%');
                        img.classList.add('travel');
                    }
                }
                el.append(img);
            }
            if (i % 8 === 0)
                el.append(elem('small', 'vu-coord vu-rank', square[1]));
            if (i >= 56)
                el.append(elem('small', 'vu-coord', square[0]));
            el.onclick = () => {
                if (!s || !canAct(s, now()) || inflight || promptType)
                    return;
                if (sel && targets.includes(square)) {
                    if (pieces[sel]?.toLowerCase() === 'p' && /[18]$/.test(square)) {
                        fromSquare = sel;
                        toSquare = square;
                        promptType = 'promo';
                        render(false);
                    }
                    else
                        void send({ type: 'move', from: sel, to: square });
                }
                else {
                    sel = sel === square ? '' : (b.legal[square]?.length ? square : '');
                    render(false);
                }
            };
            grid.append(el);
        }
        if (!b.over) {
            const offer = !!b.drawOfferBy && b.drawOfferBy !== s.viewerUid;
            button(buttons, offer ? 'قبول التعادل' : b.drawOfferBy ? 'عُرض التعادل' : 'عرض التعادل', () => void send({ type: offer ? 'acceptDraw' : 'offerDraw' }), allowed({ type: offer ? 'acceptDraw' : 'offerDraw' }) && !promptType);
        }
        history.textContent = (b.recent ?? []).length ? 'النقلات الأخيرة: ' + b.recent.join('  ·  ') : 'لم تُلعب أي نقلة بعد';
    }
    function orbit(b, anim) {
        const side = b.players.indexOf(s.viewerUid);
        const mayPull = Array.from({ length: 7 }, (_, c) => allowed({ type: 'pull', column: c })).some(Boolean);
        if (!mayPull)
            pull = false;
        for (let c = 0; c < 7; c++) {
            const a = { type: pull ? 'pull' : 'drop', column: c }, col = elem('button', 'vu-col');
            col.type = 'button';
            col.dataset.column = String(c);
            col.disabled = !allowed(a) || !!promptType;
            col.classList.toggle('legal', !col.disabled);
            col.setAttribute('aria-label', (pull ? 'اسحب جوهرة العمود ' : 'أسقط في العمود ') + (c + 1));
            col.onclick = () => void send(a);
            for (let r = 5; r >= 0; r--) {
                const slot = elem('span', 'vu-slot'), v = orbitCell(b, r, c);
                slot.dataset.cell = String(r * 7 + c);
                slot.classList.toggle('win', b.lines.includes(r * 7 + c));
                if (v !== null) {
                    const gem = elem('span', 'vu-jewel' + (v === 1 ? ' rose' : ''), symbol(v));
                    if (anim && b.last?.column === c && (b.last.type === 'pull' || b.columns[c].length - 1 === r)) {
                        gem.classList.add(b.last.type);
                        gem.style.setProperty('--fall', b.last.type === 'pull' ? '-110%' : (-120 * (6 - r)) + '%');
                    }
                    slot.append(gem);
                }
                col.append(slot);
            }
            grid.append(col);
        }
        if (!b.result) {
            button(buttons, 'إسقاط', () => { pull = false; render(false); }, side >= 0 && !promptType && !inflight, pull ? '' : 'active');
            button(buttons, 'سحب من الأسفل', () => { pull = true; render(false); }, mayPull && !promptType, pull ? 'active' : '');
        }
        history.textContent = b.last ? 'آخر حركة: ' + (b.last.type === 'drop' ? 'إسقاط' : 'سحب') + ' في العمود ' + (b.last.column + 1) : 'اختار السيرفر صاحب الدور الأول';
    }
    function updateTime() {
        const board = s?.game.board;
        if (board && 'fen' in board) {
            players.querySelectorAll('.dial').forEach((dial, i) => {
                const side = i ? 'b' : 'w', limit = s?.game.deadlineMs;
                const ms = side === board.turn && limit !== null && limit !== undefined ? limit - now() : board.clocks?.[side] ?? 600000;
                const sec = Math.max(0, Math.ceil(ms / 1000)), str = Math.floor(sec / 60) + ':' + String(sec % 60).padStart(2, '0');
                if (dial.textContent !== str)
                    dial.textContent = str;
                dial.classList.toggle('urgent', sec <= 30);
            });
        }
        if (!s || s.game.deadlineMs === null || s.game.status === 'finished' || (s.game.board && ('fen' in s.game.board ? s.game.board.over : s.game.board.result))) {
            clock.textContent = '—';
            return;
        }
        const left = Math.max(0, Math.ceil((s.game.deadlineMs - now()) / 1000));
        clock.textContent = Math.floor(left / 60) + ':' + String(left % 60).padStart(2, '0');
        if (!left && !expired) {
            expired = true;
            render(false);
        }
    }
    function render(anim) {
        if (dead)
            return;
        const foc = document.activeElement?.dataset ?? {}, b = s?.game.board;
        grid.replaceChildren();
        players.replaceChildren();
        buttons.replaceChildren();
        if (!s || !b) {
            phase.textContent = !s ? 'بانتظار اتصال اللعبة' : s.game.status === 'lobby' ? 'بانتظار بدء المضيف' : 'انتهت الطاولة';
            grid.hidden = true;
            history.hidden = true;
            modal.hidden = true;
            return;
        }
        history.hidden = false;
        grid.hidden = false;
        const ids = 'fen' in b ? [b.white, b.black] : b.players, over = 'fen' in b ? b.over?.reason : b.result, active = b.turnUid;
        phase.textContent = !s.connected ? 'انقطع الاتصال' : over ? (b.winnerUid ? (b.winnerUid === s.viewerUid ? 'فزت' : 'فاز ' + label(b.winnerUid, b)) : 'تعادل') + ' · ' + (reasons[over] ?? 'انتهت الجولة') : s.game.status === 'finished' ? 'انتهت الجولة' : active === s.viewerUid ? 'دورك الآن' : 'الدور: ' + label(active, b);
        for (const [i, id] of ids.entries()) {
            const ply = elem('span', 'vu-player' + (active === id ? ' current' : ''), ('fen' in b ? (i ? '♟' : '♙') : symbol(i)) + ' ' + label(id, b));
            if ('fen' in b) {
                const dial = elem('b', 'dial');
                dial.dir = 'ltr';
                ply.append(dial);
            }
            players.append(ply);
        }
        if ('fen' in b)
            chess(b, anim);
        else
            orbit(b, anim);
        if (!over && ids.includes(s.viewerUid))
            button(buttons, 'انسحاب', () => { promptType = 'resign'; render(false); }, allowed({ type: 'resign' }) && !promptType);
        panel();
        updateTime();
        const square = foc.square, col = foc.column;
        if (square || col) {
            const found = grid.querySelector(square ? '[data-square="' + square + '"]' : '[data-column="' + col + '"]');
            found?.focus({ preventScroll: true });
        }
    }
    const off = t.subscribe(n => {
        if (dead || !validate(k, n))
            return;
        if (s && (n.game.id !== s.game.id || n.game.version < s.game.version || n.game.version === s.game.version && n.game.serverTimeMs < s.game.serverTimeMs))
            return;
        const versionChanged = !s || n.game.version !== s.game.version, connectedChanged = !s || n.connected !== s.connected, viewerChanged = !!s && s.viewerUid !== n.viewerUid;
        const animate = !viewerChanged && subsequent(s, n);
        if (versionChanged || connectedChanged || viewerChanged) {
            sel = '';
            pull = false;
            promptType = '';
            inflight = 0;
            notes.textContent = '';
        }
        base = n.game.serverTimeMs;
        received = performance.now();
        s = n;
        if (!versionChanged && !connectedChanged && !viewerChanged) {
            updateTime();
            return;
        }
        expired = false;
        render(animate);
    });
    const ticker = window.setInterval(updateTime, 300);
    return { destroy() { dead = true; clearInterval(ticker); off(); m.replaceChildren(); } };
}
