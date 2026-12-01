import { describe, it, expect } from 'vitest';
import { catEngine as E, ITEMS, ROUNDS, START } from '../src/games/cat.js';

const at = (i: number) => () => (ITEMS.slice(0, i).reduce((a, b) => a + b.w, 0) + 0.5) / ITEMS.reduce((a, b) => a + b.w, 0);
const bet = (s: any, u: string, item: number, amount: number) => E.act(s, u, { type: 'bet', item, amount }, Math.random);

describe('greedy cat engine', () => {
  it('solo: multi-bets, win pays bet×m minus total bet, ready resolves', () => {
    const s = E.init(['A'], Math.random);
    bet(s, 'A', 1, 100); bet(s, 'A', 1, 100); bet(s, 'A', 4, 50); // 250 إجمالاً
    E.act(s, 'A', { type: 'ready' }, at(1)); // طماطم ×5 → 200*5-250 = +750
    expect(s.scores['A']).toBe(START + 750);
    expect(s.round).toBe(2);
    expect(s.history).toEqual([1]);
    expect((E.view(s, 'A') as any).log).toEqual([{ item: 1, round: 1, delta: 750 }]);
    bet(s, 'A', 0, 10);
    E.act(s, 'A', { type: 'ready' }, at(5)); // خسارة 10
    expect(s.scores['A']).toBe(START + 740);
    for (let i = 0; i < ROUNDS - 2; i++) E.act(s, 'A', { type: 'ready' }, at(0));
    expect(E.finished(s)).toBe(true);
    expect(E.winner(s)).toBe('A');
  });
  it('rejects overspend, bad chip, hides others\' bets; waits for all ready; timeout resolves', () => {
    const s = E.init(['A', 'B'], Math.random);
    expect(() => bet(s, 'A', 0, 7)).toThrow();
    expect(() => bet(s, 'A', 9, 10)).toThrow();
    for (let i = 0; i < 2; i++) bet(s, 'A', 0, 500);
    expect(() => bet(s, 'A', 0, 10)).toThrow(); // تجاوز الرصيد
    bet(s, 'B', 2, 100);
    E.act(s, 'A', { type: 'ready' }, at(0));
    expect(s.round).toBe(1);
    expect((E.view(s, 'B') as any).myBets[0]).toBe(0);
    E.act(s, 'B', { type: 'ready' }, at(0)); // دجاجة ×45
    expect(s.scores['A']).toBe(START + 1000 * 45 - 1000);
    expect(s.scores['B']).toBe(START - 100);
    E.timeout(s, at(3));
    expect(s.round).toBe(3);
    expect(() => E.act(s, 'Z', { type: 'clear' }, Math.random)).toThrow();
  });
});
