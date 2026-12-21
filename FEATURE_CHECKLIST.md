# قائمة الميزات

## لوحة ويب الإدارة

- [x] تنفيذ أدوار الموظفين، التحقق من العامل الثاني بالخادم، التدقيق، الجلسات ومنح العملات بموافقتين.
- [x] ربط الكتالوج والعضويات والفعاليات والبلاغات واللافتات والعقوبات وأدوات الغرف وإدارة الجولات الجديدة.
- [x] إدارة العقود بأهداف ونسب إلزامية وقياس وقت المضيف على مقعد وقراءة السجل المحاسبي.
- [ ] دليل Firebase التاريخي والأجهزة والشارات والمعرّفات المميزة ومنح عضوية فردية، وطلبات الحذف والدعم في واجهة Flutter.
- [ ] إبطال الصوت للحظر الفوري، نقل ملكية الغرف، بلاغات الحسابات والمحتوى وتوجيه التذاكر لموظف محدد.
- [ ] اعتماد تعديل الباقات والتحويل والاسترداد والسحب إن فُعّل، كشف الاحتيال، تسويات المستحقات والعمولات وتعديل عضويات الوكالات.
- [ ] البطولات وتعديل القواعد والنقاط وكشف الغش وقياس الأعطال داخل العميل.
- [ ] إشعارات وإعدادات الصيانة والتحديث الإجباري والمفاتيح البعيدة وإدارة الفقاعات والتيجان والشارات ومعاينة SVGA.
- [ ] إحصاءات أداء الخادم والتخزين والاحتفاظ الشامل وإشعارات الأمان وإدارة الأدوار من الواجهة.
- [ ] اختبار تسجيل Firebase الفعلي ومزامنة LiveKit وكل ضوابط الإنتاج.

## تحديث الألعاب والتواصل — 17 ديسمبر 2026

- [x] محرك مدار ٤ من لاعبين، فوز بالاتجاهات الأربعة وسحب واحد لكل لاعب ومهلة 35 ثانية.
- [x] تحديات خاصة في مدار ٤ والشطرنج والدومينو. تبقى النتائج الخاصة خارج التصنيف.
- [x] لوحة آخر سبعة أيام وأربع غايات شخصية وسجل آخر 12 نتيجة في الألعاب العامة المؤهلة.
- [ ] قياس الاستجابة على أجهزة فعلية، المكالمات بين حسابين، البطولات، مكافآت التسجيل، التحقق من بقية الشاشات.
- [ ] تحويل بقية عناصر الألعاب ثنائية الأبعاد على مراحل. النماذج الحالية تخصّ القطع وبعض أدوات اللعب.

## حركة مركبات VIP الثلاثية الأبعاد — 17 ديسمبر 2026

تحديث F032. تعمل المركبات الافتراضية للمستويات من 1 إلى 12 عبر مسار SVGA. يستخدم كل مستوى 80 إطارًا شفّافًا مرسومًا مسبقًا، وتنفّذ الغرفة التأثير مرة واحدة لكل دخول مستحق. يتيح الكتالوج معاينة كل مستوى. استحقاق العرض في الغرفة يخضع لعضوية المستخدم وامتياز السيارة وأوضاع الإخفاء.


## مركبات VIP — 16 ديسمبر 2026

F032 — تتوفر معاينة المركبات للمستويات 1–12. يرسل الخادم مركبة الدخول لصاحب عضوية سارية وامتياز السيارة. يَعرض التطبيق الأصل المخصّص للمستوى إذا حدده المشرف. يضيف ترحيل 036 امتياز المركبة للمستويات العليا التي ما زالت بلا سعر أو امتيازات وغير معروضة للبيع. صلاحية الشراء وأسعار المستويات وإعدادات امتيازاتها تُدار من الخادم.


أصبح F024 يدعم بلاغ الغرفة بالسبب والوصف ومراجعة المشرف. الإرفاق الصوتي ولقطة الشاشة قيد التخطيط. يدعم F032 معاينة إطارات المستويات 1–12 من الخادم، ويبقى اعتماد السيارات والامتيازات وتقييم العرض على الهاتف. يدعم F070 إيقاف تحديث الألعاب والرسائل في التبويبات المخفية، ويدعم F071 مشاركة التنزيل المتزامن وإعادة المحاولة بعد الفشل وتبديل مصدر SVGA. يُرجع تقرير الاختبار نتيجة كل تحقق منفذ.

جميع بنود مصفوفة المرجع محفوظة أدناه. الحالة الواردة في التقرير دليل ساكن تاريخي، وليست نتيجة تشغيل. لا يعتبر أي بند مكتملًا قبل اجتياز اختباره.

| ID | المجال | الميزة | الأولوية | ملف الدليل الحالي | الحالة في هذه المراجعة |
|---|---|---|---|---|---|
| F001 | الحساب | تسجيل الدخول والهاتف ومزودو الهوية | P1 | app/lib/ui/auth_screen.dart، backend/src/auth.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
| F002 | الحساب | اختيار البلد والاهتمامات وإكمال الملف | P1 | app/lib/ui/edit_profile_screen.dart، firebase/firestore.rules | بانتظار اختبار القبول؛ موجود في التقرير |
| F003 | الحساب | أمان الحساب وربط وسائل الدخول | P0 | app/lib/ui/settings_screen.dart، app/lib/ui/auth_screen.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F004 | الحساب | الخصوصية ومن يستطيع مراسلتي | P0 | backend/src/dm/service.ts، app/lib/ui/settings_screen.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F005 | الحساب | القائمة السوداء | P0 | backend/src/dm/service.ts، app/lib/ui/chat_screen.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F006 | الحساب | تعدد اللغات | P2 | app/lib/ui/settings_screen.dart، app/lib/main.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F007 | الحساب | التحقق بالوجه وربط الهاتف | P3 | app/lib/ui/auth_screen.dart | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F008 | الحساب | تحديث التطبيق وروابط عميقة | P2 | app/lib/main.dart، .github/workflows/flutter.yml | بانتظار اختبار القبول؛ جزئي في التقرير |
| F009 | الرئيسية | الغرف الشائعة والمتابعة والبلد | P1 | app/lib/ui/home_screen.dart، backend/src/rooms/service.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F010 | الرئيسية | لافتات وأحداث واختصارات | P2 | app/lib/ui/home_screen.dart، backend/src/growth/service.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
| F011 | الرئيسية | ساحة PK والغرف المتنافسة | P2 | app/lib/ui/pk_bar.dart، backend/src/rooms/pk.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
| F012 | الغرف | إنشاء غرفة وغلاف واسم ثابت | P1 | app/lib/ui/room_screen.dart، app/lib/ui/home_screen.dart، backend/src/rooms/service.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F013 | الغرف | المقاعد والمايك وتغيير النمط | P0 | app/lib/ui/room_screen.dart، backend/src/rooms/service.ts، backend/src/voice.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F014 | الغرف | كلمة سر وقفل وصلاحيات إشراف | P0 | backend/src/rooms/password.ts، backend/src/rooms/service.ts، app/lib/ui/room_screen.dart | بانتظار اختبار القبول؛ موجود في التقرير |
| F015 | الغرف | الدردشة ومسحها وإيموجي | P1 | app/lib/ui/room_screen.dart، app/lib/ui/animated_emoji.dart، backend/src/rooms/service.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F016 | الغرف | الموسيقى والبحث والمسح المحلي | P2 | app/lib/room/music.dart، backend/src/tracks/service.ts، app/lib/ui/room_screen.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F017 | الغرف | خلفيات متحركة | P2 | app/lib/ui/room_backgrounds.dart، app/lib/ui/room_screen.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F018 | الغرف | تصغير والعودة عبر إشعار | P1 | app/lib/room/active_room.dart، app/lib/ui/shell.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F019 | الغرف | زوار الغرفة وقائمة الحضور | P2 | backend/src/rooms/service.ts، app/lib/ui/room_screen.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F020 | الغرف | دعوة ومشاركة الغرفة | P2 | app/lib/ui/room_screen.dart، app/lib/ui/invite_screen.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F021 | الغرف | نمط الفريق والمنافسة الداخلية | P3 | backend/src/rooms/pk.ts، app/lib/ui/pk_bar.dart | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F022 | الغرف | وضع التعارف داخل الغرفة | P3 | backend/src/rooms/service.ts | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F023 | الغرف | المزاد ووضع المقاعد المتخصص | P3 | backend/src/rooms/service.ts | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F024 | الغرف | بلاغ صوتي ولقطات للإبلاغ | P0 | backend/src/rooms/service.ts، app/lib/ui/room_screen.dart | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F025 | الغرف | تسجيل الشاشة | P3 | app/lib/ui/room_screen.dart | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F026 | الهدايا | كتالوج وإرسال هدية | P1 | app/lib/ui/gift_sheet.dart، backend/src/economy/service.ts، backend/src/catalog/service.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F027 | الهدايا | شريط الهدية ومؤثرات عالمية وCombo | P2 | app/lib/ui/gift_banner.dart، app/lib/ui/gift_sheet.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F028 | الهدايا | موسوعة الهدايا وجدار الهدايا | P2 | backend/src/extras/service.ts، app/lib/ui/room_contrib_sheet.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F029 | الهدايا | أشكال الهدية المتبدلة | P3 | backend/src/catalog/service.ts، app/lib/ui/gift_sheet.dart | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F030 | الهدايا | مظاريف وصناديق وفعاليات مكافآت | P3 | backend/src/extras/service.ts | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F031 | VIP | مركز الاشتراك والشراء والإهداء | P1 | app/lib/ui/vip_screen.dart، backend/src/vip/service.ts، backend/migrations/027_vip.sql | بانتظار اختبار القبول؛ موجود في التقرير |
| F032 | VIP | الإطارات والسيارات وتأثير الدخول | P1 | app/lib/ui/vip_effects.dart، app/lib/ui/svga.dart، backend/migrations/030_vip_frames.sql | بانتظار اختبار القبول؛ موجود في التقرير |
| F033 | VIP | الأسماء الملونة والفقاعات والأفاتار الديناميكي | P1 | app/lib/core/vip_styles.dart، app/lib/ui/vip_effects.dart، backend/migrations/028_vip_effects.sql | بانتظار اختبار القبول؛ موجود في التقرير |
| F034 | VIP | حدود الأصدقاء والمتابعة والظهور الغامض | P0 | backend/src/vip/service.ts، backend/src/social/service.ts، backend/migrations/029_vip_limits.sql | بانتظار اختبار القبول؛ موجود في التقرير |
| F035 | VIP | نظام النبلاء المستقل | P3 | backend/src/vip/service.ts | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F036 | المتجر | المتجر وحقيبة العناصر | P2 | app/lib/ui/store_screen.dart، app/lib/ui/my_look_screen.dart، backend/src/economy/service.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
| F037 | المتجر | فقاعات وديكور الملف كعناصر متجر | P2 | app/lib/ui/my_look_screen.dart، backend/src/catalog/service.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
| F038 | المال | المحفظة وسجل العملات | P0 | backend/src/economy/service.ts، app/lib/ui/profile_screen.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F039 | المال | شحن Google Play | P0 | app/lib/ui/recharge_screen.dart، backend/src/economy/diamonds.ts، backend/migrations/034_diamonds.sql | بانتظار اختبار القبول؛ موجود مشروط في التقرير |
| F040 | المال | دخل الألماس واستبدال العملات | P0 | app/lib/ui/diamond_screen.dart، backend/src/economy/diamonds.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F041 | المال | سحب نقدي وتاريخه | P3 | backend/src/economy/diamonds.ts، docs/PLAN.md | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F042 | الرسائل | الخاص النصي والصور والصوت | P1 | app/lib/ui/chat_screen.dart، backend/src/dm/service.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F043 | الرسائل | إعادة إرسال الفاشل والرد من الإشعار | P1 | app/lib/ui/chat_screen.dart، backend/src/dm/service.ts | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F044 | الرسائل | خلفية المحادثة وإعداداتها | P2 | app/lib/ui/chat_screen.dart | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F045 | الرسائل | اتصال صوتي فردي | P2 | backend/src/voice.ts، app/lib/room/voice.dart | واجهة المكالمة وقبول الطرف الآخر ومنع الحظر ضمن app/lib/ui/private_call.dart وbackend/src/social/connections.ts. معلق على هاتفين |
| F046 | الرسائل | تطابق صوتي/اجتماعي | P3 | app/lib/ui/explore_screen.dart | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F047 | الرسائل | الأصدقاء والطلبات والبحث | P2 | app/lib/ui/friend_requests_screen.dart، backend/src/community/service.ts، backend/src/social/service.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F048 | الاجتماع | زوار الملف | P2 | backend/src/extras/service.ts، app/lib/ui/public_profile_screen.dart، backend/src/app.ts | بانتظار اختبار القبول؛ موجود جزئي في التقرير |
| F049 | الاجتماع | الملف العام ومعرض الصور | P1 | app/lib/ui/public_profile_screen.dart، app/lib/ui/edit_profile_screen.dart، backend/src/photos/service.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F050 | الاجتماع | تسجيل تعريف صوتي ومعلومات اتصال | P2 | app/lib/ui/edit_profile_screen.dart | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F051 | الاجتماع | المستوى والشارات والثروة والجاذبية | P2 | backend/src/economy/service.ts، backend/src/growth/service.ts، app/lib/ui/growth_screens.dart | بانتظار اختبار القبول؛ موجود في التقرير |
| F052 | الاجتماع | الحارس والمساحة الحميمة | P3 | backend/src/social/service.ts | علاقة حارس بموافقة الطرفين دون امتيازات إدارية، المساحة الخاصة معلقة |
| F053 | الاجتماع | علاقات صداقة خاصة وتعيين لقب | P3 | backend/src/social/service.ts | رفقة حصرية بالقبول. الألقاب معلقة |
| F054 | الاجتماع | لوحات الصدارة والعلاقات | P2 | app/lib/ui/explore_screen.dart، backend/src/economy/service.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
| F055 | الاجتماع | اللحظات نص وصورة | P2 | app/lib/ui/moments_screen.dart، backend/src/extras/service.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F056 | الاجتماع | إعادة نشر وتعليقات ومواضيع وفيديو | P2 | app/lib/ui/moments_screen.dart، backend/src/extras/service.ts | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F057 | الاجتماع | لحظات مميزة | P3 | app/lib/ui/moments_screen.dart | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F058 | العائلات | إنشاء وانضمام وأدوار وأعضاء | P2 | app/lib/ui/family_screen.dart، backend/src/community/service.ts | بانتظار اختبار القبول؛ موجود في التقرير |
| F059 | العائلات | طلبات انضمام وإعلانات ومستويات | P2 | backend/src/community/service.ts، app/lib/ui/family_screen.dart | بانتظار اختبار القبول؛ جزئي في التقرير |
| F060 | العائلات | مساهمة وترتيب وPK العائلات | P3 | backend/src/community/service.ts، backend/src/rooms/pk.ts | بانتظار اختبار القبول؛ غير مرصود في التقرير |
| F061 | النمو | المهام والدعوات والفعاليات | P1 | app/lib/ui/tasks_screen.dart، app/lib/ui/invite_screen.dart، backend/src/growth/service.ts، backend/src/extras/service.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
| F062 | النمو | مركز المضيف | P2 | app/lib/ui/growth_screens.dart، backend/src/growth/service.ts | بانتظار اختبار القبول؛ موجود في المشروع؛ مرجع غير محسوم في التقرير |
| F063 | الألعاب | لودو | P2 | app/lib/ui/ludo/board.dart، backend/src/games/ludo.ts | مجسّمات القطع والنرد واختبار أوجه 1–6. قياس الأجهزة معلق |
| F064 | الألعاب | كاروم | P2 | app/lib/ui/carrom/board.dart، backend/src/games/carrom.ts | أقراص مجسمة مع المحرك الحالي. اختبار اللمس على الجهاز معلق |
| F065 | الألعاب | دومينو | P3 | backend/src/games/domino.ts، app/lib/ui/domino_board.dart | نُفذ اللعب من الردهة والغرفة مع مشاهدين ومهلة دور. حالة الاختبار في TEST_REPORT. |
| F066 | الألعاب | مطابقة ألعاب وردهة | P2 | app/lib/ui/games_hub_screen.dart، backend/src/games/service.ts | مطابقة ست ألعاب وتحديات خاصة لثلاثة أنواع. اختُبر التزامن والحظر |
| F067 | الألعاب | تصنيفات الألعاب ومكافآت التسجيل | P3 | backend/src/games/service.ts، app/lib/ui/games_hub_screen.dart | ترتيب سبعة أيام ونتائج وأهداف شخصية في arena_screen.dart. المكافآت معلقة |
| F068 | البنية | الإشعارات والعدادات | P0 | app/lib/ui/messages_screen.dart، backend/src/app.ts، backend/migrations/033_push_tokens.sql | بانتظار اختبار القبول؛ جزئي في التقرير |
| F069 | البنية | نقل أحداث TCP/Protobuf | P1 | app/lib/core/api.dart، backend/src/app.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
| F070 | البنية | تشخيص الأداء والأعطال | P0 | app/lib/core/api.dart، backend/src/server.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
| F071 | البنية | نظام تحديث الموارد والمؤثرات | P1 | app/lib/core/assets.dart، app/lib/ui/svga.dart، backend/src/catalog/service.ts | بانتظار اختبار القبول؛ جزئي في التقرير |
