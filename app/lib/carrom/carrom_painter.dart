// الرسم: اللوحة (ثابتة ومخزّنة)، الأقراص والتصويب (متحرّكة)، الطاولة، والأفاتار الكرتوني.
// كل الرسم بإحداثيات «وحدات اللوحة»؛ المنظور ثلاثي الأبعاد يُطبَّق من الخارج عبر Transform.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'carrom_game.dart';
import 'carrom_physics.dart';
import 'carrom_projection.dart';

/// سماكة الإطار الخشبي حول ساحة اللعب (بوحدات اللوحة) والمقاس الكلي.
const double kFrame = 78;
const double kTotal = kBoard + 2 * kFrame;

Color _rgb(int rgb, [double a = 1]) => Color.fromRGBO((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, a);

// ───────────────────────── اللوحة الثابتة ─────────────────────────

class CarromBoardPainter extends CustomPainter {
  ui.Picture? _pic;
  Size _picSize = Size.zero;

  @override
  void paint(Canvas canvas, Size size) {
    if (_pic == null || _picSize != size) {
      final rec = ui.PictureRecorder();
      _draw(Canvas(rec), size);
      _pic = rec.endRecording();
      _picSize = size;
    }
    canvas.drawPicture(_pic!);
  }

  @override
  bool shouldRepaint(covariant CarromBoardPainter oldDelegate) => false;

  void _draw(Canvas c, Size size) {
    final u = size.width / kTotal;
    c.scale(u);
    final rnd = math.Random(11);

    // الإطار الخشبي
    final outer = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, kTotal, kTotal), const Radius.circular(70));
    c.drawRRect(
      outer,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          const Offset(kTotal, kTotal),
          [_rgb(0xB06A36), _rgb(0x82431F), _rgb(0x4F2511)],
          const [0, 0.5, 1],
        ),
    );
    c.save();
    c.clipRRect(outer);
    for (var i = 0; i < 70; i++) {
      final y = rnd.nextDouble() * kTotal;
      final p = Path()
        ..moveTo(0, y)
        ..quadraticBezierTo(kTotal * .5, y + (rnd.nextDouble() - .5) * 26, kTotal, y + (rnd.nextDouble() - .5) * 14);
      c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 + rnd.nextDouble() * 2.4
          ..color = rnd.nextBool() ? _rgb(0x3A1B0A, .20) : _rgb(0xE0A267, .13),
      );
    }
    c.restore();
    // حافة لامعة على الإطار + ظلّ عند ساحة اللعب
    c.drawRRect(
      outer.deflate(4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = _rgb(0xE9B27A, .55),
    );
    c.drawRRect(
      outer.deflate(15),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _rgb(0x2C1308, .55),
    );
    const lipRect = Rect.fromLTWH(kFrame - 16, kFrame - 16, kBoard + 32, kBoard + 32);
    c.drawRRect(
      RRect.fromRectAndRadius(lipRect, const Radius.circular(22)),
      Paint()
        ..shader = ui.Gradient.linear(lipRect.topLeft, lipRect.bottomRight, [_rgb(0x3B1C0B), _rgb(0x7B4322)]),
    );

    // ساحة اللعب
    c.translate(kFrame, kFrame);
    const field = Rect.fromLTWH(0, 0, kBoard, kBoard);
    c.drawRect(
      field,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(kBoard / 2, kBoard / 2),
          720,
          [_rgb(0xF6DDAF), _rgb(0xE9C892), _rgb(0xD8AC70)],
          const [0, 0.62, 1],
        ),
    );
    c.save();
    c.clipRect(field);
    for (var i = 0; i < 90; i++) {
      final y = rnd.nextDouble() * kBoard;
      final p = Path()
        ..moveTo(-10, y)
        ..cubicTo(kBoard * .3, y + (rnd.nextDouble() - .5) * 22, kBoard * .7, y + (rnd.nextDouble() - .5) * 22, kBoard + 10, y + (rnd.nextDouble() - .5) * 12);
      c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8 + rnd.nextDouble() * 2.2
          ..color = _rgb(0x8A5A2B, .05 + rnd.nextDouble() * .08),
      );
    }
    // ظلّ داخلي من الإطار
    c.drawRect(
      field.inflate(6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 30
        ..color = _rgb(0x000000, .34)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    c.restore();

    // خطوط الضرب الأربعة + الأسهم القطرية
    for (var i = 0; i < 4; i++) {
      c.save();
      c.translate(kBoard / 2, kBoard / 2);
      c.rotate(i * math.pi / 2);
      c.translate(-kBoard / 2, -kBoard / 2);
      _baseline(c);
      _diagonalArrow(c);
      c.restore();
    }

    _center(c);

    for (final p in CarromWorld.pockets) {
      _pocket(c, p.x, p.y);
    }
  }

  void _baseline(Canvas c) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..color = _rgb(0x5B2E14, .9);
    c.drawRRect(RRect.fromLTRBR(kBaseX0, kBaseY - 14, kBaseX1, kBaseY + 14, const Radius.circular(14)), line);
    for (final x in [kBaseX0, kBaseX1]) {
      final o = Offset(x, kBaseY);
      c.drawCircle(
        o,
        19,
        Paint()
          ..shader = ui.Gradient.radial(o.translate(-5, -5), 26, [_rgb(0xFF6B5C), _rgb(0xD1302A), _rgb(0x8F1B17)], const [0, .55, 1]),
      );
      c.drawCircle(o, 19, line);
    }
  }

  void _diagonalArrow(Canvas c) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = _rgb(0x5B2E14, .92);
    const a = Offset(118, 118), b = Offset(352, 352);
    c.drawLine(a, b, p);
    // رأس السهم عند الزاوية
    for (final s in [-1.0, 1.0]) {
      final ang = math.pi / 4 + math.pi + s * 0.5;
      c.drawLine(a, a + Offset(math.cos(ang), math.sin(ang)) * 34, p);
    }
    // قوس (كتف) عند طرف المركز
    c.drawLine(b, b.translate(-38, 0), p);
    c.drawLine(b, b.translate(0, -38), p);
  }

  void _center(Canvas c) {
    const o = Offset(kBoard / 2, kBoard / 2);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..color = _rgb(0x5B2E14, .9);
    c.drawCircle(o, 150, line);
    c.drawCircle(
      o,
      62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _rgb(0x5B2E14, .55),
    );
    // بتلات زخرفية حمراء داكنة حول العنقود
    final petal = Paint()..color = _rgb(0x8B2A1E, .5);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + math.pi / 8;
      final tip = o + Offset(math.cos(a), math.sin(a)) * 136;
      final l = o + Offset(math.cos(a - .16), math.sin(a - .16)) * 78;
      final r = o + Offset(math.cos(a + .16), math.sin(a + .16)) * 78;
      c.drawPath(
        Path()
          ..moveTo(l.dx, l.dy)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(r.dx, r.dy)
          ..close(),
        petal,
      );
    }
  }

  void _pocket(Canvas c, double x, double y) {
    final o = Offset(x, y);
    // اتجاه نحو مركز اللوحة
    final dir = Offset(kBoard / 2 - x, kBoard / 2 - y);
    final d = dir / dir.distance;
    final perp = Offset(-d.dy, d.dx);
    // كتف ذهبي مثلّث يشير للداخل
    final tip = o + d * (kPocketVisR + 30);
    final wedge = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo((o + perp * 34 + d * 8).dx, (o + perp * 34 + d * 8).dy)
      ..lineTo((o - perp * 34 + d * 8).dx, (o - perp * 34 + d * 8).dy)
      ..close();
    c.drawPath(
      wedge,
      Paint()..shader = ui.Gradient.linear(o, tip, [_rgb(0xF4C75A), _rgb(0xC48A22)]),
    );
    c.drawPath(
      wedge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _rgb(0x6B4210, .8),
    );
    // الحفرة
    c.drawCircle(
      o,
      kPocketVisR,
      Paint()..shader = ui.Gradient.radial(o, kPocketVisR, [_rgb(0x000000), _rgb(0x0C0703), _rgb(0x2A1707)], const [0, .75, 1]),
    );
    c.drawCircle(
      o,
      kPocketVisR + 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = _rgb(0xE2B04A),
    );
  }
}

// ───────────────────────── الأقراص والتصويب ─────────────────────────

class CarromDiscsPainter extends CustomPainter {
  final CarromGame game;
  CarromDiscsPainter(this.game, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / kTotal;
    canvas.scale(u);
    canvas.translate(kFrame, kFrame);
    final w = game.world;

    final coins = w.discs.where((d) => d.isCoin && !(d.pocketed && d.sink >= 1)).toList()..sort((a, b) => a.y.compareTo(b.y));
    for (final d in coins) {
      _disc(canvas, d);
    }

    final st = w.striker;
    final showStriker = !(st.pocketed && st.sink >= 1);
    if (game.phase == CarromPhase.aiming && game.aiming && showStriker) {
      _aim(canvas);
    }
    if (showStriker) {
      final active = game.phase == CarromPhase.aiming && !game.paused;
      if (active) _strikerGlow(canvas, st);
      _disc(canvas, st);
    }
  }

  @override
  bool shouldRepaint(covariant CarromDiscsPainter oldDelegate) => true;

  void _strikerGlow(Canvas c, Disc st) {
    final o = Offset(st.x, st.y);
    final ok = game.strikerValid;
    final base = ok ? 0xFFC83C : 0xFF3B30;
    c.drawCircle(
      o,
      st.r * 1.75,
      Paint()..shader = ui.Gradient.radial(o, st.r * 1.75, [_rgb(base, .55), _rgb(base, 0)], const [0.55, 1]),
    );
    c.drawCircle(
      o,
      st.r + 4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = _rgb(base, .95),
    );
  }

  void _disc(Canvas c, Disc d) {
    var x = d.x, y = d.y, r = d.r;
    var alpha = 1.0;
    if (d.pocketed) {
      final t = Curves.easeIn.transform(d.sink.clamp(0.0, 1.0).toDouble());
      final p = CarromWorld.pockets[d.pocket < 0 ? 0 : d.pocket];
      x += (p.x - x) * t;
      y += (p.y - y) * t;
      r *= 1 - 0.45 * t;
      alpha = 1 - 0.5 * t;
    }
    final o = Offset(x, y);
    final List<Color> face;
    final Color side;
    final Color ring;
    switch (d.kind) {
      case DiscKind.black:
        face = [_rgb(0x5A5A62), _rgb(0x24242A), _rgb(0x0B0B0D)];
        side = _rgb(0x050506);
        ring = _rgb(0xFFFFFF, .16);
      case DiscKind.white:
        face = [_rgb(0xFFFBF1), _rgb(0xEADFC6), _rgb(0xBFAE8B)];
        side = _rgb(0x9A8A6B);
        ring = _rgb(0x7A6A4C, .35);
      case DiscKind.queen:
        face = [_rgb(0xFF7B6E), _rgb(0xD92B2B), _rgb(0x8A1010)];
        side = _rgb(0x5C0A0A);
        ring = _rgb(0xFFFFFF, .28);
      case DiscKind.striker:
        face = [_rgb(0xFFFFFF), _rgb(0xF3E9D6), _rgb(0xCDBD9E)];
        side = _rgb(0xA5946F);
        ring = _rgb(0x8A7650, .5);
    }
    // ظل على اللوحة
    c.drawCircle(
      o.translate(2, r * .32),
      r * 1.04,
      Paint()
        ..color = _rgb(0x000000, .34 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    // جانب القرص (السماكة)
    final th = r * .22;
    c.drawCircle(o.translate(0, th), r, Paint()..color = side.withAlpha((255 * alpha).round()));
    // الوجه العلوي
    c.drawCircle(
      o,
      r,
      Paint()
        ..shader = ui.Gradient.radial(o.translate(-r * .32, -r * .36), r * 1.5, [
          face[0].withAlpha((255 * alpha).round()),
          face[1].withAlpha((255 * alpha).round()),
          face[2].withAlpha((255 * alpha).round()),
        ], const [0, .55, 1]),
    );
    c.drawCircle(
      o,
      r * .66,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .09
        ..color = ring,
    );
    c.drawCircle(
      o,
      r - r * .04,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .08
        ..color = _rgb(0x000000, .22),
    );
    // لمعة
    c.drawArc(
      Rect.fromCircle(center: o, radius: r * .82),
      math.pi * 1.08,
      math.pi * .42,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = r * .1
        ..color = _rgb(0xFFFFFF, .38 * alpha),
    );
    if (d.kind == DiscKind.striker) _star(c, o, r);
    if (d.kind == DiscKind.queen) {
      c.drawCircle(o, r * .28, Paint()..color = _rgb(0x7A0D0D, .55 * alpha));
    }
  }

  void _star(Canvas c, Offset o, double r) {
    final p = Path();
    for (var i = 0; i < 16; i++) {
      final a = -math.pi / 2 + i * math.pi / 8;
      final rr = i.isEven ? r * .56 : r * .26;
      final pt = o + Offset(math.cos(a), math.sin(a)) * rr;
      if (i == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    p.close();
    c.drawPath(p, Paint()..color = _rgb(0x6B4A2B, .85));
    c.drawCircle(o, r * .16, Paint()..color = _rgb(0xF3E9D6));
  }

  void _aim(Canvas c) {
    final res = game.world.predictAim(game.aimDx, game.aimDy);
    final st = game.world.striker;
    final path = res.path;
    // نقاط منقّطة بطول المسار
    var travelled = 0.0;
    const gap = 24.0;
    var carry = 36.0; // نبدأ بعد حافة الضارب
    for (var i = 0; i + 1 < path.length; i++) {
      final a = path[i], b = path[i + 1];
      final seg = math.sqrt(math.pow(b.x - a.x, 2) + math.pow(b.y - a.y, 2));
      if (seg < 1e-6) continue;
      final ux = (b.x - a.x) / seg, uy = (b.y - a.y) / seg;
      var s = carry;
      while (s < seg) {
        final fade = (1 - (travelled + s) / 1500).clamp(.3, 1.0).toDouble();
        c.drawCircle(Offset(a.x + ux * s, a.y + uy * s), 4.6, Paint()..color = _rgb(0xFFFFFF, .92 * fade));
        s += gap;
      }
      carry = s - seg;
      travelled += seg;
    }
    // الضارب الشبح لحظة الاصطدام + اتجاه القرص المضروب
    if (res.contact != null && res.hit != null) {
      final cp = Offset(res.contact!.x, res.contact!.y);
      c.drawCircle(
        cp,
        kStrikerR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = _rgb(0xFFFFFF, .75),
      );
      final hd = res.targetDir!;
      final ho = Offset(res.hit!.x, res.hit!.y);
      for (var s = res.hit!.r + 12; s < res.hit!.r + 120; s += 20) {
        c.drawCircle(ho + Offset(hd.x, hd.y) * s, 3.6, Paint()..color = _rgb(0xFFE08A, .85));
      }
    }
    // سهم القوة
    final power = game.aimPower;
    final dir = Offset(game.aimDx, game.aimDy);
    final from = Offset(st.x, st.y) + dir * (st.r + 8);
    final len = 36 + 150 * power;
    final to = from + dir * len;
    final col = Color.lerp(_rgb(0x4CD964), _rgb(0xFF3B30), power)!;
    final perp = Offset(-dir.dy, dir.dx);
    final shaft = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 9
      ..color = _rgb(0x000000, .45);
    c.drawLine(from, to, shaft);
    c.drawLine(
      from,
      to,
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 5.5
        ..color = col,
    );
    final head = Path()
      ..moveTo((to + dir * 22).dx, (to + dir * 22).dy)
      ..lineTo((to + perp * 15).dx, (to + perp * 15).dy)
      ..lineTo((to - perp * 15).dx, (to - perp * 15).dy)
      ..close();
    c.drawPath(
      head,
      Paint()
        ..color = _rgb(0x000000, .45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    c.drawPath(head, Paint()..color = col);
  }
}

/// ظلّ اللوحة المائلة على الطاولة (بإحداثيات الشاشة).
class CarromShadowPainter extends CustomPainter {
  final BoardProjection proj;
  const CarromShadowPainter(this.proj);

  @override
  void paint(Canvas canvas, Size size) {
    final s = proj.s;
    final pts = [proj.project(0, 0), proj.project(s, 0), proj.project(s, s), proj.project(0, s)];
    final path = Path()..moveTo(pts[0].$1, pts[0].$2 + 14);
    for (final p in pts.skip(1)) {
      path.lineTo(p.$1, p.$2 + 14);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = _rgb(0x000000, .5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
  }

  @override
  bool shouldRepaint(covariant CarromShadowPainter oldDelegate) => oldDelegate.proj.s != proj.s;
}

// ───────────────────────── الطاولة والنبتة ─────────────────────────

class CarromTablePainter extends CustomPainter {
  const CarromTablePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          [_rgb(0x3A1E0F), _rgb(0x5C3118), _rgb(0x2B160A)],
          const [0, .5, 1],
        ),
    );
    final rnd = math.Random(5);
    for (var i = 0; i < 60; i++) {
      final y = rnd.nextDouble() * size.height;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y + (rnd.nextDouble() - .5) * 18),
        Paint()
          ..strokeWidth = .8 + rnd.nextDouble() * 2
          ..color = rnd.nextBool() ? _rgb(0x000000, .12) : _rgb(0xD39A60, .06),
      );
    }
    // وهج دافئ في المنتصف وتعتيم الأطراف
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          rect.center,
          size.longestSide * .62,
          [_rgb(0xFFB45A, .22), _rgb(0x000000, 0), _rgb(0x000000, .5)],
          const [0, .55, 1],
        ),
    );
    _plant(canvas, Offset(size.width * .055, size.height * .30), size.height * .0030);
  }

  void _plant(Canvas c, Offset base, double k) {
    c.save();
    c.translate(base.dx, base.dy);
    c.scale(k);
    // أوراق
    for (var i = 0; i < 7; i++) {
      final a = -math.pi / 2 + (i - 3) * .42;
      c.save();
      c.rotate(a + math.pi / 2);
      final leaf = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(34, -70, 0, -150 + (i % 2) * 24)
        ..quadraticBezierTo(-34, -70, 0, 0);
      c.drawPath(
        leaf,
        Paint()..shader = ui.Gradient.linear(const Offset(0, 0), const Offset(0, -150), [_rgb(0x1E6B2A), _rgb(0x5CC24A)]),
      );
      c.drawLine(
        const Offset(0, -4),
        const Offset(0, -120),
        Paint()
          ..color = _rgb(0x0E3A16, .5)
          ..strokeWidth = 2,
      );
      c.restore();
    }
    // الأصيص
    final pot = Path()
      ..moveTo(-52, 0)
      ..lineTo(52, 0)
      ..lineTo(40, 96)
      ..quadraticBezierTo(0, 108, -40, 96)
      ..close();
    c.drawPath(pot, Paint()..shader = ui.Gradient.linear(const Offset(-52, 0), const Offset(52, 0), [_rgb(0xFFF3DD), _rgb(0xDCCBAA)]));
    c.restore();
  }

  @override
  bool shouldRepaint(covariant CarromTablePainter oldDelegate) => false;
}

// ───────────────────────── الأفاتار الكرتوني ─────────────────────────

class CartoonAvatarPainter extends CustomPainter {
  final bool female;
  const CartoonAvatarPainter({required this.female});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.save();
    canvas.scale(s / 100);
    final bg = female ? [_rgb(0xFF9BD2), _rgb(0xB65AF0)] : [_rgb(0x5BB7FF), _rgb(0x2D6BFF)];
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()..shader = ui.Gradient.linear(const Offset(0, 0), const Offset(0, 100), bg),
    );
    // الكتفان (هودي)
    final hood = female ? _rgb(0xE23FA0) : _rgb(0x2E55D6);
    canvas.drawOval(const Rect.fromLTWH(8, 74, 84, 56), Paint()..color = hood);
    // الرقبة
    final skin = _rgb(0xF2C7A0);
    canvas.drawRect(const Rect.fromLTWH(41, 62, 18, 18), Paint()..color = _rgb(0xD9A47C));
    // شعر خلفي للأنثى
    final hair = female ? _rgb(0x6A3B22) : _rgb(0x2B1A12);
    if (female) {
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(20, 24, 60, 62), const Radius.circular(28)), Paint()..color = hair);
    }
    // الوجه
    canvas.drawOval(const Rect.fromLTWH(27, 24, 46, 52), Paint()..color = skin);
    // الشعر الأمامي
    final cap = Path()
      ..moveTo(25, 46)
      ..quadraticBezierTo(24, 16, 50, 15)
      ..quadraticBezierTo(76, 16, 75, 46)
      ..quadraticBezierTo(66, 30, 50, 31)
      ..quadraticBezierTo(34, 30, 25, 46)
      ..close();
    canvas.drawPath(cap, Paint()..color = hair);
    // لحية للذكر
    if (!female) {
      final beard = Path()
        ..moveTo(28, 52)
        ..quadraticBezierTo(30, 80, 50, 80)
        ..quadraticBezierTo(70, 80, 72, 52)
        ..quadraticBezierTo(66, 62, 50, 62)
        ..quadraticBezierTo(34, 62, 28, 52)
        ..close();
      canvas.drawPath(beard, Paint()..color = hair);
    }
    // العينان والابتسامة
    final eye = Paint()..color = _rgb(0x2A1A12);
    canvas.drawCircle(const Offset(40, 50), 3.2, eye);
    canvas.drawCircle(const Offset(60, 50), 3.2, eye);
    canvas.drawCircle(const Offset(41, 49), 1, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(61, 49), 1, Paint()..color = Colors.white);
    canvas.drawArc(
      const Rect.fromLTWH(41, 54, 18, 12),
      .2,
      math.pi - .4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.4
        ..color = female ? _rgb(0xC8424F) : Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CartoonAvatarPainter oldDelegate) => oldDelegate.female != female;
}
