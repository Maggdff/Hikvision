import { badRequest } from '../errors.js';
import type { GameEngine } from './engine.js';
import * as uno from './uno.js';

export const unoEngine: GameEngine<uno.UnoState> = {
  kind: 'uno',
  min: uno.MIN_PLAYERS,
  max: uno.MAX_PLAYERS,
  turnMs: 40_000,
  init: (players, rng) => uno.newGame(players, rng),
  players: (s) => s.order,
  act(s, uid, a, rng) {
    if (a.type === 'play') uno.play(s, uid, Number(a.card), typeof a.color === 'string' ? a.color : null, rng);
    else if (a.type === 'draw') uno.draw(s, uid, rng);
    else if (a.type === 'pass') uno.pass(s, uid);
    else throw badRequest('invalid_action');
  },
  timeout: (s, rng) => uno.autoPlay(s, rng),
  finished: (s) => s.winner !== null,
  winner: (s) => s.winner,
  view: (s, viewer) => uno.view(s, viewer),
};
