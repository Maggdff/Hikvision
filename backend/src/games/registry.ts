import type { GameEngine } from './engine.js';
import { chessEngine } from './chess.js';
import { catEngine } from './cat.js';
import { wheelEngine } from './wheel.js';
import { carromEngine } from './carrom.js';
import { unoEngine } from './uno-engine.js';

export const ENGINES: Record<string, GameEngine<any>> = {
  uno: unoEngine,
  chess: chessEngine,
  wheel: wheelEngine,
  cat: catEngine,
  carrom: carromEngine,
};
