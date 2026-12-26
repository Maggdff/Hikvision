import { Chess } from 'chess.js';
import { badRequest, conflict, forbidden } from '../errors.js';
import type { GameEngine } from './engine.js';

/**
 * الشطرنج: قواعد اللعبة من مكتبة chess.js (ترخيص BSD-2-Clause، Jeff Hlywa) — لا نعيد كتابة القواعد.
 * الحالة المخزّنة: اللاعبون وقائمة النقلات (SAN)؛ تُعاد اللعبة منها عند كل حركة فيشمل ذلك التكرار الثلاثي وقاعدة الخمسين.
 */
export interface ChessState {
  white: string;
  black: string;
  moves: string[];
  clocks?: {w:number;b:number};
  lastMove: { from: string; to: string; san: string } | null;
  drawOffer: string | null; // من عرض التعادل
  over: { winner: string | null; reason: 'checkmate' | 'stalemate' | 'draw' | 'resign' | 'timeout' | 'agreement' } | null;
}

export const CHESS_TIME=600_000;
export function chessBudget(s:ChessState){
  return s.clocks?.[s.moves.length%2?'b':'w']??CHESS_TIME;
}
// Debit only the color whose clock was running, regardless of who offered a draw.
export function chargeChess(s:ChessState,deadline:number,now:number){
  const side=s.moves.length%2?'b':'w';
  s.clocks??={w:CHESS_TIME,b:CHESS_TIME};
  s.clocks[side]=Math.max(0,Math.min(s.clocks[side],deadline-now));
}

const rebuild = (s: ChessState): Chess => {
  const g = new Chess();
  for (const m of s.moves) g.move(m);
  return g;
};

const colorOf = (s: ChessState, uid: string) => (uid === s.white ? 'w' : uid === s.black ? 'b' : null);

function checkEnd(s: ChessState, g: Chess) {
  if (g.isCheckmate()) s.over = { winner: g.turn() === 'w' ? s.black : s.white, reason: 'checkmate' };
  else if (g.isStalemate()) s.over = { winner: null, reason: 'stalemate' };
  else if (g.isDraw()) s.over = { winner: null, reason: 'draw' }; // مادة غير كافية، تكرار ثلاثي، قاعدة الخمسين
}

export const chessEngine: GameEngine<ChessState> = {
  kind: 'chess',
  min: 2,
  max: 2,
  turnMs: CHESS_TIME,
  init(players, rng) {
    const flip = rng() < 0.5;
    return { clocks:{w:CHESS_TIME,b:CHESS_TIME}, white: flip ? players[1]! : players[0]!, black: flip ? players[0]! : players[1]!, moves: [], lastMove: null, drawOffer: null, over: null };
  },
  players: (s) => [s.white, s.black],
  act(s, uid, a) {
    if (s.over) throw conflict('game_finished');
    const me = colorOf(s, uid);
    if (!me) throw forbidden('not_a_player');
    const g = rebuild(s);
    if (a.type === 'resign') {
      s.over = { winner: me === 'w' ? s.black : s.white, reason: 'resign' };
      return;
    }
    if (a.type === 'offerDraw') {
      s.drawOffer = uid;
      return;
    }
    if (a.type === 'acceptDraw') {
      if (!s.drawOffer || s.drawOffer === uid) throw conflict('no_draw_offer');
      s.over = { winner: null, reason: 'agreement' };
      return;
    }
    if (a.type !== 'move') throw badRequest('invalid_action');
    if (g.turn() !== me) throw forbidden('not_your_turn');
    const from = String(a.from ?? ''), to = String(a.to ?? '');
    if (!/^[a-h][1-8]$/.test(from) || !/^[a-h][1-8]$/.test(to)) throw badRequest('invalid_move');
    const promo = a.promotion === undefined ? undefined : String(a.promotion);
    if (promo !== undefined && !/^[qrbn]$/.test(promo)) throw badRequest('invalid_move');
    let mv;
    try {
      mv = g.move({ from, to, promotion: promo ?? 'q' });
    } catch {
      throw badRequest('illegal_move');
    }
    s.moves.push(mv.san);
    s.lastMove = { from: mv.from, to: mv.to, san: mv.san };
    s.drawOffer = null; // أي حركة تُسقط عرض التعادل
    checkEnd(s, g);
  },
  // انتهاء مهلة صاحب الدور = خسارة بالوقت
  timeout(s) {
    if (s.over) return;
    const g = rebuild(s);
    s.over = { winner: g.turn() === 'w' ? s.black : s.white, reason: 'timeout' };
  },
  finished: (s) => s.over !== null,
  winner: (s) => s.over?.winner ?? null,
  view(s, viewer) {
    const g = rebuild(s);
    const me = colorOf(s, viewer);
    const turn = g.turn();
    const legal: Record<string, string[]> = {};
    if (!s.over && me === turn) {
      for (const m of g.moves({ verbose: true })) (legal[m.from] ??= []).push(m.to);
    }
    return {
      clocks: s.clocks,
      fen: g.fen(),
      white: s.white,
      black: s.black,
      turn,
      turnUid: s.over ? null : turn === 'w' ? s.white : s.black,
      you: me,
      legal,
      inCheck: g.inCheck(),
      lastMove: s.lastMove,
      moveCount: s.moves.length,
      recent: s.moves.slice(-6),
      drawOfferBy: s.drawOffer,
      over: s.over,
      winnerUid: s.over?.winner ?? null,
    };
  },
};
