import { describe, it, expect } from 'vitest';
import * as uno from '../src/games/uno.js';
import type { Card, UnoState } from '../src/games/uno.js';

const seeded = (seed = 1) => () => { seed = (seed * 1664525 + 1013904223) % 4294967296; return seed / 4294967296; };
const c = (col: Card['c'], v: string): Card => ({ c: col, v });

function state(over: Partial<UnoState> & { hands: Record<string, Card[]> }): UnoState {
  const order = over.order ?? Object.keys(over.hands);
  return {
    deck: [c('B', '1'), c('B', '2'), c('B', '3'), c('B', '4'), c('B', '5'), c('B', '6'), c('B', '7'), c('B', '8')],
    discard: [c('R', '5')], order, turn: 0, dir: 1, color: 'R', drawn: false, winner: null, last: null, ...over,
  };
}

describe('UNO engine', () => {
  it('builds the standard 108-card deck', () => {
    const d = uno.buildDeck();
    expect(d).toHaveLength(108);
    expect(d.filter((x) => x.c === 'W')).toHaveLength(8);
    expect(d.filter((x) => x.v === '0')).toHaveLength(4);
    expect(d.filter((x) => x.c === 'R' && x.v === '7')).toHaveLength(2);
    expect(d.filter((x) => x.v === 'D')).toHaveLength(8);
  });

  it('deals 7 cards each, starts on a number card, and conserves all 108 cards', () => {
    for (const seed of [1, 2, 3, 4, 5, 6, 7, 8]) {
      const s = uno.newGame(['a', 'b', 'c'], seeded(seed));
      for (const p of ['a', 'b', 'c']) expect(s.hands[p]).toHaveLength(7);
      expect(/^[0-9]$/.test(s.discard[0]!.v)).toBe(true);
      expect(s.color).toBe(s.discard[0]!.c);
      const total = s.deck.length + s.discard.length + 21;
      expect(total).toBe(108);
    }
    expect(() => uno.newGame(['a'])).toThrow();
    expect(() => uno.newGame(['a', 'b', 'c', 'd', 'e', 'f', 'g'])).toThrow();
  });

  it('only the player on turn may act; unplayable cards are refused', () => {
    const s = state({ hands: { a: [c('G', '9'), c('R', '2')], b: [c('R', '1')] } });
    expect(() => uno.play(s, 'b', 0, null)).toThrow(/not_your_turn/);
    expect(() => uno.play(s, 'a', 0, null)).toThrow(/card_not_playable/);
    expect(() => uno.play(s, 'a', 9, null)).toThrow(/invalid_card/);
    uno.play(s, 'a', 1, null); // نفس اللون
    expect(s.turn).toBe(1);
    expect(s.discard.at(-1)).toEqual(c('R', '2'));
  });

  it('matches by number across colors and changes the active color', () => {
    const s = state({ hands: { a: [c('G', '5'), c('B', '1')], b: [c('R', '1')] } });
    uno.play(s, 'a', 0, null);
    expect(s.color).toBe('G');
  });

  it('wild requires a valid color and sets it', () => {
    const s = state({ hands: { a: [c('W', 'W'), c('R', '1')], b: [c('R', '1')] } });
    expect(() => uno.play(s, 'a', 0, null)).toThrow(/color_required/);
    expect(() => uno.play(s, 'a', 0, 'X')).toThrow(/color_required/);
    uno.play(s, 'a', 0, 'B');
    expect(s.color).toBe('B');
    expect(s.turn).toBe(1);
  });

  it('skip jumps over the next player; reverse flips direction', () => {
    let s = state({ hands: { a: [c('R', 'S'), c('R', '1')], b: [c('R', '2')], c: [c('R', '3')] } });
    uno.play(s, 'a', 0, null);
    expect(uno.view(s, 'a').turnUid).toBe('c');
    s = state({ hands: { a: [c('R', 'R'), c('R', '1')], b: [c('R', '2')], c: [c('R', '3')] } });
    uno.play(s, 'a', 0, null);
    expect(s.dir).toBe(-1);
    expect(uno.view(s, 'a').turnUid).toBe('c');
  });

  it('with two players reverse and skip give the same player another turn', () => {
    for (const v of ['R', 'S']) {
      const s = state({ hands: { a: [c('R', v), c('R', '1')], b: [c('R', '2')] } });
      uno.play(s, 'a', 0, null);
      expect(uno.view(s, 'a').turnUid).toBe('a');
    }
  });

  it('draw two and wild four make the next player draw and lose the turn', () => {
    let s = state({ hands: { a: [c('R', 'D'), c('R', '1')], b: [c('R', '2')], c: [c('R', '3')] } });
    uno.play(s, 'a', 0, null);
    expect(s.hands.b).toHaveLength(3);
    expect(uno.view(s, 'a').turnUid).toBe('c');
    s = state({ hands: { a: [c('W', 'F'), c('R', '1')], b: [c('R', '2')], c: [c('R', '3')] } });
    uno.play(s, 'a', 0, 'G');
    expect(s.hands.b).toHaveLength(5);
    expect(s.color).toBe('G');
    expect(uno.view(s, 'a').turnUid).toBe('c');
  });

  it('emptying the hand wins and ends turns', () => {
    const s = state({ hands: { a: [c('R', '9')], b: [c('R', '1')] } });
    uno.play(s, 'a', 0, null);
    expect(s.winner).toBe('a');
    expect(uno.view(s, 'b').turnUid).toBeNull();
    expect(() => uno.draw(s, 'b')).toThrow(/game_finished/);
  });

  it('draw: playable drawn card may be played or passed; otherwise the turn ends', () => {
    let s = state({ hands: { a: [c('G', '9')], b: [c('R', '1')] }, deck: [c('B', '3'), c('R', '8')] });
    uno.draw(s, 'a'); // يسحب R8 وهي قابلة للعب
    expect(s.drawn).toBe(true);
    expect(s.turn).toBe(0);
    expect(() => uno.draw(s, 'a')).toThrow(/already_drew/);
    expect(() => uno.play(s, 'a', 0, null)).toThrow(/only_drawn_card/);
    uno.pass(s, 'a');
    expect(s.turn).toBe(1);
    expect(s.drawn).toBe(false);
    s = state({ hands: { a: [c('G', '9')], b: [c('R', '1')] }, deck: [c('B', '3')] });
    uno.draw(s, 'a'); // B3 غير قابلة للعب: ينتهي الدور
    expect(s.turn).toBe(1);
    expect(() => uno.pass(s, 'b')).toThrow(/draw_first/);
  });

  it('reshuffles the discard pile when the deck runs out, keeping the top card', () => {
    const s = state({ hands: { a: [c('G', '9')], b: [c('R', '1')] }, deck: [], discard: [c('R', '1'), c('B', '2'), c('R', '5')] });
    uno.draw(s, 'a', seeded(3));
    expect(s.discard).toEqual([c('R', '5')]);
    expect(s.hands.a).toHaveLength(2);
    expect(s.deck.length).toBe(1);
  });

  it('autoPlay (timeout) draws and passes without ever playing a card', () => {
    const s = state({ hands: { a: [c('G', '9')], b: [c('R', '1')] }, deck: [c('R', '8')] });
    uno.autoPlay(s);
    expect(s.hands.a).toHaveLength(2);
    expect(s.turn).toBe(1);
    expect(s.drawn).toBe(false);
    expect(s.last?.kind).toBe('auto');
  });

  it('view hides opponents\' cards', () => {
    const s = state({ hands: { a: [c('G', '9')], b: [c('R', '1'), c('R', '2')] } });
    const v = uno.view(s, 'a');
    expect(JSON.stringify(v)).not.toContain('"R","v":"2"');
    expect(v.players).toEqual([{ uid: 'a', cards: 1 }, { uid: 'b', cards: 2 }]);
    expect(v.you?.hand).toHaveLength(1);
    expect(uno.view(s, 'spectator').you).toBeNull();
  });

  it('a full random game between 4 bots always terminates with a winner and conserves cards', () => {
    const rng = seeded(42);
    const s = uno.newGame(['a', 'b', 'c', 'd'], rng);
    for (let i = 0; i < 5000 && !s.winner; i++) {
      const uid = s.order[s.turn]!;
      const hand = s.hands[uid]!;
      const idx = hand.findIndex((x) => uno.playable(s, x) && (!s.drawn || hand.indexOf(x) === hand.length - 1));
      if (idx >= 0 && (!s.drawn || idx === hand.length - 1)) {
        uno.play(s, uid, idx, hand[idx]!.c === 'W' ? 'G' : null, rng);
      } else if (s.drawn) {
        uno.pass(s, uid);
      } else {
        uno.draw(s, uid, rng);
      }
      const total = s.deck.length + s.discard.length + Object.values(s.hands).reduce((n, h) => n + h.length, 0);
      expect(total).toBe(108);
    }
    expect(s.winner).not.toBeNull();
  });
});
