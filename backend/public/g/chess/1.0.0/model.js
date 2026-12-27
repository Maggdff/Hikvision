export function parseFen(fen) {
    const rows = typeof fen === 'string' ? fen.split(' ')[0].split('/') : [];
    if (rows.length !== 8)
        return null;
    const out = {};
    for (const [r, row] of rows.entries()) {
        let c = 0;
        for (const char of row) {
            if (/[1-8]/.test(char))
                c += Number(char);
            else if (/[kqrbnpKQRBNP]/.test(char) && c < 8) {
                out['abcdefgh'[c] + String(8 - r)] = char;
                c++;
            }
            else
                return null;
        }
        if (c !== 8)
            return null;
    }
    return out;
}
export const chessCells = (flip) => Array.from({ length: 64 }, (_, i) => 'abcdefgh'[flip ? 7 - i % 8 : i % 8] + String(flip ? 1 + (i >> 3) : 8 - (i >> 3)));
export const orbitCell = (b, row, col) => b.columns[col]?.[row] ?? null;
const pos = (n) => typeof n === 'number' && Number.isSafeInteger(n) && n >= 0;
const uid = (s) => typeof s === 'string' && s.length > 0 && s.length <= 128;
const sq = (s) => typeof s === 'string' && /^[a-h][1-8]$/.test(s);
const rec = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
export function validate(k, s) {
    if (!rec(s) || !uid(s.viewerUid) || typeof s.connected !== 'boolean' || !rec(s.game))
        return false;
    const g = s.game, b = g.board;
    if (!uid(g.id) || g.kind !== k || !pos(g.version) || !pos(g.serverTimeMs) || !(g.deadlineMs === null || pos(g.deadlineMs)) || !['playing', 'lobby', 'finished', 'cancelled'].includes(String(g.status)))
        return false;
    if (!rec(b))
        return b === null && (g.status === 'lobby' || g.status === 'cancelled');
    if (!(b.turnUid === null || uid(b.turnUid)))
        return false;
    if (k === 'chess')
        return typeof b.fen === 'string' && b.fen.length <= 128 && parseFen(b.fen) !== null && uid(b.white) && uid(b.black) &&
            [null, 'w', 'b'].includes(b.you) && ['w', 'b'].includes(b.turn) && rec(b.legal) && Object.entries(b.legal).every(([key, v]) => sq(key) && Array.isArray(v) && v.length <= 32 && v.every(sq)) &&
            (b.recent === undefined || (Array.isArray(b.recent) && b.recent.every(x => typeof x === 'string'))) &&
            (b.drawOfferBy === null || uid(b.drawOfferBy)) && (b.over === null || (rec(b.over) && typeof b.over.reason === 'string'));
    return Array.isArray(b.players) && b.players.length === 2 && b.players.every(uid) && Array.isArray(b.pull) && b.pull.length === 2 && b.pull.every(v => typeof v === 'boolean') && Array.isArray(b.columns) && b.columns.length === 7 && b.columns.every(c => Array.isArray(c) && c.length <= 6 && c.every(v => v === 0 || v === 1)) && Array.isArray(b.lines) && b.lines.every(i => pos(i) && i < 42) && pos(b.moves) && (b.result === null || typeof b.result === 'string');
}
export function canAct(s, now) { const g = s.game, b = g.board; if (!s.connected || g.status !== 'playing' || !b || g.deadlineMs === null || !Number.isFinite(now) || now >= g.deadlineMs)
    return false; return 'fen' in b ? !b.over && [b.white, b.black].includes(s.viewerUid) : b.result === null && b.players.includes(s.viewerUid); }
export function available(s, a, now) {
    if (!canAct(s, now))
        return false;
    const b = s.game.board;
    if (a.type === 'resign')
        return true;
    if ('fen' in b) {
        if (a.type === 'offerDraw')
            return b.drawOfferBy === null;
        if (a.type === 'acceptDraw')
            return !!b.drawOfferBy && b.drawOfferBy !== s.viewerUid;
        if (a.type !== 'move' || b.turnUid !== s.viewerUid || !sq(a.from) || !sq(a.to) || !b.legal[a.from]?.includes(a.to))
            return false;
        const promo = parseFen(b.fen)?.[a.from]?.toLowerCase() === 'p' && /[18]$/.test(a.to);
        return promo ? !!a.promotion && /^[qrbn]$/.test(a.promotion) : a.promotion === undefined;
    }
    if ((a.type !== 'drop' && a.type !== 'pull') || b.turnUid !== s.viewerUid || !pos(a.column) || a.column >= 7)
        return false;
    const i = b.players.indexOf(s.viewerUid);
    return a.type === 'drop' ? b.columns[a.column].length < 6 : b.pull[i] && b.columns[a.column][0] === i;
}
export function subsequent(s, n) { if (!s || s.game.id !== n.game.id || !n.connected || !s.connected || n.game.version !== s.game.version + 1)
    return false; const a = s.game.board, b = n.game.board; if (!a || !b)
    return false; if ('fen' in a && 'fen' in b)
    return typeof a.moveCount === 'number' && b.moveCount === a.moveCount + 1; if ('moves' in a && 'moves' in b)
    return b.moves === a.moves + 1; return false; }
