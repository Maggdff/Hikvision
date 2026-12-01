import { badRequest, conflict, forbidden } from '../errors.js';
import type { GameEngine } from './engine.js';

/**
 * القط الجشع (تصميم أصلي): كل جولة يراهن اللاعبون بنقاط اللعبة على أطباق من 8، ثم يسحب الخادم الطبق الذي يقف عنده القط.
 * النقاط افتراضية داخل اللعبة فقط — لا علاقة لها بالعملات الحقيقية.
 */
export const ITEMS = [
  { n: 'دجاجة', m: 45, w: 20 },
  { n: 'طماطم', m: 5, w: 180 },
  { n: 'بقرة', m: 15, w: 60 },
  { n: 'فلفل', m: 5, w: 180 },
  { n: 'سمكة', m: 25, w: 36 },
  { n: 'جزر', m: 5, w: 180 },
  { n: 'جمبري', m: 10, w: 90 },
  { n: 'ذرة', m: 5, w: 180 },
];
export const CHIPS = [10, 50, 100, 500];
export const ROUNDS = 6, START = 1000;
const TOTAL_W = ITEMS.reduce((a, b) => a + b.w, 0);

export interface CatState {
  order: string[];
  scores: Record<string, number>;
  round: number; // 1..ROUNDS؛ ROUNDS+1 = انتهت
  bets: Record<string, number[]>; // رهانات الجولة الحالية لكل لاعب
  ready: Record<string, boolean>;
  last: { seq: number; item: number; deltas: Record<string, number> } | null;
  history: number[];
  log: { item: number; deltas: Record<string, number>; round: number }[];
}

const draw = (rng: () => number) => {
  let x = rng() * TOTAL_W;
  for (let i = 0; i < ITEMS.length; i++) {
    x -= ITEMS[i]!.w;
    if (x < 0) return i;
  }
  return ITEMS.length - 1;
};
const sum = (a: number[]) => a.reduce((x, y) => x + y, 0);
const done = (s: CatState) => s.round > ROUNDS;
const broke = (s: CatState, u: string) => s.scores[u]! < CHIPS[0]!;

function resolve(s: CatState, rng: () => number) {
  const item = draw(rng);
  const deltas: Record<string, number> = {};
  for (const u of s.order) {
    const b = s.bets[u]!;
    deltas[u] = b[item]! * ITEMS[item]!.m - sum(b);
    s.scores[u]! += deltas[u]!;
    s.bets[u] = ITEMS.map(() => 0);
    s.ready[u] = false;
  }
  s.last = { seq: (s.last?.seq ?? 0) + 1, item, deltas };
  s.history = [...s.history, item].slice(-10);
  s.log = [...s.log, { item, deltas, round: s.round }].slice(-20);
  s.round += 1;
}

export const catEngine: GameEngine<CatState> = {
  kind: 'cat',
  min: 1,
  max: 6,
  turnMs: 20_000,
  init: (players) => ({
    order: [...players],
    scores: Object.fromEntries(players.map((u) => [u, START])),
    round: 1,
    bets: Object.fromEntries(players.map((u) => [u, ITEMS.map(() => 0)])),
    ready: Object.fromEntries(players.map((u) => [u, false])),
    last: null,
    history: [],
    log: [],
  }),
  players: (s) => s.order,
  act(s, uid, a, rng) {
    if (done(s)) throw conflict('game_finished');
    if (!s.order.includes(uid)) throw forbidden('not_a_player');
    if (a.type === 'clear') {
      s.bets[uid] = ITEMS.map(() => 0);
      s.ready[uid] = false;
      return;
    }
    if (a.type === 'bet') {
      const i = Number(a.item), amt = Number(a.amount);
      if (!Number.isInteger(i) || i < 0 || i >= ITEMS.length || !CHIPS.includes(amt)) throw badRequest('invalid_action');
      if (sum(s.bets[uid]!) + amt > s.scores[uid]!) throw conflict('no_points');
      s.bets[uid]![i]! += amt;
      s.ready[uid] = false;
      return;
    }
    if (a.type === 'ready') {
      s.ready[uid] = true;
      // يحسم فوراً عندما يؤكد الجميع (أو يعجز عن الرهان)
      if (s.order.every((u) => s.ready[u] || broke(s, u))) resolve(s, rng);
      return;
    }
    throw badRequest('invalid_action');
  },
  timeout(s, rng) {
    if (!done(s)) resolve(s, rng);
  },
  finished: done,
  winner(s) {
    if (!done(s)) return null;
    const top = Math.max(...Object.values(s.scores));
    const w = s.order.filter((u) => s.scores[u] === top);
    return w.length === 1 ? w[0]! : null;
  },
  view(s, viewer) {
    const over = done(s);
    const top = Math.max(...Object.values(s.scores));
    const w = s.order.filter((u) => s.scores[u] === top);
    return {
      items: ITEMS.map((x) => ({ n: x.n, m: x.m })),
      chips: CHIPS,
      round: Math.min(s.round, ROUNDS),
      rounds: ROUNDS,
      players: s.order.map((u) => ({ uid: u, score: s.scores[u], ready: s.ready[u] })),
      myBets: s.bets[viewer] ?? null, // رهانات الآخرين مخفية
      last: s.last,
      history: s.history,
      log: (s.log ?? []).map((e) => ({ item: e.item, round: e.round, delta: e.deltas[viewer] ?? 0 })),
      turnUid: null,
      over,
      winnerUid: over && w.length === 1 ? w[0]! : null,
    };
  },
};
