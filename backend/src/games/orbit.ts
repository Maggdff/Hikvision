import { badRequest, conflict, forbidden } from '../errors.js';
import type { GameEngine } from './engine.js';

type Move = 'drop' | 'pull';
export interface OrbitState {
  players: string[];
  columns: number[][];
  pull: boolean[];
  turn: number;
  moves: number;
  last: { type: Move; column: number; side: number } | null;
  lines: number[];
  result: 'line' | 'draw' | 'resign' | 'timeout' | null;
  winner: string | null;
}

// A cell number is row * 7 + column, starting at the bottom left.
// Pulling the bottom gem can give the other player a line, or finish both.
function settle(s: OrbitState) {
  const winners = new Set<number>();
  const cells = new Set<number>();
  for (const [x, column] of s.columns.entries()) {
    for (const [y, side] of column.entries()) {
      for (const [dx, dy] of [[0,1], [1,0], [1,1], [1,-1]] as const) {
        const line = [0,1,2,3].map(i => [x + i * dx, y + i * dy] as const);
        if (line.every(([c,r]) => s.columns[c]?.[r] === side)) {
          winners.add(side);
          for (const [c,r] of line) cells.add(r * 7 + c);
        }
      }
    }
  }
  s.lines = [...cells];
  if (winners.size === 1) {
    s.result = 'line';
    s.winner = s.players[[...winners][0]!]!;
  } else if (winners.size > 1 || s.columns.every(c => c.length === 6)) {
    s.result = 'draw';
  } else {
    s.turn = 1 - s.turn;
  }
}

export const orbitEngine: GameEngine<OrbitState> = {
  kind: 'orbit', min: 2, max: 2, turnMs: 35_000,
  init(players, rng) {
    if (players.length !== 2 || players[0] === players[1]) throw badRequest('invalid_player_count');
    return { players: [...players], columns: Array.from({length:7}, () => []), pull: [true,true],
      turn: rng() < .5 ? 0 : 1, moves: 0, last: null, lines: [], result: null, winner: null };
  },
  players: s => s.players,
  finished: s => s.result !== null,
  winner: s => s.winner,
  act(s,uid,action) {
    if (s.result) throw conflict('game_not_playing');
    const side = s.players.indexOf(uid);
    if (side < 0) throw forbidden('not_a_player');
    const {type,column} = action;
    if (type === 'resign') {
      s.result = 'resign';
      s.winner = s.players[1-side]!;
      return;
    }
    if (s.turn !== side) throw forbidden('not_your_turn');
    if (typeof column !== 'number' || !Number.isInteger(column) || column<0 || column>=7 ||
        (type !== 'drop' && type !== 'pull')) throw badRequest('invalid_move');
    const stack = s.columns[column]!;
    if (type === 'drop') {
      if (stack.length >= 6) throw conflict('illegal_move');
      stack.push(side);
    } else {
      if (!s.pull[side] || stack[0] !== side) throw conflict('illegal_move');
      s.pull[side] = false;
      stack.shift();
    }
    s.last = {type,column,side};
    s.moves++;
    settle(s);
  },
  timeout(s) {
    if (s.result) return;
    s.result = 'timeout';
    s.winner = s.players[1-s.turn]!;
  },
  view(s) {
    return { players:s.players, columns:s.columns, pull:s.pull, turnUid:s.result ? null : s.players[s.turn],
      moves:s.moves, last:s.last, lines:s.lines, result:s.result, winnerUid:s.winner };
  },
};
