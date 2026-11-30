import { badRequest, conflict, forbidden } from '../errors.js';

export type Color = 'R' | 'Y' | 'G' | 'B';
/** c: اللون أو W للأسود. v: '0'..'9' أرقام، S تخطٍّ، R عكس، D سحب ورقتين، W جوكر لون، F جوكر +4. */
export interface Card { c: Color | 'W'; v: string }

export interface UnoState {
  deck: Card[];
  discard: Card[];
  hands: Record<string, Card[]>;
  order: string[];
  turn: number;
  dir: 1 | -1;
  color: Color;
  /** سحب اللاعب ورقة هذا الدور وهي قابلة للعب: له أن يلعبها أو يمرّر */
  drawn: boolean;
  winner: string | null;
  last: { uid: string; kind: 'play' | 'draw' | 'pass' | 'auto'; card?: Card; n?: number } | null;
}

export type Rng = () => number;
export const COLORS: Color[] = ['R', 'Y', 'G', 'B'];
export const MIN_PLAYERS = 2;
export const MAX_PLAYERS = 6;
export const HAND_SIZE = 7;

export function buildDeck(): Card[] {
  const d: Card[] = [];
  for (const c of COLORS) {
    d.push({ c, v: '0' });
    for (let n = 1; n <= 9; n++) for (let k = 0; k < 2; k++) d.push({ c, v: String(n) });
    for (const v of ['S', 'R', 'D']) for (let k = 0; k < 2; k++) d.push({ c, v });
  }
  for (let k = 0; k < 4; k++) { d.push({ c: 'W', v: 'W' }); d.push({ c: 'W', v: 'F' }); }
  return d;
}

export function shuffle<T>(a: T[], rng: Rng): T[] {
  const r = [...a];
  for (let i = r.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [r[i], r[j]] = [r[j]!, r[i]!];
  }
  return r;
}

export function newGame(players: string[], rng: Rng = Math.random): UnoState {
  if (players.length < MIN_PLAYERS || players.length > MAX_PLAYERS) throw badRequest('invalid_player_count');
  const deck = shuffle(buildDeck(), rng);
  const hands: Record<string, Card[]> = {};
  for (const p of players) hands[p] = [];
  for (let i = 0; i < HAND_SIZE; i++) for (const p of players) hands[p]!.push(deck.pop()!);
  // أول ورقة مكشوفة: رقمية فقط (لا أفعال ولا جوكر) لتجنب حالات خاصة عند البداية
  let top = deck.pop()!;
  const skipped: Card[] = [];
  while (top.c === 'W' || !/^[0-9]$/.test(top.v)) {
    skipped.push(top);
    top = deck.pop()!;
  }
  deck.push(...skipped);
  return { deck: shuffle(deck, rng), discard: [top], hands, order: [...players], turn: 0, dir: 1, color: top.c as Color, drawn: false, winner: null, last: null };
}

const top = (s: UnoState) => s.discard[s.discard.length - 1]!;
const cur = (s: UnoState) => s.order[s.turn]!;
const step = (s: UnoState, from: number, n = 1) => (((from + s.dir * n) % s.order.length) + s.order.length) % s.order.length;

export function playable(s: UnoState, c: Card): boolean {
  if (c.c === 'W') return true;
  return c.c === s.color || c.v === top(s).v;
}

function drawCards(s: UnoState, uid: string, n: number, rng: Rng): number {
  let got = 0;
  for (let i = 0; i < n; i++) {
    if (s.deck.length === 0) {
      // نعيد خلط كومة الرمي ما عدا الورقة العلوية
      const keep = s.discard.pop()!;
      s.deck = shuffle(s.discard, rng);
      s.discard = [keep];
      if (s.deck.length === 0) break;
    }
    s.hands[uid]!.push(s.deck.pop()!);
    got++;
  }
  return got;
}

function mustBeTurn(s: UnoState, uid: string) {
  if (s.winner) throw conflict('game_finished');
  if (cur(s) !== uid) throw forbidden('not_your_turn');
}

export function play(s: UnoState, uid: string, index: number, color: string | null, rng: Rng = Math.random): void {
  mustBeTurn(s, uid);
  const hand = s.hands[uid]!;
  if (!Number.isInteger(index) || index < 0 || index >= hand.length) throw badRequest('invalid_card');
  if (s.drawn && index !== hand.length - 1) throw badRequest('only_drawn_card');
  const card = hand[index]!;
  if (!playable(s, card)) throw badRequest('card_not_playable');
  let chosen: Color = card.c === 'W' ? 'R' : card.c;
  if (card.c === 'W') {
    if (!COLORS.includes(color as Color)) throw badRequest('color_required');
    chosen = color as Color;
  }
  hand.splice(index, 1);
  s.discard.push(card);
  s.color = chosen;
  s.drawn = false;
  s.last = { uid, kind: 'play', card };
  if (hand.length === 0) {
    s.winner = uid;
    return;
  }
  const n = s.order.length;
  let next = step(s, s.turn);
  if (card.v === 'R') {
    s.dir = (s.dir === 1 ? -1 : 1);
    // لاعبان: العكس يعمل كتخطٍّ فيلعب نفس اللاعب مجدداً
    next = n === 2 ? s.turn : step(s, s.turn);
  } else if (card.v === 'S') {
    next = step(s, s.turn, 2);
  } else if (card.v === 'D' || card.v === 'F') {
    const victim = s.order[next]!;
    drawCards(s, victim, card.v === 'D' ? 2 : 4, rng);
    next = step(s, s.turn, 2);
  }
  s.turn = next;
}

export function draw(s: UnoState, uid: string, rng: Rng = Math.random): void {
  mustBeTurn(s, uid);
  if (s.drawn) throw conflict('already_drew');
  const got = drawCards(s, uid, 1, rng);
  s.last = { uid, kind: 'draw', n: got };
  const hand = s.hands[uid]!;
  if (got === 1 && playable(s, hand[hand.length - 1]!)) {
    s.drawn = true; // له أن يلعبها أو يمرّر
  } else {
    s.turn = step(s, s.turn);
  }
}

export function pass(s: UnoState, uid: string): void {
  mustBeTurn(s, uid);
  if (!s.drawn) throw conflict('draw_first');
  s.drawn = false;
  s.last = { uid, kind: 'pass' };
  s.turn = step(s, s.turn);
}

/** عند انتهاء مهلة الدور: يسحب ورقة ويمرّر دوره. */
export function autoPlay(s: UnoState, rng: Rng = Math.random): void {
  const uid = cur(s);
  if (!s.drawn) draw(s, uid, rng);
  if (s.drawn) {
    s.drawn = false;
    s.turn = step(s, s.turn);
  }
  s.last = { uid, kind: 'auto' };
}

export interface UnoView {
  players: { uid: string; cards: number }[];
  top: Card;
  color: Color;
  turnUid: string | null;
  dir: 1 | -1;
  winnerUid: string | null;
  deckCount: number;
  last: UnoState['last'];
  you: { hand: Card[]; drawn: boolean; playable: boolean[] } | null;
}

/** عرض لمشاهد معيّن: أوراق الآخرين مخفية (أعدادها فقط). */
export function view(s: UnoState, viewer: string): UnoView {
  const mine = s.hands[viewer];
  return {
    players: s.order.map((uid) => ({ uid, cards: s.hands[uid]!.length })),
    top: top(s),
    color: s.color,
    turnUid: s.winner ? null : cur(s),
    dir: s.dir,
    winnerUid: s.winner,
    deckCount: s.deck.length,
    last: s.last,
    you: mine ? { hand: mine, drawn: s.drawn && cur(s) === viewer, playable: mine.map((c) => playable(s, c)) } : null,
  };
}
