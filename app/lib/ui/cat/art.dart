// ignore_for_file: avoid_renaming_method_parameters
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../tabletop/models.dart';
import '../tabletop/view.dart';

/// لوحة ألوان لعبة القط الجشع (مرحة ومستقلة عن لوحة التطبيق الداكنة).
class CC {
  static const wood = Color(0xFFA9622D);
  static const woodDark = Color(0xFF6B3A17);
  static const woodLight = Color(0xFFD8924A);
  static const gold = Color(0xFFF6B93B);
  static const goldDark = Color(0xFFB7791F);
  static const goldLight = Color(0xFFFFE27A);
  static const cream = Color(0xFFFFF1CF);
  static const creamDark = Color(0xFFEBD39B);
  static const ink = Color(0xFF3A2209);
  static const green = Color(0xFF3FBF55);
  static const greenDark = Color(0xFF1F8A3A);
  static const blue = Color(0xFF2F8CF0);
  static const blueDark = Color(0xFF1B5FBF);
  static const red = Color(0xFFE5393F);
}

Paint fillP(Color c) => Paint()..color = c;
Paint strokeP(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;
Paint linP(Rect r, Color a, Color b, {Alignment from = Alignment.topCenter, Alignment to = Alignment.bottomCenter}) =>
    Paint()..shader = LinearGradient(begin: from, end: to, colors: [a, b]).createShader(r);
Paint radP(Rect r, Color a, Color b) =>
    Paint()..shader = RadialGradient(center: const Alignment(-.3, -.4), radius: 1.0, colors: [a, b]).createShader(r);

/// خشب بتدرج وعروق وحواف (للافتات والعجلة ولوحات الرهان).
void drawWood(Canvas canvas, RRect rr, {double grain = 5, bool border = true}) {
  final r = rr.outerRect;
  canvas.drawRRect(rr.shift(const Offset(0, 3)), fillP(Colors.black.withValues(alpha: .28)));
  canvas.drawRRect(rr, linP(r, CC.woodLight, CC.wood));
  canvas.save();
  canvas.clipRRect(rr);
  final g = strokeP(CC.woodDark.withValues(alpha: .22), 1.4);
  final step = math.max(6.0, r.height / grain);
  for (var y = r.top + step * .6; y < r.bottom; y += step) {
    final p = Path()
      ..moveTo(r.left, y)
      ..quadraticBezierTo(r.left + r.width * .3, y - 2.5, r.left + r.width * .6, y + 1.5)
      ..quadraticBezierTo(r.left + r.width * .85, y + 3, r.right, y - 1);
    canvas.drawPath(p, g);
  }
  canvas.drawRRect(rr.deflate(1.5), strokeP(Colors.white.withValues(alpha: .28), 2));
  canvas.restore();
  if (border) canvas.drawRRect(rr, strokeP(CC.woodDark, 2.4));
}

class WoodBox extends StatelessWidget {
  final double radius;
  final Widget? child;
  final EdgeInsetsGeometry padding;
  const WoodBox({super.key, this.radius = 18, this.child, this.padding = EdgeInsets.zero});
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _WoodBoxPainter(radius),
        child: Padding(padding: padding, child: child),
      );
}

class _WoodBoxPainter extends CustomPainter {
  final double r;
  _WoodBoxPainter(this.r);
  @override
  void paint(Canvas canvas, Size s) {
    drawWood(canvas, RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(r)));
  }

  @override
  bool shouldRepaint(_WoodBoxPainter o) => o.r != r;
}

/// نص بحدّ داكن ولون ملء (خط الأرقام والمضاعفات).
class OutText extends StatelessWidget {
  final String t;
  final double size;
  final Color fill, stroke;
  final double sw;
  const OutText(this.t, this.size, {super.key, this.fill = CC.goldLight, this.stroke = CC.woodDark, this.sw = 5});
  @override
  Widget build(BuildContext context) => Stack(children: [
        Text(t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, height: 1.05, foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = sw..strokeJoin = StrokeJoin.round..color = stroke)),
        Text(t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, height: 1.05, color: fill)),
      ]);
}

// ───────────────────────── الخلفية الريفية ─────────────────────────
class FarmBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    canvas.drawRect(Offset.zero & s, linP(Offset.zero & s, const Color(0xFF2F9BF0), const Color(0xFFCFEEFF)));
    // وهج الشمس
    canvas.drawCircle(Offset(w * .82, h * .08), w * .3, Paint()..shader = RadialGradient(colors: [Colors.white.withValues(alpha: .55), Colors.transparent]).createShader(Rect.fromCircle(center: Offset(w * .82, h * .08), radius: w * .3)));
    _cloud(canvas, Offset(w * .12, h * .13), w * .16);
    _cloud(canvas, Offset(w * .86, h * .27), w * .14);
    _cloud(canvas, Offset(w * .08, h * .46), w * .11);
    _cloud(canvas, Offset(w * .6, h * .07), w * .1);
    // تلال بعيدة
    final far = Path()
      ..moveTo(0, h * .62)
      ..quadraticBezierTo(w * .2, h * .5, w * .45, h * .6)
      ..quadraticBezierTo(w * .7, h * .52, w, h * .6)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(far, fillP(const Color(0xFF7CC4A0)));
    // مرج
    final meadow = Path()
      ..moveTo(0, h * .66)
      ..quadraticBezierTo(w * .3, h * .6, w * .6, h * .66)
      ..quadraticBezierTo(w * .85, h * .7, w, h * .64)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(meadow, linP(Rect.fromLTWH(0, h * .6, w, h * .4), const Color(0xFF7FD04F), const Color(0xFF3E9B36)));
    // نهر
    final river = Path()
      ..moveTo(w * .28, h * .655)
      ..quadraticBezierTo(w * .5, h * .625, w * .78, h * .665)
      ..quadraticBezierTo(w * .55, h * .69, w * .28, h * .655);
    canvas.drawPath(river, fillP(const Color(0xFF5DB8F0)));
    // طاحونة
    _windmill(canvas, Offset(w * .9, h * .6), w * .13);
    // شجرة
    _tree(canvas, Offset(w * .05, h * .62), w * .1);
    // سياج
    final fence = fillP(const Color(0xFFF2E6C8));
    for (var i = 0; i < 7; i++) {
      final x = w * .1 + i * w * .045;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, h * .655, w * .012, h * .035), const Radius.circular(2)), fence);
    }
    canvas.drawRect(Rect.fromLTWH(w * .1, h * .665, w * .27, h * .005), fence);
    // أزهار
    final fl = [Colors.white, const Color(0xFFFF8FB1), const Color(0xFFFFD84D)];
    for (var i = 0; i < 26; i++) {
      final x = (i * 97 % 100) / 100 * w;
      final y = h * (.72 + ((i * 53) % 25) / 100);
      canvas.drawCircle(Offset(x, y), 2.6, fillP(fl[i % 3]));
    }
  }

  void _cloud(Canvas canvas, Offset c, double r) {
    final p = fillP(Colors.white.withValues(alpha: .95));
    canvas.drawCircle(c, r * .5, p);
    canvas.drawCircle(c + Offset(r * .45, r * .08), r * .42, p);
    canvas.drawCircle(c + Offset(-r * .45, r * .1), r * .38, p);
    canvas.drawCircle(c + Offset(r * .1, -r * .2), r * .4, p);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c + Offset(0, r * .3), width: r * 1.7, height: r * .4), Radius.circular(r * .2)), p);
  }

  void _tree(Canvas canvas, Offset base, double r) {
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: base + Offset(0, r * .5), width: r * .3, height: r), const Radius.circular(4)), fillP(const Color(0xFF8A5530)));
    final leaf = linP(Rect.fromCircle(center: base, radius: r), const Color(0xFF5DBE45), const Color(0xFF2E8B3A));
    canvas.drawCircle(base + Offset(0, -r * .2), r * .8, leaf);
    canvas.drawCircle(base + Offset(-r * .55, r * .1), r * .55, leaf);
    canvas.drawCircle(base + Offset(r * .55, r * .1), r * .55, leaf);
  }

  void _windmill(Canvas canvas, Offset base, double r) {
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: base + Offset(0, r * .35), width: r * .9, height: r * .7), const Radius.circular(4)), fillP(const Color(0xFFF2E6C8)));
    canvas.drawPath(Path()..moveTo(base.dx - r * .55, base.dy)..lineTo(base.dx, base.dy - r * .5)..lineTo(base.dx + r * .55, base.dy)..close(), fillP(const Color(0xFFD9523C)));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: base + Offset(0, r * .5), width: r * .24, height: r * .36), const Radius.circular(4)), fillP(CC.wood));
    final hub = base + Offset(0, -r * .1);
    for (var i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(hub.dx, hub.dy);
      canvas.rotate(i * math.pi / 2 + .5);
      canvas.drawRect(Rect.fromLTWH(-r * .05, -r * 1.0, r * .22, r * .8), fillP(const Color(0xFFE8B96B)));
      canvas.restore();
    }
    canvas.drawCircle(hub, r * .1, fillP(CC.woodDark));
  }

  @override
  bool shouldRepaint(FarmBackdropPainter o) => false;
}

// ───────────────────────── الأطعمة ─────────────────────────
const foodNames = ['دجاجة', 'طماطم', 'بقرة', 'فلفل', 'سمكة', 'جزر', 'جمبري', 'ذرة'];

class FoodPainter extends CustomPainter {
  final int idx;
  FoodPainter(this.idx);

  void _hi(Canvas canvas, Offset c, double w, double h, [double rot = -.5]) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rot);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w, height: h), fillP(Colors.white.withValues(alpha: .45)));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size s) {
    final u = math.min(s.width, s.height) / 2;
    canvas.save();
    canvas.translate(s.width / 2, s.height / 2);
    canvas.scale(u);
    // ظل أرضي ناعم
    canvas.drawOval(Rect.fromCenter(center: const Offset(0, .92), width: 1.3, height: .2), fillP(Colors.black.withValues(alpha: .14)));
    switch (idx) {
      case 0: _chicken(canvas); break;
      case 1: _tomato(canvas); break;
      case 2: _cow(canvas); break;
      case 3: _pepper(canvas); break;
      case 4: _fish(canvas); break;
      case 5: _carrot(canvas); break;
      case 6: _shrimp(canvas); break;
      default: _corn(canvas);
    }
    canvas.restore();
  }

  void _chicken(Canvas canvas) {
    final body = Rect.fromCenter(center: const Offset(-.05, .18), width: 1.55, height: 1.3);
    final fillW = radP(body, Colors.white, const Color(0xFFE6DCC6));
    final line = strokeP(const Color(0xFFC9BCA0), .035);
    // ذيل
    canvas.drawOval(Rect.fromCenter(center: const Offset(-.78, -.02), width: .5, height: .8), fillW);
    canvas.drawOval(Rect.fromCenter(center: const Offset(-.78, -.02), width: .5, height: .8), line);
    canvas.drawOval(body, fillW);
    canvas.drawOval(body, line);
    // جناح
    final wing = Path()
      ..moveTo(-.55, .1)
      ..quadraticBezierTo(-.2, -.15, .15, .15)
      ..quadraticBezierTo(-.1, .6, -.55, .4)
      ..close();
    canvas.drawPath(wing, fillP(const Color(0xFFF1E8D4)));
    canvas.drawPath(wing, line);
    // الرأس
    final head = Rect.fromCircle(center: const Offset(.3, -.45), radius: .42);
    for (final o in const [Offset(.12, -.92), Offset(.32, -.98), Offset(.52, -.88)]) {
      canvas.drawCircle(o, .17, radP(Rect.fromCircle(center: o, radius: .17), const Color(0xFFFF6A5E), const Color(0xFFC81E28)));
      canvas.drawCircle(o, .17, strokeP(const Color(0xFF8E1620), .025));
    }
    canvas.drawOval(head, fillW);
    canvas.drawOval(head, line);
    canvas.drawPath(Path()..moveTo(.66, -.5)..lineTo(1.0, -.4)..lineTo(.66, -.28)..close(), fillP(const Color(0xFFFFA32B)));
    canvas.drawCircle(const Offset(.62, -.18), .09, fillP(const Color(0xFFE5393F)));
    canvas.drawCircle(const Offset(.42, -.52), .075, fillP(const Color(0xFF2A1A00)));
    canvas.drawCircle(const Offset(.4, -.55), .025, fillP(Colors.white));
    // أرجل
    canvas.drawLine(const Offset(-.2, .82), const Offset(-.2, .95), strokeP(const Color(0xFFFFA32B), .06));
    canvas.drawLine(const Offset(.2, .82), const Offset(.2, .95), strokeP(const Color(0xFFFFA32B), .06));
  }

  void _tomato(Canvas canvas) {
    final r = Rect.fromCenter(center: const Offset(0, .1), width: 1.75, height: 1.55);
    canvas.drawOval(r, radP(r, const Color(0xFFFF7A6A), const Color(0xFFC41E2A)));
    canvas.drawOval(r, strokeP(const Color(0xFF8E1620), .04));
    _hi(canvas, const Offset(-.45, -.1), .45, .26);
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? .52 : .2;
      final p = Offset(math.cos(a) * rr, -.52 + math.sin(a) * rr * .8);
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, linP(const Rect.fromLTWH(-.5, -1.0, 1, .9), const Color(0xFF6FD25A), const Color(0xFF2E8B3A)));
    canvas.drawPath(star, strokeP(const Color(0xFF1F6A2C), .03));
    canvas.drawLine(const Offset(0, -.58), const Offset(.06, -.88), strokeP(const Color(0xFF2E8B3A), .08));
  }

  void _cow(Canvas canvas) {
    // قرون
    for (final sg in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(sg * .46, -.78);
      canvas.rotate(sg * .5);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: .26, height: .5), linP(const Rect.fromLTWH(-.15, -.3, .3, .6), const Color(0xFFFFF3C8), const Color(0xFFE0B24A)));
      canvas.restore();
      // أذن
      canvas.save();
      canvas.translate(sg * .8, -.38);
      canvas.rotate(sg * .55);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: .62, height: .34), fillP(Colors.white));
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: .62, height: .34), strokeP(const Color(0xFF3A3A3A), .03));
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: .36, height: .16), fillP(const Color(0xFFFFB3C1)));
      canvas.restore();
    }
    final head = RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, -.02), width: 1.35, height: 1.5), const Radius.circular(.55));
    canvas.drawRRect(head, linP(head.outerRect, Colors.white, const Color(0xFFE9E6DD)));
    canvas.save();
    canvas.clipRRect(head);
    canvas.save();
    canvas.translate(-.42, -.4);
    canvas.rotate(-.3);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: .62, height: .74), fillP(const Color(0xFF2B2B2B)));
    canvas.restore();
    canvas.drawCircle(const Offset(.5, -.62), .2, fillP(const Color(0xFF2B2B2B)));
    canvas.restore();
    canvas.drawRRect(head, strokeP(const Color(0xFF3A3A3A), .04));
    final muz = Rect.fromCenter(center: const Offset(0, .42), width: 1.0, height: .62);
    canvas.drawOval(muz, linP(muz, const Color(0xFFFFC2CE), const Color(0xFFF08FA6)));
    canvas.drawOval(muz, strokeP(const Color(0xFFC96B80), .03));
    canvas.drawOval(Rect.fromCenter(center: const Offset(-.19, .42), width: .13, height: .2), fillP(const Color(0xFF8A3D50)));
    canvas.drawOval(Rect.fromCenter(center: const Offset(.19, .42), width: .13, height: .2), fillP(const Color(0xFF8A3D50)));
    for (final x in [-.3, .3]) {
      canvas.drawCircle(Offset(x, -.15), .11, fillP(x < 0 ? Colors.white : const Color(0xFF2A1A00)));
      canvas.drawCircle(Offset(x, -.15), .07, fillP(const Color(0xFF2A1A00)));
      canvas.drawCircle(Offset(x - .02, -.18), .025, fillP(Colors.white));
    }
  }

  void _pepper(Canvas canvas) {
    final lobes = [const Rect.fromLTWH(-.78, -.55, .75, 1.5), const Rect.fromLTWH(.03, -.55, .75, 1.5), const Rect.fromLTWH(-.45, -.62, .9, 1.62)];
    for (final r in lobes) {
      canvas.drawOval(r, radP(r, const Color(0xFFFF5B54), const Color(0xFFB3121F)));
      canvas.drawOval(r, strokeP(const Color(0xFF7A0F17), .035));
    }
    _hi(canvas, const Offset(-.3, -.1), .22, .6, -.15);
    canvas.drawOval(Rect.fromCenter(center: const Offset(0, -.58), width: .9, height: .3), linP(const Rect.fromLTWH(-.45, -.73, .9, .3), const Color(0xFF6FD25A), const Color(0xFF2E8B3A)));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(.04, -.82), width: .22, height: .4), const Radius.circular(.08)), fillP(const Color(0xFF2E8B3A)));
  }

  void _fish(Canvas canvas) {
    canvas.save();
    canvas.rotate(-.15);
    final tail = Path()
      ..moveTo(.55, 0)
      ..quadraticBezierTo(.9, -.2, 1.05, -.55)
      ..quadraticBezierTo(.95, 0, 1.05, .55)
      ..quadraticBezierTo(.9, .2, .55, 0)
      ..close();
    canvas.drawPath(tail, fillP(const Color(0xFFFF8A3C)));
    canvas.drawPath(tail, strokeP(const Color(0xFFB4501A), .035));
    final fin = Path()
      ..moveTo(-.25, -.42)
      ..quadraticBezierTo(.05, -.95, .4, -.4)
      ..close();
    canvas.drawPath(fin, fillP(const Color(0xFFFF8A3C)));
    canvas.drawPath(fin, strokeP(const Color(0xFFB4501A), .035));
    final body = Rect.fromCenter(center: const Offset(-.12, 0), width: 1.55, height: 1.0);
    canvas.drawOval(body, linP(body, const Color(0xFF63D0F5), const Color(0xFF1F6FB0)));
    canvas.save();
    canvas.clipPath(Path()..addOval(body));
    canvas.drawOval(Rect.fromCenter(center: const Offset(-.1, .42), width: 1.5, height: .6), fillP(const Color(0xFFEAF7FF).withValues(alpha: .85)));
    for (final x in [-.1, .15, .4]) {
      canvas.drawArc(Rect.fromCenter(center: Offset(x, -.02), width: .3, height: .8), -1.2, 2.4, false, strokeP(const Color(0xFF16508A).withValues(alpha: .45), .05));
    }
    canvas.restore();
    canvas.drawOval(body, strokeP(const Color(0xFF14456F), .04));
    canvas.drawArc(Rect.fromCenter(center: const Offset(-.45, 0), width: .35, height: .7), -1.2, 2.4, false, strokeP(const Color(0xFF14456F).withValues(alpha: .6), .04));
    canvas.drawCircle(const Offset(-.62, -.1), .12, fillP(Colors.white));
    canvas.drawCircle(const Offset(-.64, -.1), .065, fillP(const Color(0xFF2A1A00)));
    canvas.restore();
  }

  void _carrot(Canvas canvas) {
    canvas.save();
    canvas.rotate(.75);
    for (final a in [-.55, 0.0, .55]) {
      canvas.save();
      canvas.translate(0, -.5);
      canvas.rotate(a);
      canvas.translate(0, -.34);
      final r = Rect.fromCenter(center: Offset.zero, width: .28, height: .72);
      canvas.drawOval(r, linP(r, const Color(0xFF7BDD5C), const Color(0xFF2E8B3A)));
      canvas.drawOval(r, strokeP(const Color(0xFF1F6A2C), .03));
      canvas.restore();
    }
    final body = Path()
      ..moveTo(-.34, -.55)
      ..quadraticBezierTo(0, -.7, .34, -.55)
      ..quadraticBezierTo(.4, .15, 0, 1.0)
      ..quadraticBezierTo(-.4, .15, -.34, -.55)
      ..close();
    canvas.drawPath(body, linP(const Rect.fromLTWH(-.4, -.7, .8, 1.7), const Color(0xFFFFA14A), const Color(0xFFE8601A), from: Alignment.centerLeft, to: Alignment.centerRight));
    canvas.drawPath(body, strokeP(const Color(0xFF9C3F0C), .04));
    final ridge = strokeP(const Color(0xFFC9510F).withValues(alpha: .7), .035);
    for (final y in [-.3, -.02, .26, .52]) {
      canvas.drawArc(Rect.fromCenter(center: Offset(-.05, y), width: .5 - y * .3, height: .14), 0, math.pi, false, ridge);
    }
    canvas.restore();
  }

  void _shrimp(Canvas canvas) {
    final body = Path()
      ..moveTo(.55, -.5)
      ..cubicTo(-.05, -.95, -.85, -.5, -.75, .05)
      ..cubicTo(-.65, .55, -.1, .8, .42, .5);
    canvas.drawPath(body, strokeP(const Color(0xFFB4421C), .46));
    canvas.drawPath(body, strokeP(const Color(0xFFFF8A5C), .38));
    canvas.drawPath(body, strokeP(const Color(0xFFFFC09E), .1));
    final seg = strokeP(const Color(0xFFB4421C).withValues(alpha: .6), .035);
    for (final t in [.2, .35, .5, .65, .8]) {
      final m = body.computeMetrics().first;
      final tg = m.getTangentForOffset(m.length * t)!;
      final n = Offset(-tg.vector.dy, tg.vector.dx);
      canvas.drawLine(tg.position - n * .19, tg.position + n * .19, seg);
    }
    // ذيل
    canvas.save();
    canvas.translate(.46, .52);
    for (final a in [-.5, 0.0, .5]) {
      canvas.save();
      canvas.rotate(a + .3);
      canvas.drawOval(Rect.fromCenter(center: const Offset(.18, 0), width: .42, height: .16), fillP(const Color(0xFFFF7442)));
      canvas.restore();
    }
    canvas.restore();
    canvas.drawCircle(const Offset(.6, -.52), .24, radP(Rect.fromCircle(center: const Offset(.6, -.52), radius: .24), const Color(0xFFFFA070), const Color(0xFFE5602E)));
    canvas.drawCircle(const Offset(.66, -.56), .06, fillP(const Color(0xFF2A1A00)));
    canvas.drawPath(Path()..moveTo(.75, -.6)..quadraticBezierTo(1.0, -.95, .85, -.95), strokeP(const Color(0xFFB4421C), .03));
    canvas.drawPath(Path()..moveTo(.76, -.5)..quadraticBezierTo(1.05, -.7, .98, -.82), strokeP(const Color(0xFFB4421C), .03));
  }

  void _corn(Canvas canvas) {
    canvas.save();
    canvas.rotate(-.7);
    for (final sg in [-1.0, 1.0]) {
      final leaf = Path()
        ..moveTo(0, .62)
        ..quadraticBezierTo(sg * .75, .45, sg * .62, -.3)
        ..quadraticBezierTo(sg * .3, .15, 0, .62)
        ..close();
      canvas.drawPath(leaf, linP(const Rect.fromLTWH(-.7, -.3, 1.4, 1), const Color(0xFF7BDD5C), const Color(0xFF2E8B3A)));
      canvas.drawPath(leaf, strokeP(const Color(0xFF1F6A2C), .035));
    }
    final cob = Rect.fromCenter(center: const Offset(0, -.08), width: .82, height: 1.65);
    canvas.drawOval(cob, linP(cob, const Color(0xFFFFE680), const Color(0xFFF0A81A), from: Alignment.centerLeft, to: Alignment.centerRight));
    canvas.save();
    canvas.clipPath(Path()..addOval(cob));
    final k = strokeP(const Color(0xFFC98A12).withValues(alpha: .6), .03);
    for (var i = -3; i <= 3; i++) {
      canvas.drawLine(Offset(i * .13, -.9), Offset(i * .13, .8), k);
    }
    for (var y = -.75; y < .8; y += .17) {
      canvas.drawLine(Offset(-.5, y), Offset(.5, y), k);
    }
    canvas.restore();
    canvas.drawOval(cob, strokeP(const Color(0xFF9C6A0C), .04));
    _hi(canvas, const Offset(-.18, -.35), .14, .7, 0);
    canvas.restore();
  }

  @override
  bool shouldRepaint(FoodPainter o) => o.idx != idx;
}

class FoodIcon extends StatelessWidget {
  final int idx;
  final double size;
  const FoodIcon(this.idx, this.size, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: FoodPainter(idx)));
}

// ───────────────────────── القط بالتاج ─────────────────────────
class CatHeroPainter extends CustomPainter {
  final bool excited, blink;
  CatHeroPainter({required this.excited, required this.blink});
  @override
  void paint(Canvas canvas, Size s) {
    final u = math.min(s.width, s.height) / 2;
    canvas.save();
    canvas.translate(s.width / 2, s.height / 2);
    canvas.scale(u);
    const furA = Color(0xFFFFB45E), furB = Color(0xFFF08A2E);
    // الأذنان
    for (final sg in [-1.0, 1.0]) {
      final ear = Path()
        ..moveTo(sg * .95, -.1)
        ..quadraticBezierTo(sg * 1.05, -.85, sg * .62, -.95)
        ..quadraticBezierTo(sg * .35, -.9, sg * .2, -.62)
        ..close();
      canvas.drawPath(ear, linP(const Rect.fromLTWH(-1, -1, 2, 1), furA, furB));
      canvas.drawPath(ear, strokeP(const Color(0xFFB4561A), .035));
      final inner = Path()
        ..moveTo(sg * .8, -.28)
        ..quadraticBezierTo(sg * .86, -.7, sg * .62, -.76)
        ..quadraticBezierTo(sg * .45, -.72, sg * .38, -.52)
        ..close();
      canvas.drawPath(inner, fillP(const Color(0xFFFF9FA8)));
    }
    final head = Rect.fromCenter(center: const Offset(0, .1), width: 1.9, height: 1.55);
    canvas.drawOval(head, radP(head, furA, furB));
    canvas.drawOval(head, strokeP(const Color(0xFFB4561A), .04));
    // قناع أبيض
    final mask = Path()
      ..moveTo(0, -.5)
      ..quadraticBezierTo(-.2, -.1, -.78, .2)
      ..quadraticBezierTo(-.7, .75, 0, .8)
      ..quadraticBezierTo(.7, .75, .78, .2)
      ..quadraticBezierTo(.2, -.1, 0, -.5)
      ..close();
    canvas.drawPath(mask, fillP(Colors.white));
    // خدّان
    canvas.drawCircle(const Offset(-.62, .38), .15, fillP(const Color(0xFFFF8FA0).withValues(alpha: .55)));
    canvas.drawCircle(const Offset(.62, .38), .15, fillP(const Color(0xFFFF8FA0).withValues(alpha: .55)));
    // عينان
    for (final sg in [-1.0, 1.0]) {
      final e = Offset(sg * .4, .06);
      if (blink) {
        canvas.drawArc(Rect.fromCenter(center: e, width: .36, height: .24), .2, 2.7, false, strokeP(const Color(0xFF3A2209), .07));
      } else {
        final r = Rect.fromCenter(center: e, width: .36, height: .46);
        canvas.drawOval(r, radP(r, const Color(0xFF7A4A24), const Color(0xFF2A1408)));
        canvas.drawCircle(e + const Offset(-.06, -.09), .08, fillP(Colors.white));
        canvas.drawCircle(e + const Offset(.07, .08), .04, fillP(Colors.white.withValues(alpha: .8)));
      }
    }
    canvas.drawPath(Path()..moveTo(-.09, .24)..lineTo(.09, .24)..lineTo(0, .35)..close(), fillP(const Color(0xFFFF7A8A)));
    final mouth = Path()
      ..moveTo(-.3, .38)
      ..quadraticBezierTo(0, .98, .3, .38)
      ..quadraticBezierTo(0, .5, -.3, .38)
      ..close();
    canvas.drawPath(mouth, fillP(const Color(0xFF8E2A3A)));
    canvas.save();
    canvas.clipPath(mouth);
    canvas.drawOval(Rect.fromCenter(center: const Offset(0, .72), width: .34, height: .26), fillP(const Color(0xFFFF8FA0)));
    canvas.restore();
    canvas.drawPath(mouth, strokeP(const Color(0xFF3A2209), .03));
    final wh = strokeP(const Color(0xFF9A6A3A), .025);
    for (final sg in [-1.0, 1.0]) {
      for (final dy in [.28, .42]) {
        canvas.drawLine(Offset(sg * .62, dy), Offset(sg * 1.12, dy - .08 + (dy - .28)), wh);
      }
    }
    // التاج
    final crown = Path()
      ..moveTo(-.5, -.62)
      ..lineTo(-.58, -1.12)
      ..lineTo(-.28, -.9)
      ..lineTo(0, -1.28)
      ..lineTo(.28, -.9)
      ..lineTo(.58, -1.12)
      ..lineTo(.5, -.62)
      ..close();
    canvas.drawPath(crown, linP(const Rect.fromLTWH(-.6, -1.3, 1.2, .7), CC.goldLight, const Color(0xFFE3A21A)));
    canvas.drawPath(crown, strokeP(CC.goldDark, .04));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-.52, -.72, 1.04, .13), const Radius.circular(.05)), fillP(CC.goldDark));
    canvas.drawCircle(const Offset(0, -.92), .07, fillP(CC.red));
    canvas.drawCircle(const Offset(-.3, -.72), .05, fillP(CC.blue));
    canvas.drawCircle(const Offset(.3, -.72), .05, fillP(CC.green));
    // كفّان
    for (final sg in [-1.0, 1.0]) {
      final paw = Rect.fromCenter(center: Offset(sg * .55, .96), width: .55, height: .36);
      canvas.drawOval(paw, fillP(Colors.white));
      canvas.drawOval(paw, strokeP(const Color(0xFFB4561A), .03));
      for (final x in [-.1, .1]) {
        canvas.drawLine(Offset(sg * .55 + x, .9), Offset(sg * .55 + x, 1.06), strokeP(const Color(0xFFD9B58A), .025));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CatHeroPainter o) => o.excited != excited || o.blink != blink;
}

// ───────────────────────── رقائق وعملة ─────────────────────────
const chipColors = <Color>[Color(0xFF3E9BF2), Color(0xFF3FBF55), Color(0xFFFF9A2E), Color(0xFF9B5BE0), Color(0xFFE5393F)];

class ChipPainter extends CustomPainter {
  final Color col;
  final bool selected;
  ChipPainter(this.col, this.selected);
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final dark = Color.lerp(col, Colors.black, .35)!;
    final light = Color.lerp(col, Colors.white, .45)!;
    final shape = Path()
      ..moveTo(w * .1, h * .36)
      ..lineTo(w * .08, h * .02)
      ..lineTo(w * .36, h * .2)
      ..quadraticBezierTo(w * .5, h * .16, w * .64, h * .2)
      ..lineTo(w * .92, h * .02)
      ..lineTo(w * .9, h * .36)
      ..quadraticBezierTo(w * 1.0, h * .5, w * .94, h * .78)
      ..quadraticBezierTo(w * .86, h * .98, w * .5, h * .98)
      ..quadraticBezierTo(w * .14, h * .98, w * .06, h * .78)
      ..quadraticBezierTo(0, h * .5, w * .1, h * .36)
      ..close();
    canvas.drawPath(shape.shift(const Offset(0, 3)), fillP(Colors.black.withValues(alpha: .3)));
    if (selected) canvas.drawPath(shape, strokeP(CC.goldLight, 7));
    canvas.drawPath(shape, linP(Offset.zero & s, light, col));
    canvas.drawPath(shape, strokeP(dark, 2.6));
    canvas.drawPath(shape.shift(const Offset(0, 1)), strokeP(Colors.white.withValues(alpha: .35), 1.5));
    // الكفّ
    final pad = Rect.fromCenter(center: Offset(w * .5, h * .66), width: w * .4, height: h * .3);
    canvas.drawOval(pad, fillP(Colors.white));
    canvas.drawOval(pad, strokeP(dark.withValues(alpha: .6), 1.5));
    for (final o in [Offset(w * .28, h * .46), Offset(w * .43, h * .38), Offset(w * .57, h * .38), Offset(w * .72, h * .46)]) {
      canvas.drawCircle(o, w * .075, fillP(Colors.white));
      canvas.drawCircle(o, w * .075, strokeP(dark.withValues(alpha: .6), 1.3));
    }
  }

  @override
  bool shouldRepaint(ChipPainter o) => o.col != col || o.selected != selected;
}

class CoinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = math.min(s.width, s.height) / 2 - 1;
    canvas.drawCircle(c, r, radP(Rect.fromCircle(center: c, radius: r), CC.goldLight, CC.gold));
    canvas.drawCircle(c, r, strokeP(CC.goldDark, 2));
    canvas.drawCircle(c, r * .72, strokeP(CC.goldDark.withValues(alpha: .6), 1.6));
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r * .5 : r * .22;
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(star..close(), fillP(CC.goldDark));
  }

  @override
  bool shouldRepaint(CoinPainter o) => false;
}

class Coin extends StatelessWidget {
  final double size;
  const Coin(this.size, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox.square(dimension:size, child:TableObject(TableModels.puck('coin'),pitch:1.21,roll:-.23,flat:CustomPaint(painter:CoinPainter())));
}

class PawPainter extends CustomPainter {
  final Color col;
  PawPainter(this.col);
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    canvas.drawOval(Rect.fromCenter(center: Offset(w * .5, h * .66), width: w * .5, height: h * .4), fillP(col));
    for (final o in [Offset(w * .18, h * .42), Offset(w * .38, h * .25), Offset(w * .62, h * .25), Offset(w * .82, h * .42)]) {
      canvas.drawOval(Rect.fromCenter(center: o, width: w * .2, height: h * .26), fillP(col));
    }
  }

  @override
  bool shouldRepaint(PawPainter o) => o.col != col;
}

// ───────────────────────── الدعائم: سلة وقدر ─────────────────────────
class BasketPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    // خضار فوق السلة
    canvas.drawCircle(Offset(w * .3, h * .3), w * .2, radP(Rect.fromCircle(center: Offset(w * .3, h * .3), radius: w * .2), const Color(0xFFFF7A6A), const Color(0xFFC41E2A)));
    canvas.drawOval(Rect.fromCenter(center: Offset(w * .62, h * .24), width: w * .22, height: h * .42), linP(Rect.fromLTWH(w * .5, h * .03, w * .24, h * .42), const Color(0xFFFFE680), const Color(0xFFF0A81A)));
    canvas.drawCircle(Offset(w * .75, h * .4), w * .14, fillP(const Color(0xFF3FBF55)));
    canvas.drawCircle(Offset(w * .46, h * .42), w * .13, fillP(const Color(0xFFFF9A2E)));
    final body = Path()
      ..moveTo(w * .04, h * .42)
      ..lineTo(w * .96, h * .42)
      ..lineTo(w * .86, h * .96)
      ..lineTo(w * .14, h * .96)
      ..close();
    canvas.drawPath(body, linP(Offset.zero & s, const Color(0xFFD9924A), const Color(0xFF8A5126)));
    canvas.drawPath(body, strokeP(CC.woodDark, 2.4));
    final weave = strokeP(CC.woodDark.withValues(alpha: .4), 1.6);
    for (var i = 1; i < 4; i++) {
      canvas.drawLine(Offset(w * .08 + i * .03 * w, h * (.42 + i * .13)), Offset(w * .92 - i * .03 * w, h * (.42 + i * .13)), weave);
    }
    for (var i = 1; i < 6; i++) {
      canvas.drawLine(Offset(w * (.04 + i * .15), h * .42), Offset(w * (.14 + i * .12), h * .96), weave);
    }
  }

  @override
  bool shouldRepaint(BasketPainter o) => false;
}

class PotPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    // كومة عملات
    for (var i = 0; i < 9; i++) {
      final o = Offset(w * (.2 + (i % 5) * .15), h * (.2 + (i ~/ 5) * .1 + (i % 2) * .03));
      canvas.drawCircle(o, w * .12, radP(Rect.fromCircle(center: o, radius: w * .12), CC.goldLight, CC.gold));
      canvas.drawCircle(o, w * .12, strokeP(CC.goldDark, 1.6));
    }
    final body = Path()
      ..moveTo(w * .1, h * .36)
      ..quadraticBezierTo(0, h * .75, w * .22, h * .92)
      ..lineTo(w * .78, h * .92)
      ..quadraticBezierTo(w, h * .75, w * .9, h * .36)
      ..close();
    canvas.drawPath(body, radP(Offset.zero & s, const Color(0xFFFFD25A), const Color(0xFFB7791F)));
    canvas.drawPath(body, strokeP(CC.goldDark, 2.4));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .06, h * .32, w * .88, h * .1), const Radius.circular(6)), fillP(CC.gold));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .06, h * .32, w * .88, h * .1), const Radius.circular(6)), strokeP(CC.goldDark, 2));
    final paw = PawPainter(CC.goldDark.withValues(alpha: .7));
    canvas.save();
    canvas.translate(w * .32, h * .5);
    paw.paint(canvas, Size(w * .36, h * .36));
    canvas.restore();
  }

  @override
  bool shouldRepaint(PotPainter o) => false;
}

// ───────────────────────── انفجار عملات عند الفوز ─────────────────────────
class CoinBurstPainter extends CustomPainter {
  final double t; // 0..1
  CoinBurstPainter(this.t);
  @override
  void paint(Canvas canvas, Size s) {
    if (t <= 0 || t >= 1) return;
    final c = s.center(Offset.zero);
    final rnd = math.Random(7);
    for (var i = 0; i < 26; i++) {
      final a = rnd.nextDouble() * 2 * math.pi;
      final sp = .35 + rnd.nextDouble() * .65;
      final d = Curves.easeOut.transform(t) * s.width * .5 * sp;
      final grav = t * t * s.height * .25;
      final p = c + Offset(math.cos(a) * d, math.sin(a) * d * .8 + grav - s.height * .08);
      final r = 5.0 + rnd.nextDouble() * 5;
      final sq = (math.cos(t * 14 + i)).abs().clamp(.25, 1.0);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.scale(sq, 1);
      canvas.drawCircle(Offset.zero, r, fillP(CC.gold.withValues(alpha: 1 - t * .85)));
      canvas.drawCircle(Offset.zero, r, strokeP(CC.goldDark.withValues(alpha: 1 - t), 1.4));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(CoinBurstPainter o) => o.t != t;
}
