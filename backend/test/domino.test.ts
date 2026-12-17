import { describe, expect, it } from 'vitest';
import { dominoEngine as game, type DominoState } from '../src/games/domino.js';

function table(hands: string[][], stock: string[] = [], chain = ['12']): DominoState {
  return { players: ['a', 'b'], hands, stock, chain, turn: 0, passes: 0, result: null, winner: null };
}

describe('draw dominoes', () => {
  it.each([2, 3, 4])('deals seven distinct tiles per player at a table of %i', n => {
    const state = game.init(['a', 'b', 'c', 'd'].slice(0, n), () => .35);
    expect(state.hands.map(h => h.length)).toEqual(Array(n).fill(7));
    expect(new Set([...state.hands.flat(), ...state.stock]).size).toBe(28);
    expect(game.view(state, 'guest').hand).toEqual([]);
    expect(Object.keys(game.view(state, 'a').players[1]).sort()).toEqual(['count', 'uid']);
    expect(game.view(state, 'a').hand.map(t => t.tile)).toEqual(state.hands[0]);
  });

  it('orients tiles on both ends and recognizes the first empty hand', () => {
    const s = table([['13', '66'], ['02']]);
    game.act(s, 'a', {type: 'play', tile: '13', side: 'left'});
    expect(s.chain).toEqual(['31', '12']);
    game.act(s, 'b', {type: 'play', tile: '02', side: 'right'});
    expect(s.chain).toEqual(['31', '12', '20']);
    expect(game.winner(s)).toBe('b');
    expect(game.view(s, 'a').turnUid).toBeNull();
  });

  it('rejects illegal actions without changing the state', () => {
    const s = table([['11', '05'], ['25']], ['46']);
    const before = structuredClone(s);
    for (const action of [{type: 'play', tile: '25', side: 'right'}, {type: 'play', tile: '11', side: 'right'},
      {type: 'draw'}, {type: 'pass'}, {type: 'play', tile: '05', side: 'outside'}]) {
      expect(() => game.act(s, 'a', action)).toThrow();
    }
    expect(() => game.act(s, 'b', {type: 'draw'})).toThrow('not_your_turn');
    expect(s).toEqual(before);
  });

  it('draws until a tile fits and passes only after the stock is exhausted', () => {
    const s = table([['66'], ['44']], ['02', '33']);
    expect(() => game.act(s, 'a', {type: 'pass'})).toThrow('draw_first');
    game.act(s, 'a', {type: 'draw'});
    game.act(s, 'a', {type: 'draw'});
    expect(game.view(s, 'a').hand.at(-1)).toMatchObject({tile: '02', sides: ['right']});
    game.act(s, 'a', {type: 'play', tile: '02', side: 'right'});
    expect(game.view(s, 'b').canPass).toBe(true);
    game.act(s, 'b', {type: 'pass'});
    game.act(s, 'a', {type: 'pass'});
    expect(s).toMatchObject({result: 'blocked', winner: 'b'});
  });

  it('allows a tie at equal pip totals on a blocked table', () => {
    const s = table([['06'], ['33']]);
    game.timeout(s);
    game.timeout(s);
    expect(s).toMatchObject({result: 'blocked', winner: null});
  });

  it('completes 300 seeded games, conserving tiles and matching every adjacent end', () => {
    for (let seed = 1; seed <= 300; seed++) {
      let value = seed;
      const rng = () => ((value = (Math.imul(value, 1664525) + 1013904223) >>> 0) / 2 ** 32);
      const s = game.init(['a', 'b', 'c', 'd'].slice(0, 2 + seed % 3), rng);
      for (let turns = 0; !game.finished(s) && turns < 120; turns++) game.timeout(s);
      expect(game.finished(s)).toBe(true);
      const tiles = [...s.hands.flat(), ...s.stock, ...s.chain].map(t => t.split('').sort().join(''));
      expect(tiles).toHaveLength(28);
      expect(new Set(tiles).size).toBe(28);
      expect(s.chain.slice(1).every((t, i) => s.chain[i][1] === t[0])).toBe(true);
    }
  });
});
