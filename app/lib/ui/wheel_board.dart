import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'tabletop/geometry.dart';
import 'tabletop/models.dart';
import 'tabletop/view.dart';

import '../core/colors.dart';
import 'widgets.dart';

/// عجلة الحظ مرسومة بـ CustomPaint. النتيجة يحددها الخادم؛ العجلة تدور بالرسوم حتى القطاع المُرسل.
class WheelBoard extends StatefulWidget {
  final List<Map> segments;
  final Map? last; // {uid, seg, seq, gained}
  final bool canSpin;
  final VoidCallback onSpin;
  const WheelBoard({super.key, required this.segments, required this.last, required this.canSpin, required this.onSpin});
  @override
  State<WheelBoard> createState() => _WheelBoardState();
}

class _WheelBoardState extends State<WheelBoard> with SingleTickerProviderStateMixin {
  late final AnimationController ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  double from = 0, to = 0; // بالدورات
  int? seenSeq;

  double _target(int seg, double base) {
    // مركز القطاع seg عند المؤشر (أعلى العجلة): الدوران = -(seg+.5)/n دورة، مع 5 دورات كاملة إضافية
    final n = widget.segments.length;
    final want = -(seg + .5) / n;
    var t = base.floorToDouble() + want;
    while (t < base + 5) { t += 1; }
    return t;
  }

  @override
  void initState() {
    super.initState();
    final l = widget.last;
    if (l != null) {
      // دخول متأخر: ضع العجلة على آخر نتيجة بلا حركة
      seenSeq = (l['seq'] as num).toInt();
      from = to = -((l['seg'] as num).toInt() + .5) / widget.segments.length;
      ctl.value = 1;
    }
  }

  @override
  void didUpdateWidget(WheelBoard old) {
    super.didUpdateWidget(old);
    final l = widget.last;
    if (l == null) return;
    final seq = (l['seq'] as num).toInt();
    if (seq != seenSeq) {
      seenSeq = seq;
      final cur = from + (to - from) * Curves.easeOutCubic.transform(ctl.value);
      from = cur;
      to = _target((l['seg'] as num).toInt(), cur);
      ctl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AspectRatio(
        aspectRatio: 1,
        child: AnimatedBuilder(
          animation: ctl,
          builder: (_, __) {
            final turns = from + (to - from) * Curves.easeOutCubic.transform(ctl.value);
            return CustomPaint(painter: _WheelPainter(widget.segments, turns));
          },
        ),
      ),
      const SizedBox(height: 14),
      GestureDetector(
        onTap: widget.canSpin && !ctl.isAnimating ? widget.onSpin : null,
        child: Opacity(
          opacity: widget.canSpin && !ctl.isAnimating ? 1 : .45,
          child: Container(
            height: 52, width: 180,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(18)),
            child: Text('لُفّ العجلة', style: plex(16, w: FontWeight.w700, color: C.onAmber)),
          ),
        ),
      ),
    ]);
  }
}

class _WheelPainter extends CustomPainter {
  final List<Map> segs;
  final double turns;
  final bool useMesh=TableGraphics.enabled.value;
  _WheelPainter(this.segs, this.turns);

  static const _cols = [Color(0xFF212C26), Color(0xFF2E3C34)];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 14;
    final n = segs.length;
    final step = 2 * math.pi / n;
    canvas.drawCircle(c, r + 10, Paint()..color = C.surface);
    canvas.drawCircle(c, r + 10, Paint()..color = C.amber..style = PaintingStyle.stroke..strokeWidth = 3);

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(turns * 2 * math.pi);
    for (var i = 0; i < n; i++) {
      // القطاع i يبدأ من أعلى العجلة باتجاه عقارب الساعة
      final a0 = -math.pi / 2 + i * step;
      final k = segs[i]['k'];
      final color = k == 'x2' ? C.amber : k == 'half' ? C.red : k == 'zero' ? C.muted.withValues(alpha: .4) : _cols[i % 2];
      canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r), a0, step, true, Paint()..color = color);
      canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r), a0, step, true,
          Paint()..color = C.ink.withValues(alpha: .55)..style = PaintingStyle.stroke..strokeWidth = 1.5);
      final tp = TextPainter(
        text: TextSpan(
          text: segs[i]['l'] as String,
          style: TextStyle(fontSize: r * .15, fontWeight: FontWeight.w700, color: k == 'x2' ? C.onAmber : C.cream),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final am = a0 + step / 2;
      canvas.save();
      canvas.rotate(am);
      canvas.translate(r * .68, 0);
      canvas.rotate(math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
    canvas.restore();

    canvas.drawCircle(c, r * .14, Paint()..color = C.ink);
    canvas.drawCircle(c, r * .14, Paint()..color = C.amber..style = PaintingStyle.stroke..strokeWidth = 3);
    if (TableGraphics.enabled.value) {
      TableRenderer.draw(canvas,TableModels.puck('coin'),c,r*.32,pitch:math.pi/2);
      canvas.save();
      canvas.translate(c.dx,c.dy);
      canvas.rotate(turns*math.pi*2);
      for(int i=0;i<n;i++){
        final spot=Offset(math.sin(i*step)*(r+5),-math.cos(i*step)*(r+5));
        TableRenderer.draw(canvas,TableModels.puck('coin'),spot,8,pitch:math.pi/2);
      }
      canvas.restore();
    }
    // المؤشر في الأعلى
    final pin = Path()
      ..moveTo(c.dx - 13, c.dy - r - 16)
      ..lineTo(c.dx + 13, c.dy - r - 16)
      ..lineTo(c.dx, c.dy - r + 14)
      ..close();
    canvas.drawPath(pin, Paint()..color = C.cream);
    canvas.drawPath(pin, Paint()..color = C.ink..style = PaintingStyle.stroke..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_WheelPainter o) => o.turns != turns || o.segs != segs || o.useMesh != useMesh;
}
