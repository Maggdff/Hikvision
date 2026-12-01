import 'package:flutter/material.dart';

/// الهوية الفاتحة (أسلوب تطبيقات الغرف العربية الحديثة): خلفية نظيفة بتدرج باستيل، نص داكن، ونعناعي كلون رئيسي.
/// تُستخدم في الرئيسية والاستكشاف والملف الشخصي والشريط السفلي؛ أما الغرفة والألعاب فتبقى داكنة عبر [C].
class Y {
  static const bg = Color(0xFFF4F6F8);
  static const bgTop = Color(0xFFF1F8CF); // أصفر مخضر ناعم أعلى الشاشة
  static const bgMid = Color(0xFFEAF8EC);
  static const card = Color(0xFFFFFFFF);
  static const ink = Color(0xFF14181C);
  static const sub = Color(0xFF5E6772);
  static const muted = Color(0xFF9AA3AD);
  static const line = Color(0x14000000);
  static const mint = Color(0xFF19D3A2);
  static const mintDark = Color(0xFF0E9F78);
  static const teal = Color(0xFF1DB9C3);
  static const pink = Color(0xFFFF2E7E);
  static const gold = Color(0xFFF6B93B);
  static const onMint = Color(0xFF053B2D);

  /// خلفية الصفحة: تدرج باستيل من الأعلى إلى رمادي فاتح.
  static const pageGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [bgTop, bgMid, bg],
    stops: [0, .35, .7],
  );

  /// أزواج تدرجات لبطاقات الغرف (حسب معرّف الغرفة).
  static const roomGradients = <List<Color>>[
    [Color(0xFFFF9A8B), Color(0xFFFF6A88)],
    [Color(0xFFA18CD1), Color(0xFFFBC2EB)],
    [Color(0xFF43E97B), Color(0xFF38C9D7)],
    [Color(0xFF4FACFE), Color(0xFF00C6F2)],
    [Color(0xFFF6D365), Color(0xFFFDA085)],
    [Color(0xFF667EEA), Color(0xFF8E5BC4)],
  ];
  static List<Color> gradientFor(String key) =>
      roomGradients[key.codeUnits.fold<int>(0, (a, b) => a + b) % roomGradients.length];
}

/// ألوان Majlis بالضبط كما في التصميم المعتمد.
class C {
  static const ink = Color(0xFF0F1512);
  static const surface = Color(0xFF17201B);
  static const surface2 = Color(0xFF212C26);
  static const amber = Color(0xFFF4A93B);
  static const onAmber = Color(0xFF2A1A00);
  static const cream = Color(0xFFF4EFE6);
  static const muted = Color(0xFF8FA095);
  static const line = Color(0x17F4EFE6); // rgba(244,239,230,.09)
  static const red = Color(0xFFE5484D);
  // شاشة الملف الشخصي الفاتحة
  static const paper = Color(0xFFF6F1E7);
  static const paperMuted = Color(0xFF5C675F);
  static const paperChevron = Color(0xFF6B766F);
  static const paperLine = Color(0x120F1512); // rgba(15,21,18,.07)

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
}
