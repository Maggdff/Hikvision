import { describe, it, expect } from 'vitest';
import { wheelEngine as E, ROUNDS, SEGMENTS } from '../src/games/wheel.js';

describe('wheel engine', () => {
  it('plays full rounds in turn order, rejects out-of-turn, ends with a winner', () => {
    const rng = () => 0.05; // دائماً القطاع 0 (+10)
    const s = E.init(['A', 'B'], () => 0.99);
    const first = s.order[0]!, second = s.order[1]!;
    expect(() => E.act(s, second, { type: 'spin' }, rng)).toThrow();
    expect(() => E.act(s, 'Z', { type: 'spin' }, rng)).toThrow();
    for (let i = 0; i < 2 * ROUNDS; i++) E.act(s, s.order[i % 2]!, { type: 'spin' }, rng);
    expect(E.finished(s)).toBe(true);
    expect(E.winner(s)).toBeNull(); // تعادل 30-30
    expect(() => E.act(s, first, { type: 'spin' }, rng)).toThrow();
  });
  it('x2 / half / pts scoring and a clear winner', () => {
    const s = E.init(['A', 'B'], () => 0.99);
    const [a, b] = s.order as [string, string];
    const at = (i: number) => (i + 0.01) / SEGMENTS.length;
    E.act(s, a, { type: 'spin' }, () => at(8)); // +200
    E.act(s, b, { type: 'spin' }, () => at(2)); // +50
    E.act(s, a, { type: 'spin' }, () => at(3)); // ×2 = 400
    E.act(s, b, { type: 'spin' }, () => at(6)); // ½ = 25
    E.act(s, a, { type: 'spin' }, () => at(6)); // ½ = 200
    E.act(s, b, { type: 'spin' }, () => at(0)); // +10 = 35
    expect(s.scores[a]).toBe(200);
    expect(E.winner(s)).toBe(a);
    expect((E.view(s, a) as any).last.seg).toBe(0);
  });
  it('timeout spins for the player on turn', () => {
    const s = E.init(['A', 'B'], () => 0.99);
    const who = s.order[0]!;
    E.timeout(s, () => 0.3);
    expect(s.last?.uid).toBe(who);
    expect(s.spins).toBe(1);
  });
});
