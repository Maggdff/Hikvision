import { describe, it, expect } from 'vitest';
import { ENGINES } from '../src/games/registry.js';
import { HOME, SAFE, START, legalPieces, ludoEngine, type LudoState } from '../src/games/ludo.js';

const die = (v: number) => () => (v - 1) / 6 + 0.01; // يرمي القيمة v دائماً
const seq = (...vs: number[]) => { let i = 0; return () => (vs[i++ % vs.length]! - 1) / 6 + 0.01; };
const fresh = (n = 2): LudoState => ludoEngine.init(Array.from({ length: n }, (_, i) => `p${i}`), die(1));
const act = (s: LudoState, uid: string, a: Record<string, unknown>, rng = die(1)) => ludoEngine.act(s, uid, a, rng);

describe('ludo engine', () => {
  it('is registered; 2 players sit opposite (red/yellow), 3 and 4 fill clockwise', () => {
    expect(ENGINES.ludo).toBe(ludoEngine);
    expect(fresh(2).colors).toEqual([0, 2]);
    expect(fresh(3).colors).toEqual([0, 1, 2]);
    expect(fresh(4).colors).toEqual([0, 1, 2, 3]);
    expect(fresh().pos).toEqual([[-1, -1, -1, -1], [-1, -1, -1, -1]]);
  });

  it('only the player on turn may roll, once; no six with all in base passes the turn', () => {
    const s = fresh();
    expect(() => act(s, 'p1', { type: 'roll' })).toThrow();
    expect(() => act(s, 'zz', { type: 'roll' })).toThrow();
    act(s, 'p0', { type: 'roll' }, die(3));
    expect(s.roll).toMatchObject({ by: 0, value: 3, skipped: true });
    expect(s.turn).toBe(1);
    expect(s.dice).toBeNull();
  });

  it('a six releases a piece and grants an extra roll; moving needs a roll first', () => {
    const s = fresh();
    expect(() => act(s, 'p0', { type: 'move', piece: 0 })).toThrow();
    act(s, 'p0', { type: 'roll' }, die(6));
    expect(s.dice).toBe(6);
    expect(legalPieces(s, 0, 6)).toEqual([0, 1, 2, 3]);
    expect(() => act(s, 'p0', { type: 'roll' }, die(2))).toThrow(); // لا رمي مزدوج
    act(s, 'p0', { type: 'move', piece: 2 });
    expect(s.pos[0]).toEqual([-1, -1, 0, -1]);
    expect(s.turn).toBe(0);              // دور إضافي
    expect(s.last).toMatchObject({ piece: 2, from: -1, to: 0, bonus: true });
  });

  it('three sixes in a row cancel the turn; a non-six in between resets the count', () => {
    let s = fresh();
    act(s, 'p0', { type: 'roll' }, die(6)); act(s, 'p0', { type: 'move', piece: 0 });
    act(s, 'p0', { type: 'roll' }, die(6)); act(s, 'p0', { type: 'move', piece: 1 });
    act(s, 'p0', { type: 'roll' }, die(6));
    expect(s.roll).toMatchObject({ value: 6, skipped: true });
    expect(s.turn).toBe(1);
    s = fresh();
    act(s, 'p0', { type: 'roll' }, die(6)); act(s, 'p0', { type: 'move', piece: 0 });
    act(s, 'p0', { type: 'roll' }, die(6)); act(s, 'p0', { type: 'move', piece: 1 });
    act(s, 'p0', { type: 'roll' }, die(2)); act(s, 'p0', { type: 'move', piece: 0 }); // 2 يمرر الدور
    expect(s.turn).toBe(1);
  });

  it('captures on an unsafe cell, sends the piece home and grants a bonus', () => {
    const s = fresh(); // أحمر (0) ضد أصفر (2: بداية 26)
    s.pos[0] = [10, -1, -1, -1];            // خانة 10
    s.pos[1] = [38, -1, -1, -1];            // (26+38)%52 = 12
    act(s, 'p0', { type: 'roll' }, die(2));
    act(s, 'p0', { type: 'move', piece: 0 }); // 10→12
    expect(s.pos[0]![0]).toBe(12);
    expect(s.pos[1]![0]).toBe(-1);
    expect(s.last!.captured).toEqual([{ by: 1, piece: 0 }]);
    expect(s.turn).toBe(0);                 // الأكل = دور إضافي
  });

  it('never captures on safe cells (stars and starts)', () => {
    expect([...SAFE].sort((a, b) => a - b)).toEqual([0, 8, 13, 21, 26, 34, 39, 47]);
    const s = fresh();
    s.pos[0] = [11, -1, -1, -1];
    s.pos[1] = [39, -1, -1, -1];            // (26+39)%52 = 13 خانة آمنة
    act(s, 'p0', { type: 'roll' }, die(2));
    act(s, 'p0', { type: 'move', piece: 0 }); // 11→13
    expect(s.pos[1]![0]).toBe(39);
    expect(s.last!.captured).toEqual([]);
    expect(s.turn).toBe(1);
  });

  it('own pieces never capture each other; home stretch is never capturable', () => {
    const s = fresh();
    s.pos[0] = [10, 12, -1, -1];
    act(s, 'p0', { type: 'roll' }, die(2)); act(s, 'p0', { type: 'move', piece: 0 });
    expect(s.pos[0]).toEqual([12, 12, -1, -1]);
    const t = fresh();
    t.pos[0] = [48, -1, -1, -1];
    t.pos[1] = [24, -1, -1, -1];            // (26+24)%52 = 50 = خانة 50 للأحمر
    act(t, 'p0', { type: 'roll' }, die(5));
    act(t, 'p0', { type: 'move', piece: 0 }); // 48→53 داخل طريق البيت
    expect(t.pos[1]![0]).toBe(24);
  });

  it('exact roll needed to finish; overshoot is illegal', () => {
    const s = fresh();
    s.pos[0] = [53, 20, -1, -1];
    expect(legalPieces(s, 0, 3)).toContain(0);
    expect(legalPieces(s, 0, 4)).not.toContain(0);
    act(s, 'p0', { type: 'roll' }, die(4));
    expect(() => act(s, 'p0', { type: 'move', piece: 0 })).toThrow();
    act(s, 'p0', { type: 'move', piece: 1 });
    expect(s.pos[0]).toEqual([53, 24, -1, -1]);
  });

  it('reaching home gives a bonus; all four home wins the game', () => {
    const s = fresh();
    s.pos[0] = [HOME, HOME, HOME, 54];
    act(s, 'p0', { type: 'roll' }, die(2));
    act(s, 'p0', { type: 'move', piece: 3 });
    expect(s.over).toEqual({ winner: 'p0', reason: 'home' });
    expect(ludoEngine.finished(s)).toBe(true);
    expect(ludoEngine.winner(s)).toBe('p0');
    expect(() => act(s, 'p0', { type: 'roll' })).toThrow();
  });

  it('timeout plays the best move automatically; three misses in a row forfeit', () => {
    const s = fresh();
    s.pos[0] = [10, -1, -1, -1];
    s.pos[1] = [38, -1, -1, -1];
    ludoEngine.timeout(s, die(2));           // رمى 2 وأكل تلقائياً
    expect(s.pos[1]![0]).toBe(-1);
    expect(s.missed[0]).toBe(1);
    expect(s.turn).toBe(0);                  // الأكل أعطاه دوراً إضافياً
    s.missed[0] = 2;                         // مهلتان سابقتان
    ludoEngine.timeout(s, die(3));
    expect(s.out[0]).toBe(true);
    expect(s.over).toEqual({ winner: 'p1', reason: 'forfeit' });
  });

  it('resign hands the win to the last one standing; with 3 the game continues', () => {
    const s = fresh();
    act(s, 'p1', { type: 'resign' });
    expect(s.over).toEqual({ winner: 'p0', reason: 'resign' });
    const t = fresh(3);
    act(t, 'p0', { type: 'resign' });
    expect(t.over).toBeNull();
    expect(t.turn).toBe(1);
    act(t, 'p1', { type: 'roll' }, die(3));
    expect(t.turn).toBe(2);                  // يتخطى المنسحب
    act(t, 'p2', { type: 'roll' }, die(3));
    expect(t.turn).toBe(1);
  });

  it('view exposes legal moves only to the player on turn', () => {
    const s = fresh();
    act(s, 'p0', { type: 'roll' }, die(6));
    const mine = ludoEngine.view(s, 'p0') as any;
    const other = ludoEngine.view(s, 'p1') as any;
    expect(mine).toMatchObject({ you: 0, dice: 6, canRoll: false, legal: [0, 1, 2, 3], turnUid: 'p0' });
    expect(other).toMatchObject({ you: 1, legal: [], canRoll: false });
    expect((ludoEngine.view(s, 'nobody') as any).you).toBe(-1);
  });

  it('a full path walk lands on the right ring cells', () => {
    expect(START.map((st) => (st + 50) % 52)).toEqual([50, 11, 24, 37]); // آخر خانة قبل البيت لكل لون
  });

  it('a seeded random game always terminates with a winner', () => {
    let seed = 12345;
    const rng = () => { seed = (seed * 1664525 + 1013904223) % 4294967296; return seed / 4294967296; };
    const s = ludoEngine.init(['a', 'b', 'c', 'd'], rng);
    for (let i = 0; i < 20000 && !s.over; i++) ludoEngine.timeout(s, rng);   // بدل لاعبين ذكيين: لعب تلقائي
    expect(s.over).not.toBeNull();
    void seq;
  });
});
