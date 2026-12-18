// ignore_for_file: avoid_renaming_method_parameters
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'model.dart';
import '../tabletop/geometry.dart';
import '../tabletop/models.dart';
import '../tabletop/view.dart';

/// رسم لوحة الكاروم بالكود (تصميم أصلي): إطار خشبي، سطح فاتح بعروق، جيوب نحاسية، خطوط الضارب والأسهم.
/// إحداثيات الرسم: إطار بسمك kFrame حول لوحة 1000×1000.
const double kFrame = 70;
const double kTotal = kBoard + 2 * kFrame;

class BoardArt extends CustomPainter {
  const BoardArt();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / kTotal;
    canvas.save();
    canvas.scale(s);

    // ظل اللوحة على الطاولة
    final outer = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, kTotal, kTotal), const Radius.circular(78));
    canvas.drawRRect(outer.shift(const Offset(0, 22)), Paint()..color = Colors.black.withValues(alpha: .45)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26));

    // الإطار الخشبي
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFB36A36), Color(0xFF7A431F), Color(0xFF4F2813)],
        ).createShader(const Rect.fromLTWH(0, 0, kTotal, kTotal)),
    );
    // عروق الإطار + حواف مضيئة
    final rnd = math.Random(11);
    final grain = Paint()..style = PaintingStyle.stroke..strokeWidth = 2.2;
    for (var i = 0; i < 40; i++) {
      grain.color = (i.isEven ? Colors.black : Colors.white).withValues(alpha: .07);
      final y = rnd.nextDouble() * kTotal;
      canvas.drawLine(Offset(0, y), Offset(kTotal, y + rnd.nextDouble() * 20 - 10), grain);
    }
    canvas.drawRRect(outer.deflate(4), Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = Colors.white.withValues(alpha: .22));
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(kFrame - 14, kFrame - 14, kBoard + 28, kBoard + 28), const Radius.circular(26)),
      Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = const Color(0xFF3A1D0D),
    );

    // سطح اللعب
    canvas.translate(kFrame, kFrame);
    const field = Rect.fromLTWH(0, 0, kBoard, kBoard);
    canvas.drawRect(
      field,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF1D3A3), Color(0xFFE2B97F), Color(0xFFD6A96B)],
        ).createShader(field),
    );
    final r2 = math.Random(5);
    final vein = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6;
    for (var i = 0; i < 90; i++) {
      vein.color = const Color(0xFF8A5A2B).withValues(alpha: .05 + r2.nextDouble() * .07);
      final y = r2.nextDouble() * kBoard;
      final p = Path()..moveTo(0, y);
      for (var x = 0.0; x <= kBoard; x += 125) {
        p.lineTo(x, y + math.sin(x / 190 + i) * 7 + r2.nextDouble() * 3);
      }
      canvas.drawPath(p, vein);
    }
    // ظلال داخلية على الحواف لإحساس الغور
    for (var k = 0; k < 4; k++) {
      canvas.save();
      canvas.translate(kBoard / 2, kBoard / 2);
      canvas.rotate(k * math.pi / 2);
      canvas.translate(-kBoard / 2, -kBoard / 2);
      const strip = Rect.fromLTWH(0, 0, kBoard, 34);
      canvas.drawRect(
        strip,
        Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withValues(alpha: .28), Colors.transparent]).createShader(strip),
      );
      canvas.restore();
    }

    final line = Paint()..style = PaintingStyle.stroke..strokeWidth = 3.4..color = const Color(0xFF4A2A14).withValues(alpha: .85)..strokeCap = StrokeCap.round;
    final thin = Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFF4A2A14).withValues(alpha: .7);
    final red = Paint()..color = const Color(0xFFD33A2C);
    final redRim = Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFF5A1A12);

    // مركز اللوحة
    const c = Offset(kBoard / 2, kBoard / 2);
    canvas.drawCircle(c, 172, line);
    canvas.drawCircle(c, 152, thin);
    for (var i = 0; i < 8; i++) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(i * math.pi / 4);
      canvas.drawOval(const Rect.fromLTWH(-16, -148, 32, 96), thin..color = const Color(0xFF4A2A14).withValues(alpha: .28));
      canvas.restore();
    }
    thin.color = const Color(0xFF4A2A14).withValues(alpha: .7);

    // الجهات الأربع: مسار الضارب بدائرتين حمراوين + سهم قطري نحو المركز
    for (var k = 0; k < 4; k++) {
      canvas.save();
      canvas.translate(kBoard / 2, kBoard / 2);
      canvas.rotate(k * math.pi / 2);
      canvas.translate(-kBoard / 2, -kBoard / 2);
      final cap = RRect.fromRectAndRadius(const Rect.fromLTRB(118, kBaseY - 40, 882, kBaseY + 40), const Radius.circular(40));
      canvas.drawRRect(cap, line);
      for (final x in const [kBaseX0, kBaseX1]) {
        canvas.drawCircle(Offset(x, kBaseY), 27, red);
        canvas.drawCircle(Offset(x, kBaseY), 27, redRim);
        canvas.drawCircle(Offset(x - 7, kBaseY - 8), 8, Paint()..color = Colors.white.withValues(alpha: .25));
      }
      // سهم قطري: من قرب الزاوية إلى الداخل برأس مفتوح
      const a = Offset(118, 882), b = Offset(318, 682);
      canvas.drawLine(a, b, line);
      final d = (b - a) / (b - a).distance;
      final n = Offset(-d.dy, d.dx);
      final head = Path()
        ..moveTo((b - d * 34 + n * 22).dx, (b - d * 34 + n * 22).dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo((b - d * 34 - n * 22).dx, (b - d * 34 - n * 22).dy);
      canvas.drawPath(head, line);
      canvas.restore();
    }

    // الجيوب
    for (final p in kPockets) {
      final o = Offset(p[0], p[1]);
      canvas.drawCircle(o, 52, Paint()..shader = const RadialGradient(colors: [Color(0xFFFFE08A), Color(0xFFB8801F)]).createShader(Rect.fromCircle(center: o, radius: 52)));
      canvas.drawCircle(
        o, 44,
        Paint()..shader = const RadialGradient(colors: [Color(0xFF000000), Color(0xFF1B0F08)], stops: [.55, 1]).createShader(Rect.fromCircle(center: o, radius: 44)),
      );
      canvas.drawCircle(o.translate(-10, -12), 14, Paint()..color = Colors.white.withValues(alpha: .07));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BoardArt old) => false;
}

class SceneCoin {
  final int id;
  final String k;
  final double x, y, s;
  const SceneCoin(this.id, this.k, this.x, this.y, [this.s = 1]);
}

/// حالة المشهد المتغيّرة (تُحدَّث كل لقطة) — الرسام يُعاد رسمه بها دون إعادة بناء الودجت.
class CarromScene extends ChangeNotifier {
  List<SceneCoin> coins = const [];
  Pt? striker;
  double strikerScale = 1;
  bool strikerActive = false;
  bool strikerBlocked = false;
  AimPreview? aim;
  double aimAngle = 0;
  Pt? finger;
  double power = 0;
  bool pulling = false;
  double phase = 0;
  void changed() => notifyListeners();
}

class PiecesPainter extends CustomPainter {
  final CarromScene scene;
  PiecesPainter(this.scene) : super(repaint: scene);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / kTotal;
    canvas.save();
    canvas.scale(s);
    canvas.translate(kFrame, kFrame);

    // مسار التصويب تحت الأقراص
    final st = scene.striker;
    if (scene.strikerActive && st != null && scene.aim != null) _aim(canvas, st);

    // الأقراص مرتبة بالعمق (الأبعد أولاً) لمظهر ثلاثي الأبعاد صحيح
    final list = [...scene.coins]..sort((a, b) => a.y.compareTo(b.y));
    for (final c in list) {
      drawCoin(canvas, Offset(c.x, c.y), kRCoin, c.k, c.s);
    }
    if (st != null) {
      drawStriker(canvas, Offset(st.x, st.y), scene.strikerScale, scene.strikerActive, scene.strikerBlocked, scene.phase);
    }
    if (scene.strikerActive && st != null && scene.pulling && scene.finger != null) _pull(canvas, st);
    canvas.restore();
  }

  void _aim(Canvas canvas, Pt st) {
    final a = scene.aim!;
    final dot = Paint()..color = Colors.white.withValues(alpha: .92);
    final shadow = Paint()..color = Colors.black.withValues(alpha: .25);
    void dots(Offset from, Offset to, double gap, double r) {
      final d = to - from;
      final len = d.distance;
      if (len < 1) return;
      final u = d / len;
      for (var t = gap; t < len; t += gap) {
        final p = from + u * t;
        canvas.drawCircle(p.translate(1.5, 2), r, shadow);
        canvas.drawCircle(p, r, dot);
      }
    }

    final o = Offset(st.x, st.y);
    final e = Offset(a.end.x, a.end.y);
    dots(o, e, 22, 4.6);
    // الضارب الشبحي عند نقطة التماس
    canvas.drawCircle(e, kRStriker, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Colors.white.withValues(alpha: .8));
    if (a.coinDir != null && a.hitId != null) {
      final cd = a.coinDir!;
      final hitCenter = e + Offset(cd.x, cd.y) * (kRCoin + kRStriker);
      dots(hitCenter, hitCenter + Offset(cd.x, cd.y) * 150, 20, 3.6);
    }
    if (a.bounceDir != null) {
      final b = a.bounceDir!;
      dots(e, e + Offset(b.x, b.y) * 110, 20, 3.2);
    }
    // سهم أصفر صغير أمام الضارب
    if (!scene.pulling) {
      final dir = Offset(math.sin(scene.aimAngle), -math.cos(scene.aimAngle));
      final tip = o + dir * 96;
      final n = Offset(-dir.dy, dir.dx);
      final p = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo((tip - dir * 26 + n * 20).dx, (tip - dir * 26 + n * 20).dy)
        ..lineTo((tip - dir * 14).dx, (tip - dir * 14).dy)
        ..lineTo((tip - dir * 26 - n * 20).dx, (tip - dir * 26 - n * 20).dy)
        ..close();
      canvas.drawPath(p, Paint()..color = const Color(0xFFFFD34D));
      canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = const Color(0xFF8A5B00));
    }
  }

  void _pull(Canvas canvas, Pt st) {
    final f = scene.finger!;
    final o = Offset(st.x, st.y);
    var v = Offset(f.x, f.y) - o;
    final len = v.distance;
    if (len < 4) return;
    if (len > kMaxPull + 40) v = v / len * (kMaxPull + 40);
    final tip = o + v;
    final u = v / v.distance;
    final n = Offset(-u.dy, u.dx);
    final w = 8 + 14 * scene.power;
    final path = Path()
      ..moveTo((o + n * w * .4).dx, (o + n * w * .4).dy)
      ..lineTo((tip - u * 26 + n * w).dx, (tip - u * 26 + n * w).dy)
      ..lineTo((tip - u * 26 + n * (w + 14)).dx, (tip - u * 26 + n * (w + 14)).dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo((tip - u * 26 - n * (w + 14)).dx, (tip - u * 26 - n * (w + 14)).dy)
      ..lineTo((tip - u * 26 - n * w).dx, (tip - u * 26 - n * w).dy)
      ..lineTo((o - n * w * .4).dx, (o - n * w * .4).dy)
      ..close();
    final col = Color.lerp(const Color(0xFFFFB400), const Color(0xFFE5242B), scene.power)!;
    canvas.drawPath(path, Paint()..color = col.withValues(alpha: .88));
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Colors.white.withValues(alpha: .7));
  }

  @override
  bool shouldRepaint(covariant PiecesPainter old) => true;
}

/// قرص: ظل، جسم متدرج، حافة، حلقة داخلية ولمعة — لإحساس بسماكة ثلاثية الأبعاد.
void drawCoin(Canvas canvas, Offset p, double r, String k, double scale) {
  if (scale <= 0.02) return;
  final rr = r * scale;
  canvas.drawCircle(p + Offset(rr * .2, rr * .34), rr, Paint()..color = Colors.black.withValues(alpha: .38)..maskFilter = MaskFilter.blur(BlurStyle.normal, rr * .28));
  if (TableGraphics.enabled.value) {
    TableRenderer.draw(canvas,TableModels.puck(k),p,rr*2.05,pitch:1.328);
    return;
  }
  final List<Color> body;
  final Color rim, ring;
  switch (k) {
    case 'q':
      body = const [Color(0xFFFF7A6B), Color(0xFFD42B2B), Color(0xFF8E1010)];
      rim = const Color(0xFF6E0C0C);
      ring = const Color(0xFFFFB9AE);
      break;
    case 'w':
      body = const [Color(0xFFFFFFFF), Color(0xFFF1E8D8), Color(0xFFC9BCA4)];
      rim = const Color(0xFF9E917B);
      ring = const Color(0xFFBFB198);
      break;
    default:
      body = const [Color(0xFF5B5B5B), Color(0xFF232323), Color(0xFF0B0B0B)];
      rim = const Color(0xFF000000);
      ring = const Color(0xFF6C6C6C);
  }
  final rect = Rect.fromCircle(center: p, radius: rr);
  canvas.drawCircle(p, rr, Paint()..shader = RadialGradient(center: const Alignment(-.35, -.4), radius: 1.1, colors: body, stops: const [0, .55, 1]).createShader(rect));
  canvas.drawCircle(p, rr - rr * .05, Paint()..style = PaintingStyle.stroke..strokeWidth = rr * .12..color = rim.withValues(alpha: .9));
  canvas.drawCircle(p, rr * .6, Paint()..style = PaintingStyle.stroke..strokeWidth = rr * .07..color = ring.withValues(alpha: .55));
  canvas.drawOval(Rect.fromCenter(center: p.translate(-rr * .3, -rr * .4), width: rr * .62, height: rr * .34), Paint()..color = Colors.white.withValues(alpha: k == 'b' ? .22 : .5));
}

/// القرص الضارب: أكبر، حافة ذهبية، نجمة ثمانية، وهج عند دوره.
void drawStriker(Canvas canvas, Offset p, double scale, bool active, bool blocked, double phase) {
  if (scale <= 0.02) return;
  final r = kRStriker * scale;
  if (active) {
    final glow = 10 + 5 * math.sin(phase * 4);
    canvas.drawCircle(p, r + glow, Paint()..color = (blocked ? const Color(0xFFE5242B) : const Color(0xFFFFC83D)).withValues(alpha: .35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
  }
  canvas.drawCircle(p + Offset(r * .2, r * .34), r, Paint()..color = Colors.black.withValues(alpha: .4)..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .28));
  final rect = Rect.fromCircle(center: p, radius: r);
  canvas.drawCircle(p, r, Paint()..shader = const RadialGradient(center: Alignment(-.35, -.4), radius: 1.1, colors: [Color(0xFFFFFFFF), Color(0xFFEADFC8), Color(0xFFB9A98A)], stops: [0, .6, 1]).createShader(rect));
  final rim = blocked ? const Color(0xFFE5242B) : const Color(0xFFE0A93B);
  canvas.drawCircle(p, r - r * .05, Paint()..style = PaintingStyle.stroke..strokeWidth = r * .16..color = rim);
  canvas.drawCircle(p, r * .62, Paint()..style = PaintingStyle.stroke..strokeWidth = r * .05..color = const Color(0xFF6B4A1E).withValues(alpha: .6));
  final star = Path();
  for (var i = 0; i < 16; i++) {
    final a = i * math.pi / 8 - math.pi / 2;
    final rad = i.isEven ? r * .56 : r * .22;
    final q = Offset(p.dx + math.cos(a) * rad, p.dy + math.sin(a) * rad);
    i == 0 ? star.moveTo(q.dx, q.dy) : star.lineTo(q.dx, q.dy);
  }
  star.close();
  canvas.drawPath(star, Paint()..color = const Color(0xFF7A5324).withValues(alpha: .75));
  canvas.drawCircle(p, r * .1, Paint()..color = const Color(0xFFFFE9B0));
  canvas.drawOval(Rect.fromCenter(center: p.translate(-r * .32, -r * .42), width: r * .6, height: r * .3), Paint()..color = Colors.white.withValues(alpha: .55));
}

/// خلفية الطاولة الخشبية خلف اللوحة.
class TablePainter extends CustomPainter {
  const TablePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF4B2A16), Color(0xFF2E170B), Color(0xFF3B1F10)]).createShader(rect));
    final r = math.Random(3);
    final p = Paint()..strokeWidth = 2..style = PaintingStyle.stroke;
    for (var x = 0.0; x < size.width; x += 58) {
      p.color = Colors.black.withValues(alpha: .28);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
      p.color = const Color(0xFFB8793E).withValues(alpha: .05 + r.nextDouble() * .05);
      for (var i = 0; i < 6; i++) {
        final xx = x + 6 + r.nextDouble() * 46;
        canvas.drawLine(Offset(xx, 0), Offset(xx + r.nextDouble() * 8 - 4, size.height), p);
      }
    }
    // إضاءة دافئة من الأعلى
    canvas.drawRect(rect, Paint()..shader = RadialGradient(center: const Alignment(0, -.2), radius: 1.0, colors: [const Color(0xFFFFB45A).withValues(alpha: .22), Colors.transparent]).createShader(rect));
  }

  @override
  bool shouldRepaint(covariant TablePainter old) => false;
}
