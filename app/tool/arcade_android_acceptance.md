# Android voice-room game acceptance (staging only)

The web presentation is additive, disabled at compile time by default, and
requires an explicitly published, visible, enabled release of an existing
table game on the staging gateway. Opening it is not a join, a game action, or
a wallet charge. Missing release/network/permission returns to the native board.
The three new standalone titles and the global and per-match Cat presentations
are not in the shared-wallet launcher.

Use the project's normal Flutter 3.27.4 Android build process and staging
Firebase/API config. Only for the staging candidate, add:
`--dart-define=VOICEUP_WEB_ARCADE=true` and
`--dart-define=VOICEUP_ARCADE_ZONE=https://games.example.test`, replacing the
zone with the actual dedicated first-party staging game zone. The native API
endpoint must be HTTPS. Configure DNS, real TLS, the per-game gateway and
published entry paths before enabling. Do not enable in a production build
or point a test at production users/COIN.

For deterministic URI and launch checks, run from app:
`flutter test test/arcade_launch_test.dart test/arcade_sdk_test.dart`.
A successful Dart/Flutter test or simulator is **not** proof of handset audio.

## Physical acceptance record (requires two test accounts)

1. Record Android version, phone model, installed System WebView version, app
   build identifier and staging release version. Use a real Android handset on
   the microphone and a second account to listen/send voice from the same room.
2. Enter an existing table from that room. Speak while the listener counts
   consecutive numbers. Open **فتح نسخة الويب**, continue speaking and listen
   to the return audio. The room seat, participant, mute state and two-way
   connection must remain unchanged. Repeat on system Back, toolbar Back,
   background/foreground and an interrupted game load. A dropped room, lost
   microphone, duplicate join/charge or extra recording prompt fails this test.
3. On an explicitly approved staging test release, confirm capture permission
   (microphone and camera) is denied to the WebView and not granted by plugin
   callbacks. Game-owned media input, geolocation, file chooser and third-party
   cookies must not be enabled. Check the **native** room still hears the mic.
   Test sound muted initially and deliberate user-enabled game SFX while
   talking; verify the WebView does not take audio focus away from LiveKit.
4. With two accounts, verify identical authoritative table state after an
   action, rotation and network recovery. Opening/back must produce no new
   debit, table or membership. Use only non-monetary staging fixtures.
5. Reject expired launch and unlisted/disabled releases, account sign-out,
   navigation outside the exact approved release entry, and TLS failures.
   Hand-off must never put a Firebase token or grant in a URL or JS bridge.
   The boundary also relies on package review, strict gateway CSP, correct
   MIME, dedicated host-only HttpOnly session cookie and server authorization.
6. Repeat close/open ten times. Record p50/p95 frame intervals with Android
   Studio/system traces, frame misses during normal play, and process PSS
   before/after. Measure on the target low/mid Android hardware. Approve only
   with actual images, results, voice checks and performance measurements.

Default-off smoke: in a build without either flag, enter the same game. Only
the unchanged native board should appear. Game catalog, launch and WebView
must not be contacted/constructed by that route. Rollback: return from the
optional WebView; the existing table and room route are still mounted.
