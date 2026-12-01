import 'package:flutter/material.dart';

/// ألوان VoiceUp.
///
/// القسم الأول (الداكن) هو الثيم الأصلي، ولا يزال تستخدمه الشاشات التي لم تُعد
/// تصميمها بعد (الاستكشاف، الرسائل، الألعاب...). لم يُحذف أي ثابت منه.
/// القسم الثاني (الفاتح / YoHo) جديد ويُستخدم في الرئيسية والشريط السفلي والغرفة والهدايا.
class C {
  // ───────────── الثيم الداكن الأصلي (بلا تغيير) ─────────────
  static const ink = Color(0xFF0F1512);
  static const surface = Color(0xFF17201B);
  static const surface2 = Color(0xFF212C26);
  static const amber = Color(0xFFF4A93B);
  static const onAmber = Color(0xFF2A1A00);
  static const cream = Color(0xFFF4EFE6);
  static const muted = Color(0xFF8FA095);
  static const line = Color(0x17F4EFE6); // rgba(244,239,230,.09)
  static const red = Color(0xFFE5484D);
  // شاشة الملف الشخصي الفاتحة (القديمة)
  static const paper = Color(0xFFF6F1E7);
  static const paperMuted = Color(0xFF5C675F);
  static const paperChevron = Color(0xFF6B766F);
  static const paperLine = Color(0x120F1512); // rgba(15,21,18,.07)

  // ───────────── هوية YoHo الفاتحة ─────────────
  /// خلفية الصفحات الفاتحة.
  static const lightBg = Color(0xFFF7F9FB);
  static const lightBgTop = Color(0xFFF3F7D9); // أصفر-أخضر باهت أعلى الشاشة
  static const lightBgMid = Color(0xFFE6F7EE); // نعناعي فاتح
  static const card = Color(0xFFFFFFFF);
  static const cardSoft = Color(0xFFF0F3F6); // مقاعد/أفاتارات فارغة
  static const hairline = Color(0x140F1512);

  /// نصوص على الخلفية الفاتحة.
  static const textDark = Color(0xFF14181F);
  static const textSub = Color(0xFF8A93A0);
  static const textFaint = Color(0xFFB4BBC6);

  /// الأخضر النعناعي (المؤشر، زر الإرسال، التاجات).
  static const mint = Color(0xFF1DE0B0);
  static const mintDeep = Color(0xFF0DBE92);
  static const mintSoft = Color(0xFFDDF8EF);
  static const sky = Color(0xFF22A6FF);

  /// عملة الذهب والألماس.
  static const gold = Color(0xFFFFC43D);
  static const goldDeep = Color(0xFFF59E0B);
  static const diamond = Color(0xFF29B6FF);

  /// الشارة الحمراء (الإشعارات).
  static const badge = Color(0xFFFF2D55);

  /// ألوان باستيل لترويسة الملف الشخصي وبطاقات الخدمات.
  static const pastelPink = Color(0xFFFFE4EE);
  static const pastelLilac = Color(0xFFEDE7FF);
  static const pastelSky = Color(0xFFDDF1FF);
  static const pastelPeach = Color(0xFFFFEBD9);

  /// داخل الغرفة (فوق صورة كاملة الشاشة).
  static const roomScrim = Color(0x73000000); // أسود 45%
  static const glass = Color(0x40FFFFFF); // زجاج أبيض 25%
  static const glassDark = Color(0x66000000); // زجاج أسود 40%
  static const sheetDark = Color(0xEB101216); // صندوق الهدايا (شبه شفاف)
  static const sheetTile = Color(0x14FFFFFF);

  /// تدرجات جاهزة.
  static const lightBackdrop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [lightBgTop, Color(0xFFF8FBF6), lightBg],
    stops: [0.0, 0.28, 0.6],
  );
  static const profileBackdrop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFF1F6), Color(0xFFE9FAF2), lightBg],
    stops: [0.0, 0.35, 0.7],
  );
  static const mintGradient = LinearGradient(
    begin: Alignment.centerRight,
    end: Alignment.centerLeft,
    colors: [Color(0xFF19E6C4), Color(0xFF1DB8FF)],
  );

  /// ألوان تاج تصنيف الغرفة (عشوائي / شعر / دردشة ...). الاسم غير المعروف يُلوَّن بثبات حسب النص.
  static const _tagPalette = <Color>[
    Color(0xFF14D98E), // أخضر
    Color(0xFF22A6FF), // أزرق
    Color(0xFFFF8A3D), // برتقالي
    Color(0xFFB26CFF), // بنفسجي
    Color(0xFFFF5C8A), // وردي
  ];
  static Color tagColor(String label) {
    switch (label.trim()) {
      case 'عشوائي':
        return _tagPalette[1];
      case 'شعر':
      case 'دردشة':
        return _tagPalette[0];
      case 'خاصة':
        return textDark;
    }
    final h = label.codeUnits.fold<int>(0, (a, b) => a + b);
    return _tagPalette[h % _tagPalette.length];
  }

  /// ألوان الأفاتار الدائرية (خلفية، حرف) كما في التصميم.
  static const avatarPalette = <List<Color>>[
    [Color(0xFF2B3A32), Color(0xFFA9C9B5)],
    [Color(0xFF3A3128), Color(0xFFD9BC95)],
    [Color(0xFF2F3440), Color(0xFFA9B6D1)],
    [Color(0xFF3B2F36), Color(0xFFD2AEBF)],
    [Color(0xFF2E3B3B), Color(0xFFA5CFCB)],
    [Color(0xFF38362B), Color(0xFFCFCB9D)],
  ];
  static List<Color> paletteFor(String key) =>
      avatarPalette[key.codeUnits.fold<int>(0, (a, b) => a + b) % avatarPalette.length];

  /// أغلفة الغرف الفاتحة/الغنية (تدرجان) تُشتق من معرّف الغرفة — بديل عن صورة الغلاف
  /// لأن `RoomSummary` لا يحمل رابط صورة. عند إضافة الحقل لاحقاً يُستبدل بها.
  static const coverPalette = <List<Color>>[
    [Color(0xFF3B2A6B), Color(0xFFB4468C)],
    [Color(0xFF0F4C5C), Color(0xFF2EC4B6)],
    [Color(0xFF5B2A12), Color(0xFFE8A33D)],
    [Color(0xFF16325C), Color(0xFF4A90E2)],
    [Color(0xFF4A1942), Color(0xFFE05C7E)],
    [Color(0xFF1F4D2B), Color(0xFF9BD14A)],
  ];
  static List<Color> coverFor(String key) =>
      coverPalette[key.codeUnits.fold<int>(0, (a, b) => a + b) % coverPalette.length];
}
