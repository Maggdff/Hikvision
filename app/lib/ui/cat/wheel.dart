// ignore_for_file: avoid_renaming_method_parameters
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'art.dart';

String fmt(int n) {
  final neg = n < 0;
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${neg ? '-' : ''}$b';
}

/// عجلة القط الجشع: ثمانية أطباق على أذرع خشبية حول مركز ذهبي مضيء فيه القط. تدور كاملة ثم تعود لوضعها الأصلي والأطباق منتصبة.
class CatWheel extends StatelessWidget {
  final double side;
  final List<int> mults;
  final int lit; // الطبق المضيء (-1 لا شيء)
  final double rot; // دوران العجلة بالراديان
  final List<int> bets;
  final double pulse; // 0..1 نبض الإضاءة
  final double bulbPhase; // 0..1
  final bool excited, blink;
  final int seconds; // يُخفى إن كان صفرًا
  final String label; // النص فوق العدّاد في المركز
  final int hot; // الطبق الأكثر رهانًا (-1 لا شيء)
  final void Function(int) onTap;
  const CatWheel({
    super.key,
    required this.side,
    required this.mults,
    required this.lit,
    required this.rot,
    required this.bets,
    required this.pulse,
    required this.bulbPhase,
    required this.excited,
    required this.blink,
    required this.seconds,
    required this.label,
    this.hot = -1,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final n = mults.length;
    final R = side * .335;
    final plate = side * .225;
    final hub = side * .35;
    final c = Offset(side / 2, side * .5);
    return SizedBox(
      width: side, height: side * 1.02,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: CustomPaint(painter: _FramePainter(side, R, n, rot))),
        for (var i = 0; i < n; i++) _plate(i, n, R, plate, c),
        Positioned(
          left: c.dx - hub / 2, top: c.dy - hub / 2, width: hub, height: hub,
          child: _Hub(size: hub, bulbPhase: bulbPhase, excited: excited, blink: blink, seconds: seconds, label: label),
        ),
      ]),
    );
  }

  Widget _plate(int i, int n, double R, double plate, Offset c) {
    final a = -math.pi / 2 + i * 2 * math.pi / n + rot;
    final isLit = lit == i;
    final bet = i < bets.length ? bets[i] : 0;
    return Positioned(
      left: c.dx + R * math.cos(a) - plate / 2,
      top: c.dy + R * math.sin(a) - plate / 2,
      width: plate, height: plate,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(i),
        child: Transform.scale(
          scale: isLit ? 1.08 + .04 * pulse : 1,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            CustomPaint(size: Size(plate, plate), painter: _PlatePainter(isLit, pulse)),
            Positioned(left: plate * .1, top: plate * .12, width: plate * .66, height: plate * .76, child: FoodIcon(i, plate * .66)),
            Positioned(
              right: -plate * .12, top: plate * .3,
              child: OutText('×${mults[i]}', plate * .28, sw: 5),
            ),
            if (i == 0)
              Positioned(
                top: -plate * .12, right: plate * .12,
                child: Transform.rotate(
                  angle: .12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: CC.red, borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.white, width: 1.2)),
                    child: Text('الأعلى', style: TextStyle(fontSize: plate * .15, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              ),
            if (hot == i)
              Positioned(
                top: -plate * .1, left: -plate * .08,
                child: Transform.rotate(
                  angle: -.14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: const Color(0xFFE8321E), borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.white, width: 1.2)),
                    child: Text('Hot', style: TextStyle(fontSize: plate * .15, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              ),
            if (bet > 0)
              Positioned(
                bottom: -plate * .08,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [CC.cream, CC.creamDark]),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: CC.woodDark, width: 1.6),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Coin(plate * .16),
                    const SizedBox(width: 3),
                    Text(fmt(bet), style: TextStyle(fontSize: plate * .17, fontWeight: FontWeight.w900, color: CC.ink)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _PlatePainter extends CustomPainter {
  final bool lit;
  final double pulse;
  _PlatePainter(this.lit, this.pulse);
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    if (lit) {
      canvas.drawCircle(c, r * (1.25 + .1 * pulse), Paint()..shader = RadialGradient(colors: [CC.goldLight.withValues(alpha: .95), CC.gold.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r * 1.4)));
    }
    canvas.drawCircle(c + const Offset(0, 4), r, fillP(Colors.black.withValues(alpha: .32)));
    // الحافة الخشبية الذهبية السميكة
    canvas.drawCircle(c, r, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE9A25A), Color(0xFF8A4A1E)]).createShader(Rect.fromCircle(center: c, radius: r)));
    canvas.drawCircle(c, r, strokeP(CC.woodDark, 2.4));
    canvas.drawCircle(c, r * .93, strokeP(lit ? CC.goldLight : const Color(0xFFF3C77A), 2.2));
    // الوجه الكريمي
    final face = Rect.fromCircle(center: c, radius: r * .84);
    canvas.drawCircle(c, r * .84, Paint()..shader = RadialGradient(center: const Alignment(-.3, -.4), colors: [lit ? const Color(0xFFFFF8DD) : const Color(0xFFFFF4D6), lit ? const Color(0xFFFFE08A) : CC.creamDark]).createShader(face));
    canvas.drawCircle(c, r * .84, strokeP(const Color(0xFF9C6A32).withValues(alpha: .6), 1.8));
    // لمعة
    canvas.drawArc(Rect.fromCircle(center: c, radius: r * .7), math.pi * 1.05, math.pi * .45, false, strokeP(Colors.white.withValues(alpha: .7), 3));
  }

  @override
  bool shouldRepaint(_PlatePainter o) => o.lit != lit || o.pulse != pulse;
}

class _FramePainter extends CustomPainter {
  final double side, R, rot;
  final int n;
  _FramePainter(this.side, this.R, this.n, this.rot);
  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(side / 2, side * .5);
    // منصة وقاعدة
    final deck = RRect.fromRectAndRadius(Rect.fromLTWH(side * .08, side * .93, side * .84, side * .085), Radius.circular(side * .03));
    drawWood(canvas, deck, grain: 2);
    for (final sg in [-1.0, 1.0]) {
      final leg = Path()
        ..moveTo(c.dx + sg * side * .03, c.dy)
        ..lineTo(c.dx + sg * side * .24, side * .94)
        ..lineTo(c.dx + sg * side * .1, side * .94)
        ..lineTo(c.dx - sg * side * .0, c.dy + side * .1)
        ..close();
      canvas.drawPath(leg.shift(const Offset(0, 4)), fillP(Colors.black.withValues(alpha: .25)));
      canvas.drawPath(leg, linP(Rect.fromLTWH(c.dx - side * .3, c.dy, side * .6, side * .5), CC.woodLight, CC.wood, from: Alignment.centerLeft, to: Alignment.centerRight));
      canvas.drawPath(leg, strokeP(CC.woodDark, 2.4));
    }
    // أذرع عريضة تدور مع العجلة
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / n + rot;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(a);
      final w = side * .058;
      final rr = RRect.fromRectAndRadius(Rect.fromLTRB(0, -w / 2, R, w / 2), Radius.circular(w * .3));
      canvas.drawRRect(rr.shift(const Offset(0, 3)), fillP(Colors.black.withValues(alpha: .25)));
      canvas.drawRRect(rr, linP(rr.outerRect, CC.woodLight, CC.wood));
      canvas.drawRRect(rr, strokeP(CC.woodDark, 2.2));
      canvas.drawLine(Offset(R * .22, -w * .18), Offset(R * .86, -w * .18), strokeP(Colors.white.withValues(alpha: .3), 1.6));
      canvas.drawCircle(Offset(R * .55, 0), w * .13, fillP(const Color(0xFFFFF1CF)));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_FramePainter o) => o.rot != rot;
}

class _Hub extends StatelessWidget {
  final double size, bulbPhase;
  final bool excited, blink;
  final int seconds;
  final String label;
  const _Hub({required this.size, required this.bulbPhase, required this.excited, required this.blink, required this.seconds, required this.label});
  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
      Positioned.fill(child: CustomPaint(painter: _HubPainter(bulbPhase))),
      Positioned(
        left: size * .13, right: size * .13, top: -size * .13, height: size * .78,
        child: CustomPaint(painter: CatHeroPainter(excited: excited, blink: blink)),
      ),
      Positioned(
        left: size * .14, right: size * .14, bottom: size * .1, height: size * .3,
        child: CustomPaint(
          painter: _PlankPainter(),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: TextStyle(fontSize: size * .075, fontWeight: FontWeight.w800, color: CC.goldLight, height: 1.1)),
              if (seconds > 0) Text('${seconds}s', style: TextStyle(fontSize: size * .115, fontWeight: FontWeight.w900, color: Colors.white, height: 1.05, shadows: const [Shadow(color: CC.woodDark, blurRadius: 3, offset: Offset(0, 1.5))])),
            ]),
          ),
        ),
      ),
    ]);
  }
}

class _PlankPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    drawWood(canvas, RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height * .3)), grain: 3);
  }

  @override
  bool shouldRepaint(_PlankPainter o) => false;
}

class _HubPainter extends CustomPainter {
  final double phase;
  _HubPainter(this.phase);
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    canvas.drawCircle(c + const Offset(0, 5), r, fillP(Colors.black.withValues(alpha: .3)));
    canvas.drawCircle(c, r, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFE27A), Color(0xFFC98512)]).createShader(Rect.fromCircle(center: c, radius: r)));
    canvas.drawCircle(c, r, strokeP(CC.goldDark, 2.6));
    // المصابيح
    const count = 18;
    for (var i = 0; i < count; i++) {
      final a = i * 2 * math.pi / count;
      final on = ((i / count + phase) % 1.0) < .5;
      final p = c + Offset(math.cos(a), math.sin(a)) * r * .9;
      if (on) canvas.drawCircle(p, r * .085, Paint()..shader = RadialGradient(colors: [Colors.white.withValues(alpha: .95), CC.goldLight.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: p, radius: r * .17)));
      canvas.drawCircle(p, r * .047, fillP(on ? Colors.white : const Color(0xFFFFE9A8)));
      canvas.drawCircle(p, r * .047, strokeP(CC.goldDark.withValues(alpha: .7), 1));
    }
    // قرص خشبي داخلي
    final inner = Rect.fromCircle(center: c, radius: r * .78);
    canvas.drawCircle(c, r * .78, Paint()..shader = const RadialGradient(colors: [Color(0xFF9A5B2B), Color(0xFF5E3014)]).createShader(inner));
    canvas.drawCircle(c, r * .78, strokeP(CC.goldDark, 2.4));
  }

  @override
  bool shouldRepaint(_HubPainter o) => o.phase != phase;
}
