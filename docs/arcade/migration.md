# VoiceUp Arcade: staged migration (pilot)
Audited baseline: main at 8685d7d0763da73cec87f11cf0b7d58cdc6706c3. Do not use the older migration/vercel-staging branch as the source of game inventory. Railway, deployed builds, Flutter routes, and production databases are outside the pilot.

| Existing game | Rendering and parity | Preserve |
| --- | --- | --- |
| Wheel of Fortune | Responsive fast Canvas/SVG wheel; reveal only the server segment | Lobby/turns, scores and history |
| Orbit 4 | Interactive 2D orbit renderer | Private invitations, stale-version rejection, moves |
| Chess | Interactive 2D board with orientation, legal moves and promotion | Existing game IDs, clocks and private challenges |
| UNO | Interactive cards, transitions, draw/pass | Per-player hand, public discard and reconnect |
| Domino | Existing tile WebP/audio and 2D table | Private hand and challenges, version, results |
| Ludo | Existing board, token and dice assets | Legal turns, animation, match and final state |
| Carrom | Canvas/Pixi-style board with server simulation and shot playback | Authoritative physics, scores and timeouts |
| Greedy Cat | Public continuous table plus room version | Historical paid ledger remains read-only to arcade; free ledger must be independent |
| Golden Dragon | Recover V08.1 test client; keep V07 backup | Reuse animations/assets; replace guest identity with scoped game session |
| Lucky Fruit | Recover latest server client | Preserve selection/audio/tap behavior; use scoped sessions and idempotent ledger |
| Royal Gem Wheel | Recover TypeScript client and its independent assets | Remove local draws, do not trust localStorage as a balance |

## Delivery order and stop conditions
1. Add an opt-in authenticated metadata-only catalog and additive schema. Route disabled for ordinary deployment; no launch URLs, no games enabled, no legacy edits. Add SDK contract, one-use launch primitive and isolated Wheel pilot for development. Verify schema with disposable Postgres and test source-level opt-in.
2. Wire a single hosted staging game. The authenticated Flutter caller must obtain a short-lived single-use scoped grant server-side, then load only the game's exact allowlisted HTTPS origin in a pushed route. Exchange grant for a host-only game session, never exposing the Firebase ID token. Prevent third-party frames, navigation and media capture; keep the live room and its heartbeat mounted. Do not enable the route until physical microphone testing passes.
3. Keep existing PostgreSQL match IDs and authoritative rules. Project a private board per authenticated recipient over WSS; use versioned reconnect snapshots and a durable worker for expirations. Use the existing COIN ledger for authenticated balance reads; debit and settlement remain disabled in this pilot. Before any spending feature, enforce server deadlines and idempotency in the same ledger transaction. Keep the old ledger untouched and avoid importing mutable guest balances without a server-owned identity mapping.
4. Add Admin package ingestion quarantined off-origin, immutable artifact storage, review/promotion, scope checks, atomic rollback and audit. Only enable approved compatible releases; no operator result controls. Test private matches and two-player reconnect before each release.
5. Port games one by one, keep native fallback and monitor both versions. Verify responsive layouts plus live Firebase/LiveKit continuity, scoped live wallet reads without synthetic-fund migration, 2-client synchronization and release profiles on physical Android. 60 FPS is a target for capable hardware, not a simulated test result.

### Wallet direction confirmed later
All Arcade clients are intended to use VoiceUp's existing rechargeable COIN balance, not a second currency. The staged HTTPS gateway can read the existing COIN ledger for the current scoped session; it exposes no charge/payout route. Existing scores (e.g. Wheel of Fortune scores) and stored gameplay results are not automatically converted into spendable COIN. Do not load guest balances into the paid wallet. Before any debits or game awards are enabled, define each title's entry/reward rule, what players can withdraw/redeem, and permitted distribution markets. A wallet service must confirm the authorized user and amount, settle each round once, enforce server deadlines, prevent balance overdraw and reconcile concurrent stores/gifts/game debits in one ledger. Test all of it using fixtures, never player funds. Preserve Cat's legacy wallet history and semantics; keep the real COIN perimeter disabled until test and rollout approval.


### Second staged delivery
- All eight legacy games now have standalone Web clients. Chess, Orbit, UNO,
  Domino, Ludo, Carrom and Wheel attach to the shared authenticated gateway in
  the test configuration. The Cat client is explicitly practice-only and was
  tested against the existing isolated room engine; the global paid Cat table
  remains Native.
- Golden Dragon, Lucky Fruit and Royal Gem Wheel run with independent local
  sandbox servers and authoritative clocks/results. Those sandbox ledgers are
  not production shared COIN. None of the three is activated in the Flutter hub.
- The Flutter WebView is opt-in Android only and pushed above the existing
  playing table; the native game remains the fallback. The physical gate in
  app/tool/arcade_android_acceptance.md is required before enabling it.
- Admin can stage allowed offline packages, accept independently reviewed
  releases, enable/disable visibility, order entries and switch back to a
  previous verified version. Review packages are not executed by the admin.
- Deployment still needs reviewed artifact hosting for per-game HTTPS origins,
  explicit staging configuration, real Firebase/LiveKit testing, current SQL
  leader/worker and reconciliation checks, and approval of COIN entry/payout
  rules before any replacement of live native games.
