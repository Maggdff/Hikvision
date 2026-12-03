// ignore_for_file: avoid_renaming_method_parameters
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// نسبة سمك الإطار الذهبي إلى ضلع اللوحة.
const double kChessFrame = 0.072;

/// رسم لوحة الشطرنج: إطار ذهبي بزخارف زوايا، حزام داكن بالأحرف والأرقام الذهبية،
/// ومربعات رخام عاجي وخشب جوز. نمط الألوان مستقل عن القلب (dark ⇔ (col+row) فردي على الشاشة).
class ChessBoardArt extends CustomPainter {
  final bool flipped;
  const ChessBoardArt(this.flipped);

  static const _gold = [Color(0xFFFFE9A0), Color(0xFFD6A23A), Color(0xFF8A5A12), Color(0xFFE6B84F)];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final f = s * kChessFrame;
    final all = Rect.fromLTWH(0, 0, s, s);
    final outer = RRect.fromRectAndRadius(all, Radius.circular(s * .03));

    // ظل اللوحة
    canvas.drawRRect(outer.shift(Offset(0, s * .015)), Paint()..color = Colors.black.withValues(alpha: .5)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * .02));
    // الإطار الذهبي
    canvas.drawRRect(
      outer,
      Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: _gold, stops: [0, .35, .7, 1]).createShader(all),
    );
    canvas.drawRRect(outer.deflate(s * .004), Paint()..style = PaintingStyle.stroke..strokeWidth = s * .003..color = Colors.white.withValues(alpha: .45));
    // الحزام الداكن (للأحرف والأرقام)
    final band = RRect.fromRectAndRadius(all.deflate(f * .26), Radius.circular(s * .018));
    canvas.drawRRect(
      band,
      Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A1A10), Color(0xFF140C07)]).createShader(all),
    );
    // عروق رخام ذهبية خفيفة على الحزام
    final r = math.Random(21);
    final vein = Paint()..style = PaintingStyle.stroke..strokeWidth = s * .0016;
    canvas.save();
    canvas.clipRRect(band);
    for (var i = 0; i < 16; i++) {
      vein.color = const Color(0xFFE2B04A).withValues(alpha: .10 + r.nextDouble() * .14);
      final p = Path()..moveTo(r.nextDouble() * s, 0);
      for (var k = 1; k <= 4; k++) {
        p.lineTo(r.nextDouble() * s, s * k / 4);
      }
      canvas.drawPath(p, vein);
    }
    canvas.restore();

    // المربعات
    final cell = (s - 2 * f) / 8;
    final field = Rect.fromLTWH(f, f, cell * 8, cell * 8);
    canvas.save();
    canvas.clipRect(field);
    for (var row = 0; row < 8; row++) {
      for (var col = 0; col < 8; col++) {
        final rect = Rect.fromLTWH(f + col * cell, f + row * cell, cell, cell);
        final dark = (row + col).isOdd;
        _square(canvas, rect, dark, row * 8 + col);
      }
    }
    canvas.restore();
    // خط ذهبي رفيع حول المربعات
    canvas.drawRect(field.inflate(s * .0025), Paint()..style = PaintingStyle.stroke..strokeWidth = s * .004..color = const Color(0xFFE2B04A));

    // الأحرف والأرقام الذهبية
    final labelStyle = TextStyle(color: const Color(0xFFF2C65C), fontSize: f * .46, fontWeight: FontWeight.w700, height: 1);
    for (var i = 0; i < 8; i++) {
      final file = String.fromCharCode(97 + (flipped ? 7 - i : i));
      final rank = '${flipped ? i + 1 : 8 - i}';
      final cx = f + cell * (i + .5);
      final cy = f + cell * (i + .5);
      _label(canvas, file, Offset(cx, f * .62), labelStyle);
      _label(canvas, file, Offset(cx, s - f * .62), labelStyle);
      _label(canvas, rank, Offset(f * .62, cy), labelStyle);
      _label(canvas, rank, Offset(s - f * .62, cy), labelStyle);
    }

    // زخارف الزوايا
    for (final c in [
      [0.0, 0.0, 1.0, 1.0],
      [s, 0.0, -1.0, 1.0],
      [0.0, s, 1.0, -1.0],
      [s, s, -1.0, -1.0],
    ]) {
      _corner(canvas, Offset(c[0], c[1]), c[2], c[3], f);
    }
  }

  void _label(Canvas canvas, String t, Offset c, TextStyle st) {
    final tp = TextPainter(text: TextSpan(text: t, style: st), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  void _square(Canvas canvas, Rect rect, bool dark, int seed) {
    final rnd = math.Random(seed * 7919 + 13);
    if (dark) {
      canvas.drawRect(
        rect,
        Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF86461F), Color(0xFF5A2D10), Color(0xFF6E3817)]).createShader(rect),
      );
      final g = Paint()..style = PaintingStyle.stroke..strokeWidth = rect.width * .018;
      for (var i = 0; i < 5; i++) {
        g.color = (rnd.nextBool() ? const Color(0xFF2A1206) : const Color(0xFFC98A52)).withValues(alpha: .16 + rnd.nextDouble() * .12);
        final y = rect.top + rect.height * (.1 + .2 * i + rnd.nextDouble() * .08);
        final p = Path()..moveTo(rect.left, y);
        p.quadraticBezierTo(rect.center.dx, y + (rnd.nextDouble() - .5) * rect.height * .12, rect.right, y + (rnd.nextDouble() - .5) * rect.height * .08);
        canvas.drawPath(p, g);
      }
    } else {
      canvas.drawRect(
        rect,
        Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFAEFD3), Color(0xFFEBD6A9), Color(0xFFF3E3BD)]).createShader(rect),
      );
      final v = Paint()..style = PaintingStyle.stroke..strokeWidth = rect.width * .012;
      for (var i = 0; i < 3; i++) {
        v.color = const Color(0xFF9A7A48).withValues(alpha: .12 + rnd.nextDouble() * .14);
        final p = Path()..moveTo(rect.left + rnd.nextDouble() * rect.width, rect.top);
        p.cubicTo(
          rect.left + rnd.nextDouble() * rect.width, rect.top + rect.height * .35,
          rect.left + rnd.nextDouble() * rect.width, rect.top + rect.height * .65,
          rect.left + rnd.nextDouble() * rect.width, rect.bottom,
        );
        canvas.drawPath(p, v);
      }
    }
    // لمعة علوية وظل سفلي خفيفان لإحساس بالعمق
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: .10), Colors.transparent, Colors.black.withValues(alpha: .10)],
        ).createShader(rect),
    );
  }

  /// زخرفة زاوية: كتف ذهبي مقوّس مع جوهرة وفصوص.
  void _corner(Canvas canvas, Offset o, double sx, double sy, double f) {
    final len = f * 2.5;
    Offset p(double x, double y) => Offset(o.dx + sx * x, o.dy + sy * y);
    final path = Path()
      ..moveTo(p(0, 0).dx, p(0, 0).dy)
      ..lineTo(p(len, 0).dx, p(len, 0).dy)
      ..quadraticBezierTo(p(len * .55, f * .55).dx, p(len * .55, f * .55).dy, p(f * 1.05, f * 1.05).dx, p(f * 1.05, f * 1.05).dy)
      ..quadraticBezierTo(p(f * .55, len * .55).dx, p(f * .55, len * .55).dy, p(0, len).dx, p(0, len).dy)
      ..close();
    final b = path.getBounds();
    canvas.drawPath(path, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: _gold, stops: [0, .35, .7, 1]).createShader(b));
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = f * .06..color = const Color(0xFF5A3B0E));
    // نجمة/جوهرة
    final c = p(f * .5, f * .5);
    final star = Path();
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final rad = i.isEven ? f * .42 : f * .17;
      final q = Offset(c.dx + math.cos(a) * rad, c.dy + math.sin(a) * rad);
      i == 0 ? star.moveTo(q.dx, q.dy) : star.lineTo(q.dx, q.dy);
    }
    star.close();
    canvas.drawPath(star, Paint()..color = const Color(0xFF5A3B0E).withValues(alpha: .85));
    canvas.drawCircle(c, f * .15, Paint()..shader = const RadialGradient(center: Alignment(-.3, -.4), colors: [Colors.white, Color(0xFF8E6BE0), Color(0xFF3B1F7A)]).createShader(Rect.fromCircle(center: c, radius: f * .15)));
  }

  @override
  bool shouldRepaint(covariant ChessBoardArt old) => old.flipped != flipped;
}

/// خلفية رخام داكن بعروق ذهبية وتوهّج علوي.
class ChessBackdrop extends CustomPainter {
  const ChessBackdrop();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1B1D33), Color(0xFF0E0F1C), Color(0xFF161226)]).createShader(rect),
    );
    final r = math.Random(8);
    final v = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < 26; i++) {
      v.strokeWidth = .6 + r.nextDouble() * 1.4;
      v.color = (i.isEven ? const Color(0xFFE2B04A) : const Color(0xFF8A93C9)).withValues(alpha: .05 + r.nextDouble() * .09);
      final p = Path()..moveTo(r.nextDouble() * size.width, -10);
      var y = 0.0;
      while (y < size.height) {
        y += 60 + r.nextDouble() * 90;
        p.quadraticBezierTo(r.nextDouble() * size.width, y - 40, r.nextDouble() * size.width, y);
      }
      canvas.drawPath(p, v);
    }
    canvas.drawRect(
      rect,
      Paint()..shader = RadialGradient(center: const Alignment(0, -.85), radius: .9, colors: [const Color(0xFFFFC857).withValues(alpha: .22), Colors.transparent]).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()..shader = RadialGradient(center: Alignment.center, radius: 1.15, colors: [Colors.transparent, Colors.black.withValues(alpha: .5)]).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant ChessBackdrop old) => false;
}
