# Local-only Wheel integration fixture
This example binds to 127.0.0.1 and starts a disposable in-memory database,
two synthetic users, and the existing Wheel server engine. The WebSocket is
a **test fixture**, not production Firebase, WSS, authorization or a public
runtime. It cannot affect real VoiceUp accounts. Do not proxy it or deploy it.

Build the backend and wheel first:
```
cd backend && npm ci && npm run build
cd ../web-arcade/wheel && npm ci && npm run build
cd ../../tools/arcade-local-preview && npm ci
```

In the fixture directory, run:
```
mkdir -p .preview
node wheel-preview.mjs >.preview/session.json
```

From a second terminal, with Python Playwright and its Chromium installed:
```
python wheel_browser.py .preview/session.json .preview/screenshots
```

The session file contains only ephemeral loopback test keys; do not include
it in logs, commit it or expose it to other machines. The test drives six
visibly rendered turns from two separate browser sessions and compares each
result and the recovered score on reconnect.
