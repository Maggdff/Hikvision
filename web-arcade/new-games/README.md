# VoiceUp – three imported games | isolated native-to-web rehearsal

**Runs locally; does not enable the games in the production registry.** Original Golden Dragon V08.1 Orb Review (2.5D dragon, palace and separate treasures), Lucky Fruit Server Exit (mechanical fruit board, independent fruit art and music), and the original Royal Gem Wheel art, separate layers and CSS are included. Dragon and Fruit retain their existing browser renderers. Royal now has a TypeScript browser renderer and server-only draw on a shared round clock; the former browser RNG, browser wallet, saved result history, and local payout were removed. Client storage for Royal is mute only. All three run without CDNs.

## Try it (disposable data only)

Use Python 3.11+ with `aiohttp==3.14.5`. From this directory:

```sh
python -m pip install -r requirements.txt
python preview.py --db-dir ./local-fixtures
```

Open the generated **single-use** link for the desired game and press enter. Each link lasts 5 minutes. No self-signup endpoint. The login form exchanges a scope-bound grant for a separate HttpOnly cookie; do not share launch links. Each game's art and HTTP + WebSocket transport use its own loopback origin. HTTP (rather than HTTPS) is a loopback rehearsal exception only. Practice balances are private test numbers, not the rechargeable VoiceUp wallet. The local command does not read real Firebase credentials, edit Flutter, contact Railway, take money, or share storage with production.

Three different SQLite files are created under the explicitly supplied fixture directory. Do not point this at any legacy database. Golden Dragon/Fruit retain their original renewable free-point models. Royal starts at 100 fixture points, accepts one gem per round in steps of 5, pays 8× on a match, and permits a free refill below 5. Selection freezes at the server deadline. Results come from the server independently of selections. The process advances rounds even when nobody is connected. SQLite recovery reconciles active submitted rounds after interruption; entirely unserved slots skipped during downtime are not fabricated. Each preview process owns its three clocks; this is **not** a replicated production game worker.

## Verification

```sh
python tests/transport_test.py -v
# Requires Playwright Python bindings + a working local Chromium executable.
python tests/mobile_preview.py --chromium /path/to/chromium
# With repository backend dev dependencies already installed, regenerate the Royal bundle:
../../backend/node_modules/.bin/tsc --strict --target ES2020 --module none --lib ES2020,DOM src/royal.ts --outFile clients/royal-gem-wheel/app.js
```

Transport tests use real loopback requests and two independent WebSocket connections per game. They check no session without a grant, single-use exchange, shared round/timer/reveal, isolated balances, idempotent tap, exactly-once settlement, late-entry rejection, automatic advance, restart, and recovery to the same fixture UID. Mobile tests drive real Chromium taps at 390×844 including reveal/next round and refresh; this is **not** physical Android/WebView/microphone evidence.

## Gateway boundary before enabling in an app

The host grants use `POST /arcade/session` with form fields `grant,slug,version`. This rehearsal's fixture authority is not the production gateway. The host should keep its real Secure, HttpOnly session cookie, Firebase-to-UID exchange, exact versioned registry origin, revocation/expiry enforcement, and session isolation. Never accept a player ID, result or ledger mutation from JavaScript. The recovered clients speak the same game wire format:

- GET /api/session → private game view with authoritative clock, player's choices/history, wallet view, public reveal.
- WS /ws pushes {type:"state",state}; clock and result belong to the server.
- POST /api/enter → {roundId,fruit,points,tapId}; POST /api/refill → {} is **fixture-only**, not a real wallet credit route.
- Royal uses the same `fruit` field for a gem ID for compatibility, not a data classification.

A staging integration must serve each release at its trusted origin (and account for root-relative API/WS paths), translate these APIs to the authenticated gateway scope, and keep admin uploads separate from authority. The stored game ledger here is intentionally **not connected** to the rechargeable COIN wallet. Do not mirror balances or issue paid wallet transactions from the game. Launching a paid version requires the authoritative platform transaction integration with idempotent debit/settlement and reconciliation across both stores, replacement of all test/free-refill semantics, product/legal/platform review if applicable, functional tests on a staging wallet, and Android WebView/active voice-room validation. Do not enable the games publicly by pointing a reverse proxy at preview.py.
