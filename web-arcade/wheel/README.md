# VoiceUp · Legacy Wheel pilot

This is the Web renderer of the existing Flutter **عجلة الحظ**, not Royal Gem Wheel. The legacy wheel awards only temporary match score, never wallet currency. The Web package has no independent RNG, wallet, or test server. Without an authenticated VoiceUp transport it remains unconnected.

- Native reference: `app/lib/ui/wheel_board.dart` and `app/lib/ui/game_screen.dart` → `_wheel`.
- Authority is the unchanged `backend/src/games/wheel.ts` through `GameService`. Game DTO comes from its per-viewer projection. Do not expose raw table state or a full-session Firebase credential in a game document.
- Separate client UI and renderer: `model.ts` gates actions on the version, viewer, server deadline and latest snapshot; `view.ts` renders an accessible HTML scoreboard; `render.ts` recreates the native green-and-gold sectors and pointer as independent layers with PixiJS. It only renders while moving, limits render resolution, and retains a complete Canvas 2D fallback. Arabic fonts are from the existing VoiceUp bundle, under the included OFL.
- No automatic replay on late join/resume. A new sequential result drives the clockwise spin to its server-selected sector, with a 3.6-second ease-out. Reduced-motion users see the result immediately. No sound is synthesized; the legacy board contains no wheel audio scene.

## Build and tests

```sh
npm ci
npm test
npm run typecheck
npm run build
```

Deploy the static payload from `dist/` only after platform acceptance; its URLs are relative so it can run at a versioned path. Do not publish test harnesses or credentials.

## Transport contract

The trusted host/SDK may use the module's `installWheel(transport, mount)`, or wait for `voiceup:wheel-ready` and invoke `window.mountVoiceUpWheel(transport)`. If trusted bootstrapping runs before the game module, it can assign `window.voiceUpWheelTransport` first. There is no permissive `postMessage` host bridge or unauthenticated fallback.

- `subscribe(fn)` supplies initial state and every subsequent update as `{game, viewerUid, connected}`, and returns unsubscribe. `game` is the legacy server DTO from `GET /games/:id`. On connection loss, supply the latest snapshot with `connected:false`; on reconnection, refresh the authoritative snapshot. Optional player names must come from an authorized viewer-specific source.
- `spin(expectedVersion)` submits `{type:"spin",version:expectedVersion}` to the active game's existing action route via the authenticated SDK. On error reject the promise. Use the returned state or a fresh server subscription snapshot for completion; request resolution alone does not unlock the button.
- Optional `restart(previousGameId)` can have the host open a new server-side lobby in the same scope. The renderer never starts or settles a table. A native route can own room/game lifecycle and lobby controls.
- `destroy()` unsubscribes the transport listener, stops the timer and motion, and frees the canvas resources.

Pilot acceptance still requires linked WebView launch, real Firebase session and room audio/permissions checks, live host reconnection tests and physical Android performance.
