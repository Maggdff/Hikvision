import type { GameEngine } from './engine.js';
import { chessEngine } from './chess.js';
import { wheelEngine } from './wheel.js';
import { unoEngine } from './uno-engine.js';

export const ENGINES: Record<string, GameEngine<any>> = {
  uno: unoEngine,
  chess: chessEngine,
  wheel: wheelEngine,
};
