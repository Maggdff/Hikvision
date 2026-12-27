import 'dart:math' as math;

import 'package:flutter/material.dart';

class OpponentWaitingIcon extends StatefulWidget {
  const OpponentWaitingIcon({super.key, this.size = 144});
  final double size;

  @override
  State<OpponentWaitingIcon> createState() => _OpponentWaitingIconState();
}

class _OpponentWaitingIconState extends State<OpponentWaitingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbit = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 2900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _orbit.stop();
    } else if (!_orbit.isAnimating) {
      _orbit.repeat();
    }
  }

  @override
  void dispose() {
    _orbit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Semantics(
      image: true,
      label: 'بانتظار انضمام الخصم',
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _WaitingOrbit(_orbit),
          child: const Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.person_rounded, size: 31, color: Color(0xfff9d78e)),
                SizedBox(width: 5),
                Icon(Icons.person_add_alt_1_rounded, size: 27, color: Color(0xff83dbc7)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _WaitingOrbit extends CustomPainter {
  _WaitingOrbit(this.motion) : super(repaint: motion);
  final Animation<double> motion;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final phase = motion.value;
    canvas.drawCircle(center, radius * .64, Paint()
      ..shader = const RadialGradient(colors: [Color(0xff324557), Color(0xff172533)])
          .createShader(Rect.fromCircle(center: center, radius: radius * .64)));
    canvas.drawCircle(center, radius * .64, Paint()
      ..style = PaintingStyle.stroke ..strokeWidth = 1.2 ..color = const Color(0xaaecc57f));
    final ring = Rect.fromCircle(center: center, radius: radius * .82);
    canvas.drawOval(ring, Paint()
      ..style = PaintingStyle.stroke ..strokeWidth = 1 ..color = const Color(0x5573d3be));
    canvas.drawCircle(center, radius * (.73 + phase * .22), Paint()
      ..style = PaintingStyle.stroke ..strokeWidth = 2
      ..color = const Color(0xff79edd6).withValues(alpha: .48 * (1 - phase)));
    final angle = phase * math.pi * 2 - math.pi / 2;
    canvas.drawArc(ring, angle - .85, .85, false, Paint()
      ..style = PaintingStyle.stroke ..strokeCap = StrokeCap.round ..strokeWidth = 2.6
      ..color = const Color(0xfff5cc7c));
    final tip = center + Offset(math.cos(angle), math.sin(angle)) * radius * .82;
    canvas.drawCircle(tip, radius * .11, Paint()
      ..color = const Color(0xaa7ffade) ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawCircle(tip, radius * .045, Paint()..color = const Color(0xffeafffa));
  }

  @override
  bool shouldRepaint(covariant _WaitingOrbit oldDelegate) => oldDelegate.motion != motion;
}
