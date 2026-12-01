import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/colors.dart';
import 'widgets.dart';

/// القط الجشع — رسومات أصلية بـ CustomPaint: عجلة بثمانية أطباق، قط في المركز، وفاكهة/طعام مرسوم بالكود.
class CatBoard extends StatefulWidget {
  final List<Map> items;
  final List<int> chips;
  final Map? last; // {seq, item, deltas}
  final List<int> history;
  final List<int> myBets;
  final int chip;
  final bool canBet, ready;
  final int secondsLeft, score, round, rounds;
  final int myDelta; // نتيجة آخر جولة لك
  final void Function(int) onChip, onBet;
  final VoidCallback onReady, onClear;
  const CatBoard({
    super.key,
    required this.items,
    required this.chips,
    required this.last,
    required this.history,
    required this.myBets,
    required this.chip,
    required this.canBet,
    required this.ready,
    required this.secondsLeft,
    required this.score,
    required this.round,
    required this.rounds,
    required this.myDelta,
    required this.onChip,
    required this.onBet,
    required this.onReady,
    required this.onClear,
  });
  @override
  State<CatBoard> createState() => _CatBoardState();
}

class _CatBoardState extends State<CatBoard> with TickerProviderStateMixin {
  late final AnimationController ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  late final AnimationController idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  int? seenSeq;
  int landed = -1;
  bool showResult = false;

  @override
  void initState() {
    super.initState();
    final l = widget.last;
    if (l != null) {
      seenSeq = (l['seq'] as num).toInt();
      landed = (l['item'] as num).toInt();
      ctl.value = 1;
    }
    ctl.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => showResult = true);
    });
  }

  @override
  void didUpdateWidget(CatBoard old) {
    super.didUpdateWidget(old);
    final l = widget.last;
    if (l == null) return;
    final seq = (l['seq'] as num).toInt();
    if (seq != seenSeq) {
      seenSeq = seq;
      landed = (l['item'] as num).toInt();
      showResult = false;
      ctl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    ctl.dispose();
    idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.items.length;
    return AnimatedBuilder(
      animation: Listenable.merge([ctl, idle]),
      builder: (_, __) {
        final running = ctl.isAnimating;
        final total = 4 * n + (landed < 0 ? 0 : landed);
        final hop = landed < 0 ? -1 : (Curves.easeOutCubic.transform(ctl.value) * total).floor() % n;
        final lit = running ? hop : landed;
        final bounce = running ? 0.0 : (landed >= 0 && ctl.value >= 1 ? idle.value : 0.0);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF18322B), Color(0xFF0F1512)]),
            border: Border.all(color: C.line),
          ),
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
          child: Column(children: [
            LayoutBuilder(builder: (context, c) {
              final side = c.maxWidth;
              final R = side * .355; // نصف قطر دائرة الأطباق
              final plate = side * .235;
              final ctr = Offset(side / 2, side / 2);
              return SizedBox(
                width: side, height: side,
                child: Stack(children: [
                  Positioned.fill(child: CustomPaint(painter: _WheelBack(R, n))),
                  for (var i = 0; i < n; i++)
                    Positioned(
                      left: ctr.dx + R * math.cos(-math.pi / 2 + i * 2 * math.pi / n) - plate / 2,
                      top: ctr.dy + R * math.sin(-math.pi / 2 + i * 2 * math.pi / n) - plate / 2,
                      width: plate, height: plate + 6,
                      child: GestureDetector(
                        onTap: widget.canBet && !running ? () => widget.onBet(i) : null,
                        child: Transform.scale(
                          scale: lit == i ? 1.1 + (lit == landed && !running ? .06 * bounce : 0) : 1,
                          child: _Plate(
                            idx: i,
                            mult: widget.items[i]['m'] as int,
                            lit: lit == i,
                            bet: i < widget.myBets.length ? widget.myBets[i] : 0,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: ctr.dx - side * .19, top: ctr.dy - side * .19, width: side * .38, height: side * .38,
                    child: _Hub(running: running, seconds: widget.secondsLeft, result: showResult && !running ? widget.myDelta : null, idle: idle.value),
                  ),
                ]),
              );
            }),
            const SizedBox(height: 8),
            // سجل النتائج
            SizedBox(
              height: 44,
              child: Row(children: [
                Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('النتيجة', style: plex(12, color: C.muted))),
                Expanded(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    children: [
                      for (var k = widget.history.length - 1; k >= 0; k--)
                        Container(
                          width: 38, height: 38,
                          margin: const EdgeInsetsDirectional.only(end: 6),
                          decoration: BoxDecoration(shape: BoxShape.circle, color: C.paper, border: Border.all(color: k == widget.history.length - 1 ? C.amber : Colors.transparent, width: 2)),
                          child: CustomPaint(painter: _FoodPainter(widget.history[k])),
                        ),
                    ],
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(children: [
                Text('الجولة ${widget.round}/${widget.rounds}', style: plex(12.5, color: C.muted)),
                const Spacer(),
                Text('رصيدك ', style: plex(12.5, color: C.muted)),
                Text('${widget.score}', style: kufi(17, color: C.amber)),
              ]),
            ),
            const SizedBox(height: 10),
            // الرقائق
            SizedBox(
              height: 74,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final v in widget.chips)
                  GestureDetector(
                    onTap: () => widget.onChip(v),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 64, height: widget.chip == v ? 72 : 62,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      child: CustomPaint(painter: _ChipPainter(v, widget.chip == v)),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _Btn('مسح', widget.canBet ? widget.onClear : null, filled: false)),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: _Btn(widget.ready ? 'بانتظار الباقين…' : 'تأكيد الرهان', widget.canBet && !widget.ready ? widget.onReady : null)),
            ]),
          ]),
        );
      },
    );
  }
}

class _Btn extends StatelessWidget {
  final String t;
  final VoidCallback? onTap;
  final bool filled;
  const _Btn(this.t, this.onTap, {this.filled = true});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .45 : 1,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: filled ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFC862), C.amber]) : null,
              color: filled ? null : C.surface2,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(t, style: plex(15, w: FontWeight.w700, color: filled ? C.onAmber : C.cream)),
          ),
        ),
      );
}

class _Plate extends StatelessWidget {
  final int idx, mult, bet;
  final bool lit;
  const _Plate({required this.idx, required this.mult, required this.lit, required this.bet});
  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
      Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: lit ? const [Color(0xFFFFF3C8), C.amber] : const [Color(0xFFFBF5E6), Color(0xFFE6D9BC)]),
          border: Border.all(color: lit ? const Color(0xFFFFE08A) : const Color(0xFF8A6A3C), width: lit ? 4 : 3),
          boxShadow: [BoxShadow(color: lit ? C.amber.withOpacity(.8) : Colors.black54, blurRadius: lit ? 20 : 6, offset: const Offset(0, 3))],
        ),
        child: Padding(padding: const EdgeInsets.all(6), child: CustomPaint(painter: _FoodPainter(idx))),
      ),
      Positioned(
        right: -4, top: 0,
        child: _Outlined('×$mult', 15),
      ),
      if (bet > 0)
        Positioned(
          bottom: -6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(10), border: Border.all(color: C.amber, width: 1.5)),
            child: Text('$bet', style: plex(11.5, w: FontWeight.w700, color: C.amber)),
          ),
        ),
    ]);
  }
}

class _Outlined extends StatelessWidget {
  final String t;
  final double size;
  const _Outlined(this.t, this.size);
  @override
  Widget build(BuildContext context) => Stack(children: [
        Text(t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = C.ink)),
        Text(t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: C.amber)),
      ]);
}

class _Hub extends StatelessWidget {
  final bool running;
  final int seconds;
  final int? result;
  final double idle;
  const _Hub({required this.running, required this.seconds, required this.result, required this.idle});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(colors: [Color(0xFF3A4A40), C.surface]),
        border: Border.all(color: C.amber, width: 4),
        boxShadow: [BoxShadow(color: C.amber.withOpacity(.35), blurRadius: 22)],
      ),
      child: Stack(alignment: Alignment.center, children: [
        Positioned(
          top: 6, left: 0, right: 0, bottom: 34,
          child: Transform.translate(offset: Offset(0, -3 * idle), child: CustomPaint(painter: _CatFace(excited: running))),
        ),
        Positioned(
          bottom: 8,
          child: result != null
              ? _Outlined(result! > 0 ? '+$result' : result! < 0 ? '$result' : '0', 20)
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(running ? 'يختار…' : 'حدد الوقت', style: plex(11, color: C.muted)),
                  Text(running ? '' : '${seconds}s', style: kufi(18, color: C.cream)),
                ]),
        ),
      ]),
    );
  }
}

class _WheelBack extends CustomPainter {
  final double R;
  final int n;
  _WheelBack(this.R, this.n);
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    // وهج خلف العجلة
    canvas.drawCircle(c, R * 1.25, Paint()..shader = RadialGradient(colors: [C.amber.withOpacity(.16), Colors.transparent]).createShader(Rect.fromCircle(center: c, radius: R * 1.3)));
    // الأذرع
    final spoke = Paint()..color = const Color(0xFF8A6A3C)..strokeWidth = 7..strokeCap = StrokeCap.round;
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / n;
      canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * R, spoke);
    }
    // الإطار والمصابيح
    canvas.drawCircle(c, R, Paint()..color = const Color(0xFF6B4F2A)..style = PaintingStyle.stroke..strokeWidth = 6);
    final bulb = Paint()..color = const Color(0xFFFFE08A);
    for (var i = 0; i < n * 3; i++) {
      final a = i * 2 * math.pi / (n * 3);
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * R * .6, 3, bulb);
    }
    // القاعدة
    final base = Path()
      ..moveTo(c.dx - R * .55, s.height - 4)
      ..lineTo(c.dx, c.dy)
      ..lineTo(c.dx + R * .55, s.height - 4);
    canvas.drawPath(base, Paint()..color = const Color(0xFF6B4F2A).withOpacity(.55)..style = PaintingStyle.stroke..strokeWidth = 8..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_WheelBack o) => false;
}

class _ChipPainter extends CustomPainter {
  final int v;
  final bool sel;
  _ChipPainter(this.v, this.sel);
  static const _cols = {10: Color(0xFF4FA3E0), 50: Color(0xFF3FA66B), 100: Color(0xFFE5822E), 500: Color(0xFF8F5BD6)};
  @override
  void paint(Canvas canvas, Size s) {
    final col = _cols[v] ?? C.amber;
    final c = Offset(s.width / 2, s.height / 2);
    final r = math.min(s.width, s.height) / 2 - 2;
    if (sel) canvas.drawCircle(c, r + 3, Paint()..color = C.amber);
    canvas.drawCircle(c, r, Paint()..shader = RadialGradient(colors: [Color.lerp(col, Colors.white, .35)!, col]).createShader(Rect.fromCircle(center: c, radius: r)));
    final dash = Paint()..color = Colors.white.withOpacity(.85)..strokeWidth = 4..strokeCap = StrokeCap.butt;
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r - 1), c + Offset(math.cos(a), math.sin(a)) * (r - 7), dash);
    }
    canvas.drawCircle(c, r * .66, Paint()..color = col.withOpacity(.9)..style = PaintingStyle.stroke..strokeWidth = 2);
    final tp = TextPainter(
      text: TextSpan(text: '$v', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white, shadows: [Shadow(color: Colors.black54, blurRadius: 2, offset: Offset(0, 1))])),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_ChipPainter o) => o.sel != sel || o.v != v;
}

/// القط (تصميم أصلي): وجه كريمي بأذنين وخدين وقوس فم، بدون أي شخصية موجودة.
class _CatFace extends CustomPainter {
  final bool excited;
  _CatFace({required this.excited});
  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height * .56);
    final r = math.min(s.width, s.height) * .42;
    final fur = Paint()..shader = const RadialGradient(colors: [Color(0xFFFFF7E8), Color(0xFFF1D9A8)]).createShader(Rect.fromCircle(center: c, radius: r));
    final earOut = Paint()..color = const Color(0xFFF1D9A8);
    final earIn = Paint()..color = const Color(0xFFF08A7B);
    for (final sg in [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(c.dx + sg * r * .95, c.dy - r * .1)
        ..lineTo(c.dx + sg * r * .78, c.dy - r * 1.3)
        ..lineTo(c.dx + sg * r * .1, c.dy - r * .85)
        ..close();
      canvas.drawPath(p, earOut);
      final q = Path()
        ..moveTo(c.dx + sg * r * .78, c.dy - r * .3)
        ..lineTo(c.dx + sg * r * .7, c.dy - r * 1.0)
        ..lineTo(c.dx + sg * r * .3, c.dy - r * .78)
        ..close();
      canvas.drawPath(q, earIn);
    }
    canvas.drawCircle(c, r, fur);
    // بقع على الجبهة
    final stripe = Paint()..color = const Color(0xFFE59A4B)..strokeWidth = 3.5..strokeCap = StrokeCap.round;
    for (final dx in [-.22, 0.0, .22]) {
      canvas.drawLine(c + Offset(r * dx, -r * .98), c + Offset(r * dx * .8, -r * .66), stripe);
    }
    // الخدان
    canvas.drawCircle(c + Offset(-r * .6, r * .28), r * .17, Paint()..color = const Color(0xFFF59C8E).withOpacity(.7));
    canvas.drawCircle(c + Offset(r * .6, r * .28), r * .17, Paint()..color = const Color(0xFFF59C8E).withOpacity(.7));
    // العينان
    final eye = Paint()..color = const Color(0xFF2A1A00);
    for (final sg in [-1.0, 1.0]) {
      final e = c + Offset(sg * r * .38, -r * .08);
      canvas.drawOval(Rect.fromCenter(center: e, width: r * .3, height: excited ? r * .46 : r * .36), eye);
      canvas.drawCircle(e + Offset(-r * .05, -r * .08), r * .06, Paint()..color = Colors.white);
    }
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - r * .09, c.dy + r * .16)
        ..lineTo(c.dx + r * .09, c.dy + r * .16)
        ..lineTo(c.dx, c.dy + r * .27)
        ..close(),
      Paint()..color = const Color(0xFFE5675B),
    );
    final mouth = Path();
    if (excited) {
      mouth.addOval(Rect.fromCenter(center: c + Offset(0, r * .5), width: r * .36, height: r * .3));
      canvas.drawPath(mouth, Paint()..color = const Color(0xFF7A2E2A));
    } else {
      mouth
        ..moveTo(c.dx, c.dy + r * .27)
        ..quadraticBezierTo(c.dx - r * .15, c.dy + r * .48, c.dx - r * .32, c.dy + r * .34)
        ..moveTo(c.dx, c.dy + r * .27)
        ..quadraticBezierTo(c.dx + r * .15, c.dy + r * .48, c.dx + r * .32, c.dy + r * .34);
      canvas.drawPath(mouth, Paint()..color = const Color(0xFF2A1A00)..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeCap = StrokeCap.round);
    }
    final w = Paint()..color = const Color(0xFF8A6A3C)..strokeWidth = 1.5;
    for (final sg in [-1.0, 1.0]) {
      for (final dy in [.22, .36]) {
        canvas.drawLine(c + Offset(sg * r * .72, r * dy), c + Offset(sg * r * 1.25, r * (dy - .08)), w);
      }
    }
  }

  @override
  bool shouldRepaint(_CatFace o) => o.excited != excited;
}

/// أطعمة مرسومة بالكود (0 دجاجة، 1 طماطم، 2 لحم، 3 فلفل، 4 سمكة، 5 جزر، 6 جمبري، 7 ذرة).
class _FoodPainter extends CustomPainter {
  final int idx;
  _FoodPainter(this.idx);
  Paint _p(Color c) => Paint()..color = c;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final u = math.min(s.width, s.height) / 2 * .8;
    switch (idx) {
      case 0: // دجاجة
        canvas.drawCircle(c + Offset(0, u * .1), u * .78, _p(Colors.white));
        canvas.drawCircle(c + Offset(0, u * .1), u * .78, _p(const Color(0xFFE9E2D2))..style = PaintingStyle.stroke..strokeWidth = 1.5);
        for (final dx in [-.3, 0.0, .3]) {
          canvas.drawCircle(c + Offset(u * dx, -u * .72), u * .22, _p(const Color(0xFFE5484D)));
        }
        canvas.drawPath(Path()..moveTo(c.dx + u * .55, c.dy)..lineTo(c.dx + u * 1.05, c.dy + u * .12)..lineTo(c.dx + u * .55, c.dy + u * .3)..close(), _p(const Color(0xFFF4A93B)));
        canvas.drawCircle(c + Offset(u * .25, -u * .1), u * .09, _p(const Color(0xFF2A1A00)));
        canvas.drawCircle(c + Offset(u * .1, u * .38), u * .12, _p(const Color(0xFFF59C8E).withOpacity(.7)));
        break;
      case 1: // طماطم
        canvas.drawCircle(c + Offset(0, u * .1), u * .85, _p(const Color(0xFFE5484D)));
        canvas.drawCircle(c + Offset(-u * .3, -u * .2), u * .2, _p(Colors.white.withOpacity(.35)));
        _star(canvas, c + Offset(0, -u * .65), u * .42, const Color(0xFF3FA66B));
        break;
      case 2: // لحم
        final meat = Path()
          ..moveTo(c.dx - u * .8, c.dy - u * .1)
          ..quadraticBezierTo(c.dx - u * .7, c.dy - u * .8, c.dx + u * .1, c.dy - u * .7)
          ..quadraticBezierTo(c.dx + u * .9, c.dy - u * .5, c.dx + u * .8, c.dy + u * .2)
          ..quadraticBezierTo(c.dx + u * .6, c.dy + u * .8, c.dx - u * .2, c.dy + u * .7)
          ..quadraticBezierTo(c.dx - u * .9, c.dy + u * .6, c.dx - u * .8, c.dy - u * .1);
        canvas.drawPath(meat, _p(const Color(0xFFC0463E)));
        canvas.drawPath(meat, _p(const Color(0xFF8E2B26))..style = PaintingStyle.stroke..strokeWidth = 3);
        canvas.drawCircle(c + Offset(u * .15, 0), u * .26, _p(const Color(0xFFFFF3D6)));
        canvas.drawCircle(c + Offset(u * .15, 0), u * .1, _p(const Color(0xFFE9D3A0)));
        break;
      case 3: // فلفل
        final pep = Path()
          ..moveTo(c.dx - u * .6, c.dy - u * .5)
          ..quadraticBezierTo(c.dx, c.dy - u * .8, c.dx + u * .6, c.dy - u * .5)
          ..quadraticBezierTo(c.dx + u * .95, c.dy + u * .3, c.dx + u * .35, c.dy + u * .85)
          ..quadraticBezierTo(c.dx, c.dy + u * .6, c.dx - u * .35, c.dy + u * .85)
          ..quadraticBezierTo(c.dx - u * .95, c.dy + u * .3, c.dx - u * .6, c.dy - u * .5);
        canvas.drawPath(pep, _p(const Color(0xFFD7263D)));
        canvas.drawOval(Rect.fromCenter(center: c + Offset(-u * .3, -u * .2), width: u * .25, height: u * .45), _p(Colors.white.withOpacity(.3)));
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c + Offset(0, -u * .78), width: u * .22, height: u * .4), const Radius.circular(4)), _p(const Color(0xFF3FA66B)));
        break;
      case 4: // سمكة
        final body = Rect.fromCenter(center: c + Offset(-u * .12, 0), width: u * 1.5, height: u * 1.0);
        canvas.drawPath(Path()..moveTo(c.dx + u * .5, c.dy)..lineTo(c.dx + u * 1.0, c.dy - u * .45)..lineTo(c.dx + u * 1.0, c.dy + u * .45)..close(), _p(const Color(0xFF2E8BC0)));
        canvas.drawOval(body, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF58C1E8), Color(0xFF2E8BC0)]).createShader(body));
        canvas.drawArc(Rect.fromCenter(center: c + Offset(-u * .12, u * .2), width: u * 1.3, height: u * .5), 0, math.pi, false, _p(const Color(0xFFE9F6FB))..style = PaintingStyle.stroke..strokeWidth = 4);
        canvas.drawCircle(c + Offset(-u * .6, -u * .12), u * .12, _p(Colors.white));
        canvas.drawCircle(c + Offset(-u * .62, -u * .12), u * .06, _p(const Color(0xFF2A1A00)));
        break;
      case 5: // جزر
        canvas.drawPath(Path()..moveTo(c.dx - u * .2, c.dy - u * .55)..lineTo(c.dx + u * .5, c.dy - u * .15)..lineTo(c.dx - u * .55, c.dy + u * .95)..close(), _p(const Color(0xFFF08A24)));
        final l = _p(const Color(0xFFD9701A))..strokeWidth = 2.5;
        canvas.drawLine(c + Offset(-u * .05, -u * .2), c + Offset(u * .2, -u * .12), l);
        canvas.drawLine(c + Offset(-u * .2, u * .2), c + Offset(u * .05, u * .26), l);
        for (final a in [-.9, -.5, -.1]) {
          canvas.drawLine(c + Offset(-u * .05, -u * .42), c + Offset(u * .45 * math.cos(a - 1.1) - u * .05, -u * .42 + u * .6 * math.sin(a - 1.1)), _p(const Color(0xFF3FA66B))..strokeWidth = 5..strokeCap = StrokeCap.round);
        }
        break;
      case 6: // جمبري
        final sh = Path()
          ..moveTo(c.dx + u * .7, c.dy - u * .5)
          ..quadraticBezierTo(c.dx + u * .1, c.dy - u * 1.0, c.dx - u * .55, c.dy - u * .35)
          ..quadraticBezierTo(c.dx - u * 1.0, c.dy + u * .3, c.dx - u * .3, c.dy + u * .7)
          ..quadraticBezierTo(c.dx + u * .3, c.dy + u * .95, c.dx + u * .75, c.dy + u * .55);
        canvas.drawPath(sh, _p(Colors.transparent)..style = PaintingStyle.stroke..strokeWidth = 1);
        canvas.drawPath(sh, Paint()..color = const Color(0xFFF2845C)..style = PaintingStyle.stroke..strokeWidth = u * .42..strokeCap = StrokeCap.round);
        canvas.drawPath(sh, Paint()..color = const Color(0xFFFFB38F)..style = PaintingStyle.stroke..strokeWidth = u * .14..strokeCap = StrokeCap.round);
        break;
      case 7: // ذرة
        final cob = Rect.fromCenter(center: c, width: u * .8, height: u * 1.6);
        canvas.drawOval(cob, _p(const Color(0xFFF7C948)));
        final k = _p(const Color(0xFFE0A526));
        for (var r = -3; r <= 3; r++) {
          for (var q = -1; q <= 1; q++) {
            canvas.drawCircle(c + Offset(q * u * .22, r * u * .21), u * .07, k);
          }
        }
        canvas.drawPath(Path()..moveTo(c.dx - u * .7, c.dy + u * .85)..quadraticBezierTo(c.dx - u * .5, c.dy - u * .2, c.dx, c.dy + u * .2)..quadraticBezierTo(c.dx - u * .1, c.dy + u * .7, c.dx - u * .7, c.dy + u * .85), _p(const Color(0xFF3FA66B)));
        canvas.drawPath(Path()..moveTo(c.dx + u * .7, c.dy + u * .85)..quadraticBezierTo(c.dx + u * .5, c.dy - u * .2, c.dx, c.dy + u * .2)..quadraticBezierTo(c.dx + u * .1, c.dy + u * .7, c.dx + u * .7, c.dy + u * .85), _p(const Color(0xFF2E8B57)));
        break;
    }
  }

  void _star(Canvas canvas, Offset c, double r, Color col) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * .45;
      final pt = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(p..close(), _p(col));
  }

  @override
  bool shouldRepaint(_FoodPainter o) => o.idx != idx;
}
