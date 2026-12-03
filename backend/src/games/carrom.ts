import { badRequest, conflict, forbidden } from '../errors.js';
import type { GameEngine } from './engine.js';
import {
  BASE_X0, BASE_X1, BASE_Y, BOARD, MAX_SPEED, MIN_SPEED, POCKETS, R_COIN, R_POCKET, R_STRIKER,
  freeSpot, initialCoins, rotPoint, rotVec, simulate, type Coin,
} from './carrom-physics.js';

/**
 * الكاروم (2–4 لاعبين). الخادم حَكَم: يستقبل (موضع الضارب، الزاوية، القوة) ويحاكي الضربة كاملة
 * ويخزّن لقطاتها ليعيد كل جهاز تشغيلها بالتساوي.
 * - لاعبان: أبيض/أسود. أربعة: فريقان (المقاعد الزوجية أبيض، الفردية أسود) على جهات اللوحة الأربع.
 * - ثلاثة: كل لاعب لنفسه، أي قرص = نقطة.
 * - قرصك = نقطة وتكمل الدور، الملكة = 3 نقاط، قرص الخصم يعود إلى الوسط، إدخال الضارب خطأ (-1 وينتقل الدور).
 */
export interface ShotRec {
  seq: number;
  by: number;
  side: number;
  start: { x: number; y: number };
  ids: number[];
  frames: number[][];
  events: { f: number; p: number }[];
  pocketed: { id: number; k: string; pocket: number; f: number; scored: number }[];
  foul: boolean;
  returned: number[];
}

export interface CarromState {
  players: string[];
  sides: number[];
  teams: ('w' | 'b' | null)[];
  coins: Coin[];
  turn: number;
  scores: number[];
  shotSeq: number;
  shot: ShotRec | null;
  over: { winner: string | null; reason: 'cleared' | 'resign' | 'timeout' | 'limit' } | null;
}

const MAX_SHOTS = 160;
const sidesFor = (n: number) => (n === 2 ? [0, 2] : n === 3 ? [0, 1, 2] : [0, 1, 2, 3]);

function teamScore(s: CarromState, i: number): number {
  if (s.teams[i] === null) return s.scores[i]!;
  return s.scores.reduce((a, v, k) => (s.teams[k] === s.teams[i] ? a + v : a), 0);
}

function settle(s: CarromState) {
  const alive = s.coins.filter((c) => c.alive);
  const left = (k: string) => alive.some((c) => c.k === k);
  const teams = s.teams[0] !== null;
  const done = teams ? !left('q') && (!left('w') || !left('b')) : alive.length === 0;
  if (!done && s.shotSeq < MAX_SHOTS) return;
  const tot = s.players.map((_, i) => teamScore(s, i));
  const best = Math.max(...tot);
  const top = tot.map((v, i) => (v === best ? i : -1)).filter((i) => i >= 0);
  const sameTeam = teams && top.every((i) => s.teams[i] === s.teams[top[0]!]);
  const winner = top.length === 1 || sameTeam ? s.players[top[0]!]! : null;
  s.over = { winner, reason: done ? 'cleared' : 'limit' };
}

export const carromEngine: GameEngine<CarromState> = {
  kind: 'carrom',
  min: 2,
  max: 4,
  turnMs: 35_000,
  init(players) {
    const n = players.length;
    return {
      players: [...players],
      sides: sidesFor(n),
      teams: n === 3 ? [null, null, null] : players.map((_, i) => (i % 2 === 0 ? 'w' : 'b')),
      coins: initialCoins(),
      turn: 0,
      scores: players.map(() => 0),
      shotSeq: 0,
      shot: null,
      over: null,
    };
  },
  players: (s) => s.players,
  act(s, uid, a) {
    if (s.over) throw conflict('game_finished');
    const me = s.players.indexOf(uid);
    if (me < 0) throw forbidden('not_a_player');
    if (a.type === 'resign') {
      const rest = s.players.filter((_, i) => i !== me);
      s.over = { winner: s.players.length === 2 ? rest[0]! : null, reason: 'resign' };
      return;
    }
    if (a.type !== 'shoot') throw badRequest('invalid_action');
    if (s.turn !== me) throw forbidden('not_your_turn');
    const t = Number(a.x), ang = Number(a.angle), pw = Number(a.power);
    if (![t, ang, pw].every(Number.isFinite)) throw badRequest('invalid_shot');
    if (t < 0 || t > 1 || Math.abs(ang) > 1.45 || pw < 0 || pw > 1) throw badRequest('invalid_shot');

    const side = s.sides[me]!;
    // الإحداثيات من منظور اللاعب (جهته في الأسفل) ← إحداثيات اللوحة
    const startV = { x: BASE_X0 + t * (BASE_X1 - BASE_X0), y: BASE_Y };
    const start = rotPoint(startV.x, startV.y, side);
    if (s.coins.some((c) => c.alive && Math.hypot(c.x - start.x, c.y - start.y) < R_COIN + R_STRIKER)) throw conflict('striker_blocked');
    const speed = MIN_SPEED + pw * (MAX_SPEED - MIN_SPEED);
    const v = rotVec(Math.sin(ang) * speed, -Math.cos(ang) * speed, side);

    const r = simulate(s.coins, start, v.x, v.y);
    s.coins = r.final;
    s.shotSeq += 1;

    const team = s.teams[me]!;
    let gained = 0, retain = false;
    const rec: ShotRec['pocketed'] = [];
    const returned: number[] = [];
    for (const p of r.pocketed) {
      const c = s.coins.find((x) => x.id === p.id)!;
      let scored = 0;
      if (c.k === 'q') { scored = 3; retain = true; }
      else if (team === null || c.k === team) { scored = 1; retain = true; }
      else returned.push(c.id);
      gained += scored;
      rec.push({ id: c.id, k: c.k, pocket: p.pocket, f: p.f, scored });
    }
    const foul = r.strikerPocketed;
    s.scores[me] = Math.max(0, s.scores[me]! + gained - (foul ? 1 : 0));
    if (foul) retain = false;
    for (const id of returned) {
      const c = s.coins.find((x) => x.id === id)!;
      const spot = freeSpot(s.coins);
      c.x = spot.x; c.y = spot.y; c.alive = true;
    }
    s.shot = { seq: s.shotSeq, by: me, side, start, ids: r.ids, frames: r.frames, events: r.events, pocketed: rec, foul, returned };
    if (!retain) s.turn = (s.turn + 1) % s.players.length;
    settle(s);
  },
  // انتهاء المهلة = تخطّي الدور فقط
  timeout(s) {
    if (s.over) return;
    s.turn = (s.turn + 1) % s.players.length;
  },
  finished: (s) => s.over !== null,
  winner: (s) => s.over?.winner ?? null,
  view(s, viewer, opts) {
    const me = s.players.indexOf(viewer);
    const sh = s.shot;
    const sinceSeq = typeof opts?.seq === 'number' ? opts.seq : -1;
    return {
      players: s.players,
      sides: s.sides,
      teams: s.teams,
      you: me,
      mySide: me >= 0 ? s.sides[me] : 0,
      turn: s.turn,
      turnUid: s.over ? null : s.players[s.turn],
      scores: s.scores,
      teamScores: s.players.map((_, i) => teamScore(s, i)),
      coins: s.coins.filter((c) => c.alive).map((c) => ({ id: c.id, k: c.k, x: Math.round(c.x * 10) / 10, y: Math.round(c.y * 10) / 10 })),
      left: { q: s.coins.filter((c) => c.alive && c.k === 'q').length, w: s.coins.filter((c) => c.alive && c.k === 'w').length, b: s.coins.filter((c) => c.alive && c.k === 'b').length },
      shotSeq: s.shotSeq,
      // اللقطات الثقيلة تُرسل فقط لمن لم يشاهد هذه الضربة بعد
      shot: sh ? (sh.seq > sinceSeq ? sh : { ...sh, frames: [], ids: [], events: [] }) : null,
      geo: { board: BOARD, rCoin: R_COIN, rStriker: R_STRIKER, rPocket: R_POCKET, baseY: BASE_Y, x0: BASE_X0, x1: BASE_X1, pockets: POCKETS },
      over: s.over,
      winnerUid: s.over?.winner ?? null,
    };
  },
};
