# Local HTTPS browser integration test

Loopback only, using disposable PGlite. No Firebase account, real phone, real
wallet, Railway, or deployed VoiceUp app is contacted. The launch fixture uses
two synthetic identities. The gateway, grant/session stores, WSS and existing
Wheel/economy rules are the actual staging source, not fake browser replies.

1. Build `backend` and `web-arcade/wheel`; install dependencies in
   `tools/arcade-local-preview` (PGlite).
2. Create a temporary test certificate (never add the private key to source):
   `openssl req -nodes -new -x509 -newkey rsa:2048 -keyout localhost.key -out localhost.crt -days 1 -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1`.
3. Start `node tools/arcade-staging-test/run-stage.mjs /path/to/temporary/test-cert-directory`.
4. With Python Playwright installed, run
   `python tools/arcade-staging-test/test_browser.py`. You can set
   `ARCADE_CHROMIUM` and `ARCADE_EVIDENCE`.

This test ignores the self-signed local certificate in Chromium only. No production
app ignores TLS errors. Assertions cover the one-time grant exchange,
HttpOnly secure cookie, WSS, six server-authored turns, restoration after
refresh, and discovery of the existing COIN balance for both isolated fixtures.
Production Firebase and Android WebView remain release gates.
