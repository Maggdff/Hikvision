import { badRequest, conflict, forbidden } from '../errors.js';
import type { GameEngine } from './engine.js';
import { shuffle } from './uno.js';

type Side = 'left' | 'right';
// Each tile has two single-digit pips. Hands use canonical order, the chain uses board orientation.
export interface DominoState {
  players: string[];
  hands: string[][];
  stock: string[];
  chain: string[];
  turn: number;
  passes: number;
  result: 'empty' | 'blocked' | null;
  winner: string | null;
}

function ends(s: DominoState, tile: string): Side[] {
  if (!s.chain.length) return ['right'];
  const legal: Side[] = [];
  if (tile.includes(s.chain[0][0])) legal.push('left');
  if (tile.includes(s.chain[s.chain.length - 1][1])) legal.push('right');
  return legal;
}

function place(s: DominoState, tile: string, side: Side) {
  const hand = s.hands[s.turn];
  hand.splice(hand.indexOf(tile), 1);
  const reverse = tile[1] + tile[0];
  if (side === 'left') s.chain.unshift(tile[1] === s.chain[0][0] ? tile : reverse);
  else s.chain.push(!s.chain.length || tile[0] === s.chain[s.chain.length - 1][1] ? tile : reverse);
  s.passes = 0;
  if (hand.length === 0) {
    s.result = 'empty';
    s.winner = s.players[s.turn];
  }
  s.turn = (s.turn + 1) % s.players.length;
}

function pass(s: DominoState) {
  s.passes++;
  s.turn = (s.turn + 1) % s.players.length;
  if (s.passes < s.players.length) return;
  s.result = 'blocked';
  const sums = s.hands.map(hand => hand.reduce((sum, tile) => sum + Number(tile[0]) + Number(tile[1]), 0));
  const best = Math.min(...sums);
  if (sums.indexOf(best) === sums.lastIndexOf(best)) s.winner = s.players[sums.indexOf(best)];
}

export const dominoEngine = {
  kind: 'domino', min: 2, max: 4, turnMs: 30_000,
  init(players, rng): DominoState {
    if (players.length < 2 || players.length > 4) throw badRequest('invalid_player_count');
    const tiles: string[] = [];
    for (let a = 0; a <= 6; a++) {
      for (let b = a; b <= 6; b++) tiles.push(String(a) + String(b));
    }
    const stock = shuffle(tiles, rng);
    return { players: [...players], hands: players.map(() => stock.splice(0, 7)), stock, chain: [],
      turn: Math.floor(rng() * players.length), passes: 0, result: null, winner: null };
  },
  players: s => s.players,
  finished: s => s.result !== null,
  winner: s => s.winner,
  act(s, uid, action) {
    if (s.result) throw conflict('game_not_playing');
    if (uid !== s.players[s.turn]) throw forbidden('not_your_turn');
    const hand = s.hands[s.turn];
    if (action.type === 'play') {
      const { tile, side } = action;
      if (typeof tile !== 'string' || (side !== 'left' && side !== 'right')) throw badRequest('invalid_move');
      if (!hand.includes(tile) || !ends(s, tile).includes(side)) throw conflict('illegal_move');
      place(s, tile, side);
      return;
    }
    if (action.type !== 'draw' && action.type !== 'pass') throw badRequest('invalid_move');
    if (hand.some(tile => ends(s, tile).length)) throw conflict('play_available');
    if (action.type === 'pass') {
      if (s.stock.length) throw conflict('draw_first');
      pass(s);
    } else {
      if (!s.stock.length) throw conflict('stock_empty');
      hand.push(s.stock.pop()!);
    }
  },
  timeout(s) {
    if (s.result) return;
    const hand = s.hands[s.turn];
    let tile = hand.find(t => ends(s, t).length);
    while (!tile && s.stock.length) {
      const next = s.stock.pop()!;
      hand.push(next);
      if (ends(s, next).length) tile = next;
    }
    if (tile) place(s, tile, ends(s, tile)[0]);
    else pass(s);
  },
  view(s, viewer) {
    const seat = s.players.indexOf(viewer);
    const active = !s.result && seat === s.turn;
    const hand = seat < 0 ? [] : s.hands[seat].map(tile => ({ tile, sides: active ? ends(s, tile) : [] }));
    const stuck = active && hand.every(t => !t.sides.length);
    return { players: s.players.map((uid, i) => ({ uid, count: s.hands[i].length })),
      hand, chain: s.chain, stockCount: s.stock.length, turnUid: s.result ? null : s.players[s.turn],
      canDraw: stuck && s.stock.length > 0, canPass: stuck && !s.stock.length, result: s.result };
  },
} satisfies GameEngine<DominoState>;
