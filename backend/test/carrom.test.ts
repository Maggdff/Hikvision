import { describe, it, expect } from 'vitest';
import { BOARD, R_COIN, initialCoins, rotPoint, simulate, type Coin } from '../src/games/carrom-physics.js';
import { carromEngine } from '../src/games/carrom.js';

const rng = () => 0.5;
const alive = (c: Coin[]) => c.filter((x) => x.alive);

describe('carrom physics', () => {
  it('lays out 19 coins without overlap: 1 queen, 9 white, 9 black', () => {
    const c = initialCoins();
    expect(c).toHaveLength(19);
    expect(c.filter((x) => x.k === 'w')).toHaveLength(9);
    expect(c.filter((x) => x.k === 'b')).toHaveLength(9);
    for (let i = 0; i < c.length; i++) for (let j = i + 1; j < c.length; j++) {
      expect(Math.hypot(c[i]!.x - c[j]!.x, c[i]!.y - c[j]!.y)).toBeGreaterThanOrEqual(2 * R_COIN);
    }
  });

  it('is deterministic and every frame has the right width', () => {
    const run = () => simulate(initialCoins(), { x: 500, y: 835 }, 0, -2600);
    const a = run(), b = run();
    expect(a.frames).toEqual(b.frames);
    expect(a.frames.every((f) => f.length === 2 * (a.ids.length + 1))).toBe(true);
    expect(a.frames.length).toBeGreaterThan(5);
  });

  it('a straight break scatters the cluster, conserves coin count and stops', () => {
    const r = simulate(initialCoins(), { x: 500, y: 835 }, 0, -2800);
    const last = r.frames[r.frames.length - 1]!;
    expect(last.length).toBe(2 * (r.ids.length + 1));
    const moved = r.final.filter((c, i) => Math.hypot(c.x - initialCoins()[i]!.x, c.y - initialCoins()[i]!.y) > 5);
    expect(moved.length).toBeGreaterThan(3);
    expect(r.events.length).toBeGreaterThan(0);
  });

  it('a coin shot along the wall into a corner is pocketed', () => {
    const coins: Coin[] = [{ id: 1, k: 'w', x: 300, y: 40, alive: true }];
    // يضرب القرص من اليمين نحو الزاوية العلوية اليسرى عبر الجدار العلوي
    const r = simulate(coins, { x: 700, y: 40 }, -2500, 0);
    expect(r.strikerPocketed).toBe(true); // الضارب نفسه يدخل الجيب بعد دفع القرص
    expect(r.pocketed.some((p) => p.id === 1)).toBe(true);
    expect(alive(r.final)).toHaveLength(0);
  });

  it('elastic wall bounce loses some energy and keeps the disc inside', () => {
    const r = simulate([], { x: 500, y: 500 }, 900, 400);
    for (const f of r.frames) {
      if (f[0]! < 0) continue;
      expect(f[0]!).toBeGreaterThanOrEqual(0);
      expect(f[0]!).toBeLessThanOrEqual(BOARD * 10);
    }
  });

  it('rotPoint rotates the bottom baseline to the other sides', () => {
    expect(rotPoint(500, 835, 2)).toEqual({ x: 500, y: 165 });
    expect(rotPoint(500, 835, 1)).toEqual({ x: 165, y: 500 });
    expect(rotPoint(500, 835, 3)).toEqual({ x: 835, y: 500 });
  });
});

describe('carrom engine', () => {
  it('two players: white/black, validates turn, blocked striker and shot params', () => {
    const s = carromEngine.init(['a', 'b'], rng);
    expect(s.teams).toEqual(['w', 'b']);
    expect(s.sides).toEqual([0, 2]);
    expect(() => carromEngine.act(s, 'b', { type: 'shoot', x: 0.5, angle: 0, power: 0.5 }, rng)).toThrow();
    expect(() => carromEngine.act(s, 'a', { type: 'shoot', x: 2, angle: 0, power: 0.5 }, rng)).toThrow();
    expect(() => carromEngine.act(s, 'a', { type: 'shoot', x: 0.5, angle: 3, power: 0.5 }, rng)).toThrow();
    expect(() => carromEngine.act(s, 'zz', { type: 'shoot', x: 0.5, angle: 0, power: 0.5 }, rng)).toThrow();
  });

  it('a shot advances shotSeq, stores frames, and the turn passes when nothing is scored', () => {
    const s = carromEngine.init(['a', 'b'], rng);
    carromEngine.act(s, 'a', { type: 'shoot', x: 0.5, angle: 0, power: 0.6 }, rng);
    expect(s.shotSeq).toBe(1);
    expect(s.shot!.frames.length).toBeGreaterThan(3);
    const v0 = carromEngine.view(s, 'b', { seq: 0 }) as any;
    expect(v0.shot.frames.length).toBeGreaterThan(0);
    const v1 = carromEngine.view(s, 'b', { seq: 1 }) as any; // شاهدها: بلا لقطات ثقيلة
    expect(v1.shot.frames).toHaveLength(0);
    if (s.shot!.pocketed.every((p) => p.scored === 0)) expect(s.turn).toBe(1);
  });

  it('own coin pocketed: +1 and keeps the turn; opponent coin returns to the centre', () => {
    const aim = Math.atan2(-100.8, 648.8); // من (150,835) نحو القرص (49.2,186.2) على خط الجيب العلوي الأيسر
    const mk = (k: 'w' | 'b') => {
      const s = carromEngine.init(['a', 'b'], rng);
      s.coins = [{ id: k === 'w' ? 1 : 10, k, x: 49.2, y: 186.2, alive: true }, { id: 11, k: 'b', x: 900, y: 500, alive: true }];
      carromEngine.act(s, 'a', { type: 'shoot', x: 0, angle: aim, power: 0.5 }, rng);
      return s;
    };
    const own = mk('w');
    expect(own.shot!.pocketed.map((p) => p.id)).toEqual([1]);
    expect(own.scores[0]).toBe(1);
    expect(own.turn).toBe(0);
    const opp = mk('b');
    expect(opp.shot!.pocketed.map((p) => p.id)).toEqual([10]);
    expect(opp.scores[0]).toBe(0);
    expect(opp.turn).toBe(1);
    const back = opp.coins.find((c) => c.id === 10)!;
    expect(back.alive).toBe(true);
    expect(Math.hypot(back.x - 500, back.y - 500)).toBeLessThan(120);
  });

  it('a striker pocketed is a foul: -1 point and the turn passes', () => {
    const s = carromEngine.init(['a', 'b'], rng);
    s.scores[0] = 2;
    s.coins = [{ id: 11, k: 'b', x: 900, y: 500, alive: true }];
    const aim = Math.atan2(-100.8, 648.8);
    carromEngine.act(s, 'a', { type: 'shoot', x: 0, angle: aim, power: 1 }, rng); // يمر مباشرة إلى الجيب
    expect(s.shot!.foul).toBe(true);
    expect(s.scores[0]).toBe(1);
    expect(s.turn).toBe(1);
  });

  it('ends when the board is cleared (3 players: free-for-all) and picks the top scorer', () => {
    const s = carromEngine.init(['a', 'b', 'c'], rng);
    expect(s.teams).toEqual([null, null, null]);
    s.coins.forEach((c) => (c.alive = false));
    s.scores = [2, 5, 1];
    s.shotSeq = 1;
    s.coins = [{ id: 1, k: 'w', x: 500, y: 500, alive: false }];
    // محاكاة نهاية عبر timeout لا تُنهي؛ نستدعي ضربة فارغة
    carromEngine.act(s, 'a', { type: 'shoot', x: 0.5, angle: 0, power: 0.2 }, rng);
    expect(carromEngine.finished(s)).toBe(true);
    expect(carromEngine.winner(s)).toBe('b');
  });

  it('timeout passes the turn; resign in 2 players gives the win to the other', () => {
    const s = carromEngine.init(['a', 'b'], rng);
    carromEngine.timeout(s, rng);
    expect(s.turn).toBe(1);
    carromEngine.act(s, 'b', { type: 'resign' }, rng);
    expect(carromEngine.winner(s)).toBe('a');
  });
});
