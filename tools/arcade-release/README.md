# Offline release candidates

Build the existing TypeScript applications (wheel, board-games, tabletop-games, card-games) first. From the checkout:

    python3 tools/arcade-release/test_package.py
    python3 tools/arcade-release/package.py --version 0.2.0-review --out /tmp/voiceup-review-packages

The command produces seven ZIPs for wheel, chess, orbit, ludo, carrom, uno and domino, plus **candidate** descriptors in candidates.json; any absent requested dist is an error. Optional `--games` selects a subset and explicitly reports exclusions. Each archive includes content-hashed assets when provided by its original build, relative entry HTML, a package identity, and the same-origin WebSocket SDK initializer before application startup. Names, byte order, timestamps and permissions are normalized. No application sources are changed; no code from the bundles runs during packaging. The ZIP is not itself a web origin.

Reproducing the same zip digest requires identical built inputs and the same Python/zlib versions. An operator must review the exact bytes, independently test them, deploy the identical immutable assets on the separate HTTPS game host, and supply an independent approval list to the quarantine/review service. Do **not** use generated candidate descriptors directly as a trust list. There is no production deployment, auto-approval, real wallet action, or network upload in this helper. The eighth native game (Cat) and the three imported games require separate build/transport/COIN integration checks; no other client is silently used as a substitute.

Run `CHROMIUM_BIN=/path/to/chromium python3 tools/arcade-release/test_browser.py /tmp/voiceup-review-packages` with Playwright to open every actual packaged HTML entry on a synthetic private HTTPS game origin, check network confinement, and verify each opens the expected single WSS subscription. This is a no-account smoke test, not a real-device or backend-flow test.
