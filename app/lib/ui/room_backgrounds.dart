// ignore_for_file: avoid_renaming_method_parameters
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// خلفيات الغرف المدمجة: تدرّجات + أشكال هندسية مرسومة بالكود (تصاميم أصلية، بلا صور خارجية).
class RoomLook {
  final List<Color> colors;
  final Color accent;
  final int shape; // 0 دوائر، 1 تلال، 2 نجوم، 3 موجات، 4 معيّنات
  const RoomLook(this.colors, this.accent, this.shape);
}

const _looks = <String, RoomLook>{
  'bg_aurora': RoomLook([Color(0xFF0F2B3D), Color(0xFF1F7A8C), Color(0xFF7B5CD6)], Color(0xFF7CF0C9), 3),
  'bg_sunset': RoomLook([Color(0xFFFF8A5B), Color(0xFFE5486F), Color(0xFF5B3A8E)], Color(0xFFFFD28A), 0),
  'bg_ocean': RoomLook([Color(0xFF39B6E8), Color(0xFF1B6CC4), Color(0xFF123A7A)], Color(0xFFBFEBFF), 3),
  'bg_forest': RoomLook([Color(0xFF7FCB7A), Color(0xFF2F8F5B), Color(0xFF14513D)], Color(0xFFE3FFB0), 1),
  'bg_candy': RoomLook([Color(0xFFFFA6D5), Color(0xFFB985F5), Color(0xFF6EA8FF)], Color(0xFFFFFFFF), 0),
  'bg_galaxy': RoomLook([Color(0xFF1B1446), Color(0xFF3B2A8C), Color(0xFF0B0A24)], Color(0xFFFFE9A8), 2),
  'bg_desert': RoomLook([Color(0xFFFFD08A), Color(0xFFE59A4F), Color(0xFFA85A3A)], Color(0xFFFFF1CC), 1),
  'bg_rose': RoomLook([Color(0xFFFFC2D1), Color(0xFFF278A5), Color(0xFFB63C7A)], Color(0xFFFFFFFF), 4),
  'bg_mint': RoomLook([Color(0xFFB9F5DF), Color(0xFF4DD4A8), Color(0xFF1C8E86)], Color(0xFFFFFFFF), 0),
  'bg_night': RoomLook([Color(0xFF232B45), Color(0xFF12162B), Color(0xFF070914)], Color(0xFF8AA4FF), 2),
  'bg_royal': RoomLook([Color(0xFF6A3FD1), Color(0xFF3A2A8F), Color(0xFF1A1450)], Color(0xFFFFD36B), 4),
  'bg_peach': RoomLook([Color(0xFFFFD9B8), Color(0xFFFF9E8A), Color(0xFFE5668A)], Color(0xFFFFFFFF), 1),
};

RoomLook? roomLookFor(String? id) => id == null ? null : _looks[id];
bool isBuiltInTheme(String? id) => id != null && _looks.containsKey(id);

class RoomBackground extends StatelessWidget {
  final String themeId;
  /// 0 = خفيف (بطاقة/معاينة)، 1 = كامل الشاشة.
  final double detail;
  const RoomBackground({super.key, required this.themeId, this.detail = 1});

  @override
  Widget build(BuildContext context) {
    final look = _looks[themeId];
    if (look == null) return const SizedBox.shrink();
    return RepaintBoundary(child: CustomPaint(painter: _BgPainter(look, themeId.hashCode, detail), size: Size.infinite));
  }
}

class _BgPainter extends CustomPainter {
  final RoomLook look;
  final int seed;
  final double detail;
  _BgPainter(this.look, this.seed, this.detail);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: look.colors).createShader(rect),
    );
    final rnd = math.Random(seed);
    final w = size.width, h = size.height;
    final a = look.accent;
    switch (look.shape) {
      case 0: // دوائر ضبابية
        for (var i = 0; i < 7; i++) {
          final r = (0.12 + rnd.nextDouble() * 0.2) * w;
          final c = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
          canvas.drawCircle(c, r, Paint()..color = a.withValues(alpha: .10 + rnd.nextDouble() * .08));
        }
        break;
      case 1: // تلال متراكبة
        for (var i = 0; i < 3; i++) {
          final base = h * (0.6 + i * 0.13);
          final p = Path()..moveTo(0, h);
          p.lineTo(0, base);
          for (var x = 0.0; x <= w; x += w / 24) {
            p.lineTo(x, base - math.sin(x / w * math.pi * (1.5 + i) + i * 2 + rnd.nextDouble() * .2) * h * 0.05);
          }
          p.lineTo(w, h);
          p.close();
          canvas.drawPath(p, Paint()..color = a.withValues(alpha: .10 + i * .06));
        }
        break;
      case 2: // نجوم
        final n = detail >= 1 ? 60 : 18;
        for (var i = 0; i < n; i++) {
          final c = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
          final r = (0.6 + rnd.nextDouble() * 1.8) * (detail >= 1 ? 1 : 0.7);
          canvas.drawCircle(c, r, Paint()..color = a.withValues(alpha: .35 + rnd.nextDouble() * .5));
        }
        break;
      case 3: // موجات
        for (var i = 0; i < 4; i++) {
          final y0 = h * (0.25 + i * 0.2);
          final p = Path()..moveTo(0, y0);
          for (var x = 0.0; x <= w; x += 6) {
            p.lineTo(x, y0 + math.sin(x / w * math.pi * 2 + i * 1.3) * h * 0.035);
          }
          canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.2..color = a.withValues(alpha: .16));
        }
        break;
      default: // معيّنات
        for (var i = 0; i < 9; i++) {
          final c = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
          final r = (0.05 + rnd.nextDouble() * 0.09) * w;
          final p = Path()
            ..moveTo(c.dx, c.dy - r)
            ..lineTo(c.dx + r * .7, c.dy)
            ..lineTo(c.dx, c.dy + r)
            ..lineTo(c.dx - r * .7, c.dy)
            ..close();
          canvas.drawPath(p, Paint()..color = a.withValues(alpha: .12 + rnd.nextDouble() * .1));
        }
    }
    // وهج علوي لطيف
    canvas.drawCircle(
      Offset(w * .8, -h * .05), w * .7,
      Paint()..shader = RadialGradient(colors: [Colors.white.withValues(alpha: .16), Colors.transparent]).createShader(Rect.fromCircle(center: Offset(w * .8, -h * .05), radius: w * .7)),
    );
  }

  @override
  bool shouldRepaint(covariant _BgPainter old) => old.look != look || old.detail != detail;
}
