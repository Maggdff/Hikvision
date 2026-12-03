import type { Rng } from './uno.js';

/** واجهة موحّدة لمحركات الألعاب: الخادم حَكَم، والحالة JSON قابلة للتخزين في Postgres. */
export interface GameEngine<S = unknown> {
  readonly kind: string;
  readonly min: number;
  readonly max: number;
  /** مهلة الدور بالمللي ثانية؛ عند انتهائها يُستدعى timeout. */
  readonly turnMs: number;
  init(players: string[], rng: Rng): S;
  players(s: S): string[];
  /** تنفيذ حركة؛ يرمي HttpError عند المخالفة ولا يغيّر الحالة في تلك الحالة. */
  act(s: S, uid: string, action: Record<string, unknown>, rng: Rng): void;
  timeout(s: S, rng: Rng): void;
  finished(s: S): boolean;
  winner(s: S): string | null;
  /** عرض لمشاهد: لا يكشف ما يخفيه اللاعبون. */
  view(s: S, viewer: string, opts?: { seq?: number }): unknown;

  // ألعاب العملات: الخادم يحقن أرصدة المحفظة قبل كل حركة ويسوّي الدفتر بعد حسم الجولة.
  readonly usesCoins?: boolean;
  sync?(s: S, balances: Record<string, number>): void;
  settlements?(s: S, prevSeq: number): { uid: string; stake: number; payout: number }[];
  /** إبطال جولة لاعب عجز رصيده عند التسوية (سباق نادر): لا خصم ولا ربح. */
  voidPlayer?(s: S, uid: string): void;
}
