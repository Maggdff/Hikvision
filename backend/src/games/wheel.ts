import { badRequest, conflict, forbidden } from '../errors.js';
import type { GameEngine } from './engine.js';

/** عجلة الحظ: كل لاعب يدور 3 مرات؛ الخادم يسحب النتيجة بالعشوائية، والأعلى نقاطاً يفوز. نقاط اللعبة فقط — لا علاقة لها بالعملات. */
export interface Seg { l: string; k: 'pts' | 'x2' | 'half' | 'zero'; v: number }
export const SEGMENTS: Seg[] = [
  { l: '10', k: 'pts', v: 10 }, { l: '25', k: 'pts', v: 25 }, { l: '50', k: 'pts', v: 50 },
  { l: '×2', k: 'x2', v: 0 }, { l: '0', k: 'zero', v: 0 }, { l: '100', k: 'pts', v: 100 },
  { l: '½', k: 'half', v: 0 }, { l: '15', k: 'pts', v: 15 }, { l: '200', k: 'pts', v: 200 },
  { l: '40', k: 'pts', v: 40 },
];
export const ROUNDS = 3;

export interface WheelState {
  order: string[];
  scores: Record<string, number>;
  spins: number; // عدد الدورات المنفّذة
  last: { uid: string; seg: number; seq: number; gained: number } | null;
}

const total = (s: WheelState) => s.order.length * ROUNDS;
const turnUid = (s: WheelState) => (s.spins >= total(s) ? null : s.order[s.spins % s.order.length]!);

function spin(s: WheelState, uid: string, rng: () => number) {
  const seg = Math.min(SEGMENTS.length - 1, Math.floor(rng() * SEGMENTS.length));
  const g = SEGMENTS[seg]!;
  const before = s.scores[uid]!;
  let after = before;
  if (g.k === 'pts') after += g.v;
  else if (g.k === 'x2') after *= 2;
  else if (g.k === 'half') after = Math.floor(after / 2);
  s.scores[uid] = after;
  s.spins += 1;
  s.last = { uid, seg, seq: s.spins, gained: after - before };
}

export const wheelEngine: GameEngine<WheelState> = {
  kind: 'wheel',
  min: 1,
  max: 6,
  turnMs: 20_000,
  init(players, rng) {
    const order = [...players];
    for (let i = order.length - 1; i > 0; i--) {
      const j = Math.floor(rng() * (i + 1));
      [order[i], order[j]] = [order[j]!, order[i]!];
    }
    return { order, scores: Object.fromEntries(order.map((u) => [u, 0])), spins: 0, last: null };
  },
  players: (s) => s.order,
  act(s, uid, a, rng) {
    if (turnUid(s) === null) throw conflict('game_finished');
    if (!s.order.includes(uid)) throw forbidden('not_a_player');
    if (a.type !== 'spin') throw badRequest('invalid_action');
    if (turnUid(s) !== uid) throw forbidden('not_your_turn');
    spin(s, uid, rng);
  },
  timeout(s, rng) {
    const u = turnUid(s);
    if (u) spin(s, u, rng);
  },
  finished: (s) => turnUid(s) === null,
  winner(s) {
    if (turnUid(s) !== null) return null;
    const top = Math.max(...Object.values(s.scores));
    const w = s.order.filter((u) => s.scores[u] === top);
    return w.length === 1 ? w[0]! : null; // تعادل = لا فائز (واللاعب المنفرد هو الفائز دائماً)
  },
  view(s) {
    const done = turnUid(s) === null;
    const top = Math.max(...Object.values(s.scores));
    return {
      segments: SEGMENTS.map((x) => ({ l: x.l, k: x.k })),
      players: s.order.map((u) => ({ uid: u, score: s.scores[u] })),
      turnUid: turnUid(s),
      round: Math.min(ROUNDS, Math.floor(s.spins / s.order.length) + 1),
      rounds: ROUNDS,
      last: s.last,
      over: done,
      winnerUid: done ? (s.order.filter((u) => s.scores[u] === top).length === 1 ? s.order.find((u) => s.scores[u] === top) : null) : null,
    };
  },
};
