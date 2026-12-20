# نشر VoiceUp Backend على Fly.io

اضبط الخدمة على مجلد backend واستخدم ملف backend/fly.toml. يتم بناء الصورة من backend/Dockerfile ويستمع الخادم على المنفذ 8080.

أضف الأسرار التالية في Fly.io Secrets:

- DATABASE_URL
- FIREBASE_PROJECT_ID
- LIVEKIT_URL
- LIVEKIT_API_KEY
- LIVEKIT_API_SECRET

لترحيل قاعدة البيانات عند النشر، اضبط RUN_MIGRATIONS=true أثناء أول تشغيل ثم أعده إلى false بعد نجاح الترحيلات.

يمكن تشغيل النشر يدويًا من GitHub Actions عبر workflow باسم Deploy Backend to Fly.io. يحتاج المستودع إلى Secret باسم FLY_API_TOKEN.
