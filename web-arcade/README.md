# VoiceUp Arcade • Local review 0.4.0

هذه نسخة تطوير محلية على فرع development/voiceup-web-arcade، مبنية فوق 4f20f0e. لم تُرفع أو تُنشر. لا تتصل بقواعد مستخدمين أو بحسابات فعلية لاختبارها. نسخة التشغيل المجمعة VoiceUp-Local.zip تفتح على 127.0.0.1 باستخدام Start.cmd مع Node 24 وPython 3.11+ وaiohttp. افتح لاعبًا في نافذة عادية والثاني في نافذة خاصة. تتوقف المعاينة بعد 30 دقيقة. لا تستخدم خدمة المعاينة كخادم عام.

## Build from the repository root (PowerShell)

Use a short path on Windows. Restore dependencies from the included lockfiles in an isolated development environment. No migration, grant, cloud login, or .env file is needed for the synthetic tests.

```powershell
npm.cmd --prefix backend ci
npm.cmd --prefix backend run build
Set-Location web-arcade
npm.cmd ci
npm.cmd --prefix cat/preview/tools/arcade-local-preview ci
foreach ($name in 'board-games','card-games','tabletop-games','wheel','cat') {
  npm.cmd --prefix $name ci
  npm.cmd --prefix $name run build
}
node studio/models.mjs
node studio/assemble.mjs
node studio/server-qa.mjs
python studio/check-lounge.py
python studio/lounge.py
```

The included review directory holds built game clients. Standalone client zip files are static packages needing their matching server. For immediate use, the Local archive includes the preview servers and required Node libraries. Launch it from a newly extracted folder. The browser and server fixtures use no real tokens. The local preview is HTTP on loopback only. The application gateway requires HTTPS, scoped one-use tickets, and an approved release. Never expose the fixtures on a network.

For browser checks install Python Playwright and set ARCADE_CHROMIUM to a Chromium browser executable if Edge is absent. Run node studio/qa.mjs with QA_WIDTH=320,390,480 separately. QA_CPU=1 disables GPU compositing while retaining SwiftShader. QA_FILM=1 records CDP screenshots for the five updated games at width 390. Run python studio/reel.py with a destination directory after the capture to assemble an MP4 with the recorded Web Audio cues. Other checks are studio/cat-pair.py, studio/cat-touch.py, studio/film.py, new-games/tests/transport_test.py and new-games/tests/mobile_preview.py --chromium PATH. FFmpeg is needed for video.

The SQL time tests use a disposable in-memory PGlite instance. The service checks deadlines under the game row lock. Room and open multi-seat tables use a 6-second fill window, checked on reads. Quick match and accepted private challenges bypass this window. The app keeps its native fallback. Legacy financial features are excluded from automatic matchmaking. Admin package verification needs an independently reviewed manifest. A digest alone is not an approval.
