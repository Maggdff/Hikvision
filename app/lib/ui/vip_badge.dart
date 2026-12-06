import 'dart:math' as math;

import 'package:flutter/material.dart';

/// لوحة ألوان شارة VIP لكل مستوى (12 مستوى): معدن + جوهرة.
class VipPalette {
  final Color light, mid, dark, gem, gemLight, glow;
  const VipPalette(this.light, this.mid, this.dark, this.gem, this.gemLight, this.glow);
}

const List<VipPalette> kVipPalettes = [
  VipPalette(Color(0xFFFFE9A8), Color(0xFFE8B24A), Color(0xFF9C6A1E), Color(0xFFE5483B), Color(0xFFFF9A8A), Color(0xFFFFC857)), // 1 ذهبي/ياقوت
  VipPalette(Color(0xFFDDE4FF), Color(0xFF9AA7E8), Color(0xFF5560A8), Color(0xFFB44AE0), Color(0xFFE3A6FF), Color(0xFF8FA2FF)), // 2 فضي/أرجواني
  VipPalette(Color(0xFFC9F5E0), Color(0xFF4CC38A), Color(0xFF1F7A56), Color(0xFF16A870), Color(0xFF8CF0C4), Color(0xFF55E0A5)), // 3 زمردي
  VipPalette(Color(0xFFC7F0FF), Color(0xFF41B6E6), Color(0xFF1B6C98), Color(0xFF1E8BE0), Color(0xFF8AD2FF), Color(0xFF4DC3FF)), // 4 أزرق
  VipPalette(Color(0xFFE6D6FF), Color(0xFF8E66E0), Color(0xFF4B2E96), Color(0xFF6C3CE0), Color(0xFFB69BFF), Color(0xFF9A78FF)), // 5 بنفسجي
  VipPalette(Color(0xFFFFD6EA), Color(0xFFEA5E9E), Color(0xFF9A2C62), Color(0xFFE02E7E), Color(0xFFFF9CCB), Color(0xFFFF6FB0)), // 6 وردي
  VipPalette(Color(0xFFFFE2C4), Color(0xFFF0883A), Color(0xFFA24E12), Color(0xFFE8602A), Color(0xFFFFB27A), Color(0xFFFF9A52)), // 7 برتقالي
  VipPalette(Color(0xFFFFD0CC), Color(0xFFE0524A), Color(0xFF8E1F1A), Color(0xFFB8141E), Color(0xFFFF7A7A), Color(0xFFFF5A5A)), // 8 قرمزي
  VipPalette(Color(0xFFD6FFF6), Color(0xFF38D6C0), Color(0xFF117A6C), Color(0xFF12B8A4), Color(0xFF86F5E2), Color(0xFF4DFFE3)), // 9 فيروزي
  VipPalette(Color(0xFFF4F4F8), Color(0xFFB8BCC8), Color(0xFF666B7C), Color(0xFF7FA8FF), Color(0xFFD6E4FF), Color(0xFFCFD6FF)), // 10 بلاتيني
  VipPalette(Color(0xFFFFF2B8), Color(0xFFF2C230), Color(0xFF8E6A00), Color(0xFF111827), Color(0xFF6B7794), Color(0xFFFFD84D)), // 11 ذهب/أسود
  VipPalette(Color(0xFFFFFFFF), Color(0xFFFFD36B), Color(0xFFC77AF0), Color(0xFF5BE0FF), Color(0xFFFFFFFF), Color(0xFFFFB4F0)), // 12 ملكي
];

/// شارة VIP مرسومة بالكود: أجنحة + درع + جوهرة + تاج + شريط باسم المستوى.
class VipBadgePainter extends CustomPainter {
  final int level;
  final double shimmer; // 0..1 للوميض
  const VipBadgePainter(this.level, {this.shimmer = 0});

  @override
  void paint(Canvas canvas, Size size) {
    final p = kVipPalettes[(level - 1).clamp(0, 11)];
    final w = size.width, h = size.height;
    Offset o(double x, double y) => Offset(x * w, y * h);

    // توهج خلفي
    canvas.drawCircle(o(.5, .46), w * .46,
        Paint()..shader = RadialGradient(colors: [p.glow.withValues(alpha: .35 + .1 * shimmer), p.glow.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o(.5, .46), radius: w * .46)));

    Shader metal(Rect r) => LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.light, p.mid, p.dark]).createShader(r);
    final edge = Paint()..style = PaintingStyle.stroke..strokeWidth = w * .008..color = p.dark.withValues(alpha: .8);

    // الأجنحة: كلما ارتفع المستوى اتسعت
    final spread = .40 + level * .008;
    for (final s in [-1.0, 1.0]) {
      final path = Path()
        ..moveTo(o(.5 + s * .14, .30).dx, o(.5 + s * .14, .30).dy)
        ..lineTo(o(.5 + s * spread, .08).dx, o(.5 + s * spread, .08).dy)
        ..lineTo(o(.5 + s * (spread - .05), .32).dx, o(.5 + s * (spread - .05), .32).dy)
        ..lineTo(o(.5 + s * (spread + .02), .50).dx, o(.5 + s * (spread + .02), .50).dy)
        ..lineTo(o(.5 + s * .22, .64).dx, o(.5 + s * .22, .64).dy)
        ..close();
      canvas.drawPath(path, Paint()..shader = metal(Rect.fromLTWH(0, 0, w, h)));
      canvas.drawPath(path, edge);
    }

    // التاج: ريشات فوق الدرع (تزيد مع المستوى)
    final spikes = 3 + (level >= 6 ? 2 : 0) + (level >= 10 ? 2 : 0);
    for (var i = 0; i < spikes; i++) {
      final t = spikes == 1 ? 0.0 : (i / (spikes - 1)) * 2 - 1; // -1..1
      final cx = .5 + t * .15;
      final tipY = .06 + (t.abs()) * .06 - (i == spikes ~/ 2 ? .04 : 0);
      final sp = Path()
        ..moveTo(o(cx - .03, .20).dx, o(cx - .03, .20).dy)
        ..lineTo(o(cx, tipY).dx, o(cx, tipY).dy)
        ..lineTo(o(cx + .03, .20).dx, o(cx + .03, .20).dy)
        ..close();
      canvas.drawPath(sp, Paint()..shader = metal(Rect.fromLTWH(0, 0, w, h)));
      canvas.drawPath(sp, edge);
    }

    // الدرع
    final shield = Path()
      ..moveTo(o(.5, .16).dx, o(.5, .16).dy)
      ..quadraticBezierTo(o(.30, .20).dx, o(.30, .20).dy, o(.24, .30).dx, o(.24, .30).dy)
      ..lineTo(o(.24, .54).dx, o(.24, .54).dy)
      ..quadraticBezierTo(o(.26, .70).dx, o(.26, .70).dy, o(.5, .84).dx, o(.5, .84).dy)
      ..quadraticBezierTo(o(.74, .70).dx, o(.74, .70).dy, o(.76, .54).dx, o(.76, .54).dy)
      ..lineTo(o(.76, .30).dx, o(.76, .30).dy)
      ..quadraticBezierTo(o(.70, .20).dx, o(.70, .20).dy, o(.5, .16).dx, o(.5, .16).dy)
      ..close();
    canvas.drawPath(shield, Paint()..shader = metal(Rect.fromLTWH(w * .2, h * .15, w * .6, h * .7)));
    canvas.drawPath(shield, edge..strokeWidth = w * .012);

    // الحلقة الداخلية
    canvas.drawCircle(o(.5, .46), w * .185, Paint()..color = p.dark.withValues(alpha: .85));
    canvas.drawCircle(o(.5, .46), w * .185, Paint()..style = PaintingStyle.stroke..strokeWidth = w * .014..color = p.light);

    // الجوهرة بأوجه
    final top = o(.5, .31), right = o(.61, .45), bottom = o(.5, .62), left = o(.39, .45), mid = o(.5, .45);
    void facet(List<Offset> pts, Color c) {
      final f = Path()..addPolygon(pts, true);
      canvas.drawPath(f, Paint()..color = c);
    }
    facet([top, right, mid], Color.lerp(p.gem, p.gemLight, .55)!);
    facet([top, mid, left], p.gemLight);
    facet([right, bottom, mid], p.gem);
    facet([left, mid, bottom], Color.lerp(p.gem, p.dark, .35)!);
    canvas.drawPath(Path()..addPolygon([top, right, bottom, left], true), Paint()..style = PaintingStyle.stroke..strokeWidth = w * .007..color = p.light.withValues(alpha: .9));

    // الشريط
    final rib = RRect.fromRectAndRadius(Rect.fromLTRB(w * .30, h * .72, w * .70, h * .84), Radius.circular(h * .03));
    canvas.drawRRect(rib, Paint()..shader = LinearGradient(colors: [p.dark, p.mid.withValues(alpha: .9), p.dark]).createShader(rib.outerRect));
    canvas.drawRRect(rib, edge..strokeWidth = w * .007);
    final tp = TextPainter(
      text: TextSpan(text: 'VIP$level', style: TextStyle(fontSize: h * .065, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(w * .5 - tp.width / 2, h * .78 - tp.height / 2));

    // بريق
    final rnd = math.Random(level * 7);
    for (var i = 0; i < 9; i++) {
      final a = rnd.nextDouble() * math.pi * 2, r = w * (.36 + rnd.nextDouble() * .12);
      final c = Offset(w * .5 + math.cos(a) * r, h * .46 + math.sin(a) * r * .9);
      canvas.drawCircle(c, w * (.004 + rnd.nextDouble() * .005), Paint()..color = p.light.withValues(alpha: .35 + .5 * ((shimmer + i / 9) % 1)));
    }
  }

  @override
  bool shouldRepaint(VipBadgePainter oldDelegate) => oldDelegate.level != level || oldDelegate.shimmer != shimmer;
}
