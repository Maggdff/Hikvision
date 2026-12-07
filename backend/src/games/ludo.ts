import { badRequest, conflict, forbidden } from '../errors.js';
import type { GameEngine } from './engine.js';
import type { Rng } from './uno.js';

/**
 * لودو (2–4 لاعبين). الخادم حَكَم كامل: يرمي النرد ويتحقق من كل حركة.
 * الألوان بترتيب عقارب الساعة: 0 أحمر (أعلى اليمين)، 1 أخضر (أسفل اليمين)، 2 أصفر (أسفل اليسار)، 3 أزرق (أعلى اليسار).
 * لاعبان: أحمر وأصفر (متقابلان). ثلاثة: أحمر وأخضر وأصفر. أربعة: الكل.
 *
 * الموضع النسبي لكل قطعة: -1 = في القاعدة، 0..50 = على المسار (0 خانة البداية)، 51..55 = طريق البيت، 56 = وصلت.
 * القواعد: 6 لإخراج قطعة؛ 6 أو أكل قطعة أو الوصول = دور إضافي؛ ثلاث ستات متتالية تُلغي الدور؛
 * الوصول بالرقم الدقيق فقط؛ الخانات الآمنة (البدايات والنجوم) لا يُؤكل عليها؛ ثلاث مهل متتالية = انسحاب.
 */
export const RING_LEN = 52;
export const START = [0, 13, 26, 39];
export const SAFE = new Set([0, 8, 13, 21, 26, 34, 39, 47]);
export const HOME = 56;
const MAX_MISSED = 3;

export interface LudoLast {
  seq: number;
  by: number;
  piece: number;
  from: number;
  to: number;
  dice: number;
  captured: { by: number; piece: number }[];
  bonus: boolean;
}

export interface LudoState {
  players: string[];
  colors: number[];
  pos: number[][];
  turn: number;
  dice: number | null;
  sixes: number;
  rollSeq: number;
  moveSeq: number;
  roll: { seq: number; by: number; value: number; skipped: boolean } | null;
  last: LudoLast | null;
  out: boolean[];
  missed: number[];
  over: { winner: string | null; reason: 'home' | 'resign' | 'forfeit' } | null;
}

const colorsFor = (n: number) => (n === 2 ? [0, 2] : n === 3 ? [0, 1, 2] : [0, 1, 2, 3]);
const ringIdx = (color: number, p: number) => (START[color]! + p) % RING_LEN;
const active = (s: LudoState) => s.players.map((_, i) => i).filter((i) => !s.out[i]);

export function legalPieces(s: LudoState, i: number, dice: number): number[] {
  const r: number[] = [];
  s.pos[i]!.forEach((p, k) => {
    if (p === -1) {
      if (dice === 6) r.push(k);
    } else if (p < HOME && p + dice <= HOME) r.push(k);
  });
  return r;
}

function nextTurn(s: LudoState) {
  s.sixes = 0;
  s.dice = null;
  const alive = active(s);
  if (alive.length === 0) return;
  for (let k = 1; k <= s.players.length; k++) {
    const j = (s.turn + k) % s.players.length;
    if (!s.out[j]) { s.turn = j; return; }
  }
}

function checkLastStanding(s: LudoState, reason: 'resign' | 'forfeit') {
  const alive = active(s);
  if (alive.length === 1) s.over = { winner: s.players[alive[0]!]!, reason };
}

function doRoll(s: LudoState, rng: Rng) {
  const value = 1 + Math.floor(rng() * 6);
  s.rollSeq += 1;
  const by = s.turn;
  const triple = value === 6 && s.sixes === 2;
  if (value === 6) s.sixes += 1;
  else s.sixes = 0; // الستات المتتالية فقط
  const skipped = triple || legalPieces(s, by, value).length === 0;
  s.roll = { seq: s.rollSeq, by, value, skipped };
  if (skipped) nextTurn(s);
  else s.dice = value;
}

function doMove(s: LudoState, piece: number) {
  const by = s.turn;
  const dice = s.dice!;
  const from = s.pos[by]![piece]!;
  const to = from === -1 ? 0 : from + dice;
  s.pos[by]![piece] = to;
  const captured: { by: number; piece: number }[] = [];
  if (to <= 50) {
    const cell = ringIdx(s.colors[by]!, to);
    if (!SAFE.has(cell)) {
      for (const j of active(s)) {
        if (j === by) continue;
        s.pos[j]!.forEach((q, k) => {
          if (q >= 0 && q <= 50 && ringIdx(s.colors[j]!, q) === cell) {
            s.pos[j]![k] = -1;
            captured.push({ by: j, piece: k });
          }
        });
      }
    }
  }
  const bonus = dice === 6 || captured.length > 0 || to === HOME;
  s.moveSeq += 1;
  s.last = { seq: s.moveSeq, by, piece, from, to, dice, captured, bonus };
  s.dice = null;
  if (s.pos[by]!.every((p) => p === HOME)) {
    s.over = { winner: s.players[by]!, reason: 'home' };
    return;
  }
  if (!bonus) nextTurn(s);
}

/** أفضل حركة تلقائية عند انتهاء المهلة: أكل > وصول > إخراج > الأبعد تقدماً. */
function bestPiece(s: LudoState, i: number, dice: number): number {
  const legal = legalPieces(s, i, dice);
  let best = legal[0]!, bestScore = -1;
  for (const k of legal) {
    const p = s.pos[i]![k]!;
    const to = p === -1 ? 0 : p + dice;
    let score = to;
    if (to === HOME) score += 90;
    if (p === -1) score += 50;
    if (to <= 50 && !SAFE.has(ringIdx(s.colors[i]!, to))) {
      const cell = ringIdx(s.colors[i]!, to);
      for (const j of active(s)) {
        if (j !== i && s.pos[j]!.some((q) => q >= 0 && q <= 50 && ringIdx(s.colors[j]!, q) === cell)) score += 100;
      }
    }
    if (score > bestScore) { bestScore = score; best = k; }
  }
  return best;
}

export const ludoEngine: GameEngine<LudoState> = {
  kind: 'ludo',
  min: 2,
  max: 4,
  turnMs: 25_000,
  init(players) {
    const n = players.length;
    return {
      players: [...players],
      colors: colorsFor(n),
      pos: players.map(() => [-1, -1, -1, -1]),
      turn: 0,
      dice: null,
      sixes: 0,
      rollSeq: 0,
      moveSeq: 0,
      roll: null,
      last: null,
      out: players.map(() => false),
      missed: players.map(() => 0),
      over: null,
    };
  },
  players: (s) => s.players,
  act(s, uid, a, rng) {
    if (s.over) throw conflict('game_finished');
    const me = s.players.indexOf(uid);
    if (me < 0) throw forbidden('not_a_player');
    if (s.out[me]) throw forbidden('not_a_player');
    if (a.type === 'resign') {
      s.out[me] = true;
      s.pos[me] = [-1, -1, -1, -1];
      checkLastStanding(s, 'resign');
      if (!s.over && s.turn === me) nextTurn(s);
      return;
    }
    if (me !== s.turn) throw forbidden('not_your_turn');
    if (a.type === 'roll') {
      if (s.dice !== null) throw conflict('already_rolled');
      s.missed[me] = 0;
      doRoll(s, rng);
      return;
    }
    if (a.type === 'move') {
      if (s.dice === null) throw conflict('roll_first');
      const piece = Number(a.piece);
      if (!Number.isInteger(piece) || piece < 0 || piece > 3 || !legalPieces(s, me, s.dice).includes(piece)) throw badRequest('illegal_move');
      s.missed[me] = 0;
      doMove(s, piece);
      return;
    }
    throw badRequest('invalid_action');
  },
  // انتهاء المهلة: لعب تلقائي بأفضل حركة؛ ثلاث مهل متتالية = انسحاب
  timeout(s, rng) {
    if (s.over) return;
    const me = s.turn;
    s.missed[me] = (s.missed[me] ?? 0) + 1;
    if (s.missed[me]! >= MAX_MISSED) {
      s.out[me] = true;
      s.pos[me] = [-1, -1, -1, -1];
      checkLastStanding(s, 'forfeit');
      if (!s.over) nextTurn(s);
      return;
    }
    if (s.dice === null) doRoll(s, rng);
    if (!s.over && s.dice !== null && s.turn === me) doMove(s, bestPiece(s, me, s.dice));
  },
  finished: (s) => s.over !== null,
  winner: (s) => s.over?.winner ?? null,
  view(s, viewer) {
    const you = s.players.indexOf(viewer);
    const myTurn = !s.over && you >= 0 && you === s.turn && !s.out[you];
    return {
      players: s.players,
      colors: s.colors,
      pos: s.pos,
      turn: s.turn,
      turnUid: s.over ? null : s.players[s.turn],
      you,
      dice: s.dice,
      canRoll: myTurn && s.dice === null,
      legal: myTurn && s.dice !== null ? legalPieces(s, you, s.dice) : [],
      sixes: s.sixes,
      roll: s.roll,
      last: s.last,
      out: s.out,
      over: s.over,
      winnerUid: s.over?.winner ?? null,
    };
  },
};
