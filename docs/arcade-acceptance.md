# VoiceUp Arcade — acceptance gates
Audited baseline: `8685d7d0763da73cec87f11cf0b7d58cdc6706c3`. The current pilot is local and metadata-only. It must not replace any Flutter game, operate against a live database, expose a launch URL, mutate real wallet coins, or change Railway or deployed services. This document is a test procedure, not a claim that later gates have passed.

## Local pilot checks
From a Git checkout with the baseline commit:
```sh
node --test tools/arcade-qa/guard.test.mjs
cd backend
npm ci
npm run typecheck
npm test
npm run build
```

The first command requires only Node and Git. It checks source boundaries, not HTTP, audio, wallet, database execution, or deployment state. The backend tests use fake identity/voice where specified. Existing PostgreSQL test suites are skipped without `TEST_DATABASE_URL` and **drop the public schema** when enabled. Never point them at any Railway, Neon, Vercel, shared staging, copied-user, or production DB. For a full run start a new PostgreSQL 16 instance with disposable storage and a dedicated test database bound to loopback only; export its URL as `TEST_DATABASE_URL` solely for `npm test`. Verify the host, port, database name and instance before executing. Report test skip counts, not just exit status. CI uses Node 22 and Flutter 3.27.4 (see workflow files). For additive migrations, re-run `node bundle-migrations.mjs` from the backend directory before comparing bundled SQL.

Flutter legacy baseline (from `app/`): `flutter pub get`, `flutter analyze --no-fatal-infos`, `flutter test`. Existing `tabletop_test.dart` and `orbit_test.dart` are parity fixtures, not WebView integration tests. No source guard proves Firebase/LiveKit operation.

## Release matrix
Record build SHA, game ID + immutable asset version, test accounts/environment, real devices and OS/WebView versions, date, result and evidence for each applicable row. A staging mobile emulation pass never substitutes for physical Android. Use exclusively disposable or synthetic accounts/points before consent to release.

| Gate | Procedure | Evidence required |
| --- | --- | --- |
| P0: opt-in | Build untouched runtime configuration; authenticated catalog returns 404. In explicit test configuration catalog requires auth, returns only eligible metadata, excludes private settings/URLs, disabled/hidden/wrong SDK/draft releases, sends no-store. | Source guard, HTTP integration results and tested schema constraints. No production config change. |
| P1: migration / ledger | Run frozen baseline then additive migration on a fresh disposable database; seed representative **synthetic** match records and paired ledger entries. Compare legacy row identity/count/values and per-user balance/audit sums before/after. Re-run migration to verify idempotency. Verify the same COIN balance via the scoped read contract; use paid-like synthetic ledger fixtures only. Do not add a separate spendable currency or migrate browser guest balances into COIN. | Before/after reconciliation with 0 lost/changed legacy rows or amounts; integrity constraints pass; no synthetic test run touches actual user data. |
| P2: identity / scope | Two distinct staged Firebase users open the same WebView game without a sign-in prompt. A reviewed, exact-origin, short-lived one-use handoff binds UID, release, game and room; normal expired/wrong-scope grants are denied, one record is consumed per grant. Verify the inspected WebView/network does not receive a Firebase ID token. Verify untrusted navigation and media permissions are denied and logout ends game session. | Redacted evidence for sign-in continuity, room isolation, expiration, rejection, and logout. Never log real tokens. |
| P3: authoritative game | Test primary play flow and illegal action handling, ties, timeouts, exact cutoff, result visibility, simultaneous joins, and reconnection for every applicable title. Use two real clients through the same staging endpoint, one native and one Web for reused engine, and switch background/network during a reveal. Continuous games open next rounds without players. UI may animate an outcome only after identical authoritative server decision. Where the approved game uses COIN in staging, repeat ordinary idempotent retries and verify exactly one effect. | Both clients match server game/round/version/winner and can recover snapshots; ledger balances reconcile, no duplicate payouts; private hand/state is only visible to correct authenticated player. |
| P4: release controls | In staging, upload approved bundle through restricted role, verify content digest and trusted isolated HTTPS origin, stage, review, promote, change listing order/visibility, atomically roll back to an existing verified release, then relaunch. Use prior version for active matches or drain before switching. Game operators must not have controls for winners or per-user outcomes. | Per-action role checks + audit log; routes and linked release pointers match reviewed states; package has no route to Admin secrets, wallet, or game-outcome controls. |
| P5: physical audio / lifecycle | On two physical Android devices using test accounts in one staged LiveKit room, keep device A speaking while B remains outside the game listening. Record pre-open room/track IDs. A opens game, interacts through a full round, returns, repeats three times, switches game audio and music, toggles mic, exercises back/foreground; repeat while A is listening and B speaks. Separately test Bluetooth when available, temporary network loss and app background policy. | Same active room and track across normal open/return, no navigation-induced reconnect, no mic permission prompt for game, no listener-observed interruption relative to control, and no unintentional mute/resubscribe. Expected network/background reconnects are logged separately with recovery timing. Keep captures synthetic and redact identifiers. |
| P6: visual / input | Capture comparable screenshots at 320/360/390/480 CSS px plus physical-device captures. Verify viewport fitting, RTL Arabic + 0–9 figures, safe areas, captions, touch controls, orientation changes, keyboard focus where applicable, reduced motion, independent sound/music, and offline/error/fallback states. | Screenshots/video and designer review compared against legacy version or approved game art, with no missing controls, clipping, or hit-region drift. |
| P7: frame performance | In profile/release on a low/mid physical Android and one capable handset, measure cold/warm launch and assets transferred. Capture 60 seconds idle and 60 seconds including reveals/turn motion; repeat for each game and three open/close cycles. Compare same device, room, battery/thermal state and network against pre-game baseline. Use profile frame timing/Perfetto and WebView trace or game renderer counters; avoid relying on JS RAF or emulation alone. | Device-model and refresh rate, median/p95 frame time and dropped frames, peak/recovered process memory, cold/warm bytes and startup time, game frame cadence, audio alongside. Target 60 FPS on capable hardware (16.7 ms frame budget at 60 Hz); document supported low-device budgets from measured baseline and require adaptive quality rather than accepting blank/missing interactions. |
| P8: rollout / rollback | Enable only for staged accounts/device cohort per game after preceding gates. Confirm existing Flutter builds still work, no room is disconnected, and stopping Web entry safely drains ongoing matches. Disable rollout or roll back the registry pointer, without reverting the additive schema or writing to legacy ledgers. | Signed test ledger and approval per game; no changes to Railway route, live service or existing app without explicit cutover. Preserve Flutter routes until replacement passes. |

For Android measurements, identify the package from the installed staging APK, not from a guess. Safely collect sample process memory with `adb shell dumpsys meminfo <staging-package>`, plus Perfetto frame/audio traces using authorized instrumented builds. Only enable WebView debugging on intentional test builds. Never collect real room speech or record credentials. Keep a brief evidence bundle beside the tested build, including remaining failures and steps to reproduce.

### Per-game fixtures to carry forward
| Game | Parity fixture |
| --- | --- |
| Chess | promotion, castling, checkmate, clock and board orientation |
| UNO | per-user hand, draw/pass, turn advancement, win and timeout |
| Domino | legal endpoints, private rack, empty-rack winner and rejoin |
| Ludo | roll/token legality and exact server-selected final board |
| Carrom | confirmed server shot, animation reconciliation, turn and score |
| Orbit 4 | rotated-state legal actions, version handling, privacy and four-in-a-row |
| Wheel of Fortune | server-supplied segment vs visual pointer; no local outcome; preserved turn/score |
| Greedy Cat | timed table and private variant; never map new Web stakes to legacy priced-wallet settlement |
| Lucky Fruit | eight independently animated fruits, authoritative spotlight, multi-pick/retap rule, sound/music toggles |
| Golden Dragon | flame targets exact authorized treasure; visual continuity and next round; preserve V07 baseline |
| Royal Gem Wheel | authoritative result, precise stop and wake/reconnect; no client-generated draws or points authority |
