# VoiceUp Web boards: Chess and Orbit 4

Independent mobile HTML5/TypeScript games, using accessible SVG/DOM grids. The server's native game DTO is the source of truth. There is no client RNG, move simulation, winner declaration, wallet, Firebase token handling, or payout API in these packages. The chess SVG paths come from VoiceUp's original Dart artwork; the included IBM Plex Arabic font retains its open font license.

**Build:** npm ci && npm run build (or set TSC to the existing project TypeScript binary). Entry dist/index.html; automatic selection from /g/chess/ or /g/orbit/. Optional ?kind=chess or ?kind=orbit for a standalone test host.

**Embed:** installGame(kind, transport, mount) returns a destroy() handle. The shared host injects window.voiceUpArcadeTransport before entry loads; it can also mount explicitly through window.mountVoiceUpBoardGame. Supply subscribe(listener): unsubscribe and action(actionWithVersion): Promise. Each snapshot is {game,viewerUid,connected}; game is the personalized server GameDto.

**Verification:** node --test model.test.mjs covers FEN/orientation, scoped legal moves, promotions, draw/resign, Orbit eligibility, version ordering. After building backend and these packages, python browser-test.py runs a loopback-only fixture with the real original server engines, two Playwright browser contexts and synthetic identities. Set ARCADE_CHROMIUM to an installed Chromium executable if needed. Four screenshots in evidence/ cover 320px and 390px, including the opposite board orientation and server-issued four-cell winning line. This is not a physical Android/WebView/microphone test and does not use Firebase or live wallets.
