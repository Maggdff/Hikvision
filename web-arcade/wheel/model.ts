export type Segment = { readonly l: string; readonly k: "pts" | "x2" | "half" | "zero" };
export type Player = { readonly uid: string; readonly score: number; readonly name?: string };
export type Result = { readonly uid: string; readonly seg: number; readonly seq: number; readonly gained: number };
export type WheelBoardDTO = {
  readonly segments: readonly Segment[];
  readonly players: readonly Player[];
  readonly last: Result | null;
  readonly round: number;
  readonly rounds: number;
  readonly turnUid: string | null;
  readonly over: boolean;
  readonly winnerUid: string | null;
};
export type WheelGameDTO = {
  readonly id: string;
  readonly kind: "wheel";
  readonly status: "lobby" | "playing" | "finished" | "cancelled";
  readonly hostUid: string;
  readonly version: number;
  readonly serverTimeMs: number;
  readonly deadlineMs: number | null;
  readonly board: WheelBoardDTO | null;
};
export type WheelSnapshot = { readonly game: WheelGameDTO; readonly viewerUid: string; readonly connected: boolean };
export type WheelTransport = {
  subscribe(listener: (snapshot: WheelSnapshot) => void): () => void;
  spin(expectedVersion: number): Promise<unknown>;
  restart?(previousGameId: string): Promise<unknown>;
};
export type Motion = { readonly target: number; readonly revolutions: 0 | 5 };

function valid(x: WheelSnapshot): boolean {
  const g = x?.game;
  if (!g || g.kind !== "wheel" || typeof x.viewerUid !== "string" || typeof x.connected !== "boolean" ||
    typeof g.id !== "string" || !g.id || !Number.isSafeInteger(g.version) || g.version < 0 ||
    !Number.isFinite(g.serverTimeMs) || (g.deadlineMs !== null && !Number.isFinite(g.deadlineMs)) ||
    !["lobby","playing","finished","cancelled"].includes(g.status)) return false;
  if (!g.board) return g.status === "lobby" || g.status === "cancelled";
  const b = g.board;
  if (!Array.isArray(b.segments) || b.segments.length < 2 || b.segments.length > 24 ||
      !b.segments.every(s => s && typeof s.l === "string" && s.l.length < 12 && ["pts","x2","half","zero"].includes(s.k)) ||
      !Array.isArray(b.players) || b.players.length > 6 ||
      !b.players.every(p => p && typeof p.uid === "string" && Number.isSafeInteger(p.score)) ||
      !Number.isSafeInteger(b.round) || b.round < 1 ||
      !Number.isSafeInteger(b.rounds) || b.round > b.rounds) return false;
  const l = b.last;
  return l === null || !!l && typeof l.uid === "string" && Number.isSafeInteger(l.seq) && l.seq >= 1 &&
    Number.isSafeInteger(l.seg) && l.seg >= 0 && l.seg < b.segments.length && Number.isSafeInteger(l.gained);
}

export function targetTurns(seg: number, count: number, start: number): number {
  const want = -(seg + .5) / count;
  return want + Math.ceil(start + 5 - want);
}
export function segmentAtPointer(turns: number, count: number): number {
  return Math.floor((-turns - Math.floor(-turns)) * count);
}

export class WheelSession {
  snapshot: WheelSnapshot | null = null;
  motion: Motion = {target: 0, revolutions: 0};
  error: string | null = null;
  private pending: {id: string; version: number} | null = null;
  private retiredIds = new Set<string>();
  private listeners = new Set<() => void>();
  private unsubscribe: () => void;
  private spinAction: WheelTransport["spin"];

  constructor(transport: WheelTransport) {
    this.spinAction = transport.spin.bind(transport);
    this.unsubscribe = transport.subscribe(x => this.receive(x));
  }
  subscribe(listener: () => void): () => void {
    this.listeners.add(listener);
    listener();
    return () => { this.listeners.delete(listener); };
  }
  destroy(): void {
    this.unsubscribe();
    this.listeners.clear();
  }
  get locked(): boolean { return this.pending !== null; }

  private changed(): void { this.listeners.forEach(fn=>fn()); }
  private receive(next: WheelSnapshot): void {
    if (!valid(next)) return;
    const prior = this.snapshot;
    const game = next.game;
    const same = prior?.game.id === game.id;
    if (this.retiredIds.has(game.id) || (same && game.version < prior.game.version)) return;
    if (same && game.version === prior.game.version && game.serverTimeMs < prior.game.serverTimeMs) return;
    if (same && prior.game.board?.last && (!game.board?.last || game.board.last.seq < prior.game.board.last.seq) && game.status === "playing") return;
    if (!same && prior) {
      this.retiredIds.add(prior.game.id);
      if (this.retiredIds.size > 64) this.retiredIds.delete(this.retiredIds.values().next().value!);
    }
    this.snapshot = next;
    if (!same || (this.pending && game.version > this.pending.version)) {
      this.pending = null;
      this.error = null;
    }
    const last = game.board?.last;
    if (!same) {
      this.motion = {revolutions: 0, target: last ? -(last.seg + .5) / game.board!.segments.length : 0};
    } else if (last && last.seq > (prior.game.board?.last?.seq ?? 0)) {
      const count = game.board!.segments.length;
      const contiguous = next.connected && prior.connected && last.seq === (prior.game.board?.last?.seq ?? 0) + 1;
      this.motion = contiguous
        ? {revolutions: 5, target: targetTurns(last.seg, count, this.motion.target)}
        : {revolutions: 0, target: -(last.seg + .5) / count};
    }
    this.changed();
  }
  canSpin(serverNow: number): boolean {
    const x = this.snapshot, g = x?.game;
    return !!x?.connected && !this.pending && g?.status === "playing" && !!g.board && !g.board.over &&
      g.board.turnUid === x.viewerUid && g.deadlineMs !== null &&
      Number.isFinite(serverNow) && serverNow < g.deadlineMs;
  }
  async spin(serverNow: number): Promise<boolean> {
    if (!this.canSpin(serverNow) || !this.snapshot) return false;
    const { id, version } = this.snapshot.game;
    const pending = this.pending = { id, version };
    this.error = null;
    this.changed();
    try {
      await this.spinAction(version);
      return true; // the server snapshot, not request completion, unlocks the turn
    } catch (error) {
      if (this.pending === pending) {
        this.pending = null;
        this.error = error instanceof Error ? error.message : "request_failed";
        this.changed();
      }
      return false;
    }
  }
}
