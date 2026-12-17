// ignore_for_file: avoid_renaming_method_parameters
import 'package:flutter/material.dart';
import '../tabletop/view.dart';
import '../tabletop/models.dart';

/// قطع شطرنج فاخرة مرسومة بالكود (تصميم أصلي بطابع ستونتون): أجسام أسطوانية متدرجة، حواف،
/// لمعة، ظل أرضي، وتفاصيل ذهبية للتاج والصليب والحلقات. البيضاء عاجية والسوداء لامعة داكنة.
/// الإحداثيات على شبكة 0..100 (القطعة تشغل تقريباً x:20..80, y:4..90).
class PieceView extends StatelessWidget {
  final String type; // k q r b n p
  final bool white;
  final bool raised;
  const PieceView({super.key, required this.type, required this.white,this.raised=false});

  @override
  Widget build(BuildContext context) =>
      TweenAnimationBuilder<double>(
        tween: Tween(end: raised ? 1.0 : 0.0),
        duration: MediaQuery.disableAnimationsOf(context)?Duration.zero:const Duration(milliseconds: 190),
        curve: Curves.easeOut,
        builder: (_,t,flat) => TableObject(
          TableModels.chess(type,white),
          yaw: (white ? -.31 : .31)+t*.62,
          pitch:.32-.15*t,zoom:1.015+.065*t,dynamicView:t!=0 && t!=1,flat:flat,
        ),
        child:RepaintBoundary(child: CustomPaint(painter: PiecePainter(type, white), size: Size.infinite)));
}

enum _K { body, trim, line, dot }

class _Part {
  final _K k;
  final String d;
  const _Part(this.k, this.d);
}

// أجزاء القاعدة المشتركة لكل القطع.
const _base = <_Part>[
  _Part(_K.body, 'M20 90 L80 90 L80 85 Q80 82 77 82 L23 82 Q20 82 20 85 Z'),
  _Part(_K.body, 'M25 82 L75 82 L73 76 L27 76 Z'),
  _Part(_K.trim, 'M26 77.4 L74 77.4 L74.6 79.6 L25.4 79.6 Z'),
];

const _defs = <String, List<_Part>>{
  'p': [
    _Part(_K.body, 'M42 40 C40 54 35 66 30 76 L70 76 C65 66 60 54 58 40 Z'),
    _Part(_K.trim, 'M37 38 Q50 33 63 38 L62 43 Q50 48 38 43 Z'),
    _Part(_K.body, 'M39.5 27 C39.5 20 44 16 50 16 C56 16 60.5 20 60.5 27 C60.5 33 56 37 50 37 C44 37 39.5 33 39.5 27 Z'),
  ],
  'r': [
    _Part(_K.body, 'M33 39 L67 39 C66 52 69 64 73 76 L27 76 C31 64 34 52 33 39 Z'),
    _Part(_K.trim, 'M26 34 L74 34 L72.5 40 L27.5 40 Z'),
    _Part(_K.body, 'M25 34 L27 14 L37 14 L37 20 L44 20 L44 14 L56 14 L56 20 L63 20 L63 14 L73 14 L75 34 Z'),
    _Part(_K.line, 'M30 28 L70 28'),
  ],
  'b': [
    _Part(_K.body, 'M43 46 C41 58 35 68 30 76 L70 76 C65 68 59 58 57 46 Z'),
    _Part(_K.trim, 'M36 41 L64 41 L62.5 47 L37.5 47 Z'),
    _Part(_K.body, 'M50 9 C61 17 65 30 57 41 L43 41 C35 30 39 17 50 9 Z'),
    _Part(_K.trim, 'M46.4 7.6 C46.4 5.6 48 4.2 50 4.2 C52 4.2 53.6 5.6 53.6 7.6 C53.6 9.6 52 11 50 11 C48 11 46.4 9.6 46.4 7.6 Z'),
    _Part(_K.line, 'M46 21 L56 31'),
  ],
  'n': [
    _Part(_K.body, 'M29 76 C28 64 33 54 40 47 C34 46 28 43 25 38 C24 34 28 31 31 28 L36 22 L37 13 L43 18 C47 15 53 15 58 19 C68 26 72 42 70 58 C69 66 70 71 72 76 Z'),
    _Part(_K.line, 'M55 21 C62 29 65 41 63 56'),
    _Part(_K.line, 'M52 19 C58 27 60 38 58 50'),
    _Part(_K.line, 'M33 41 C37 43 40 45 41 48'),
    _Part(_K.dot, '39 28 1.9'),
    _Part(_K.dot, '26.6 36 1.2'),
    _Part(_K.trim, 'M32 74 L68 74 L69 77 L31 77 Z'),
  ],
  'q': [
    _Part(_K.body, 'M36 45 L64 45 C62 58 67 68 72 76 L28 76 C33 68 38 58 36 45 Z'),
    _Part(_K.trim, 'M29 40 L71 40 L69.5 46 L30.5 46 Z'),
    _Part(_K.body, 'M30 40 L22 20 L34 30 L38 14 L46 28 L50 10 L54 28 L62 14 L66 30 L78 20 L70 40 Z'),
    _Part(_K.dot, '22 18 3.2'),
    _Part(_K.dot, '38 12 3.2'),
    _Part(_K.dot, '50 8 3.6'),
    _Part(_K.dot, '62 12 3.2'),
    _Part(_K.dot, '78 18 3.2'),
  ],
  'k': [
    _Part(_K.body, 'M37 46 L63 46 C61 58 66 68 71 76 L29 76 C34 68 39 58 37 46 Z'),
    _Part(_K.trim, 'M32 41 L68 41 L66.5 47 L33.5 47 Z'),
    _Part(_K.body, 'M35 41 C33 29 40 23 50 23 C60 23 67 29 65 41 Z'),
    _Part(_K.trim, 'M47 4 L53 4 L53 10 L58.5 10 L58.5 16 L53 16 L53 23 L47 23 L47 16 L41.5 16 L41.5 10 L47 10 Z'),
  ],
};

final Map<String, Path> _cache = {};

/// محلّل مسارات مبسّط (M L C Q Z بإحداثيات مطلقة) — نفس صياغة SVG لتسهيل المعاينة.
Path _parse(String d) {
  final hit = _cache[d];
  if (hit != null) return hit;
  final p = Path();
  final t = RegExp(r'[MLCQZ]|-?\d*\.?\d+').allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  var cmd = 'M';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    final s = t[i];
    if (RegExp(r'^[MLCQZ]$').hasMatch(s)) {
      cmd = s;
      i++;
      if (cmd == 'Z') {
        p.close();
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        p.moveTo(n(), n());
        cmd = 'L';
      case 'L':
        p.lineTo(n(), n());
      case 'C':
        p.cubicTo(n(), n(), n(), n(), n(), n());
      case 'Q':
        p.quadraticBezierTo(n(), n(), n(), n());
      default:
        i++;
    }
  }
  return _cache[d] = p;
}

class PiecePainter extends CustomPainter {
  final String type;
  final bool white;
  PiecePainter(this.type, this.white);

  static const _whiteBody = [Color(0xFFFFFEF8), Color(0xFFF6EBD0), Color(0xFFD9C49B), Color(0xFFA8905F)];
  static const _blackBody = [Color(0xFF6B6B78), Color(0xFF2E2E38), Color(0xFF14141A), Color(0xFF050508)];
  static const _gold = [Color(0xFFFFF0B0), Color(0xFFE8B84A), Color(0xFFA9741C)];

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.shortestSide;
    if (u <= 0) return;
    canvas.save();
    canvas.translate((size.width - u) / 2, (size.height - u) / 2);
    canvas.scale(u / 100);
    // ظل أرضي ناعم
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(52, 89), width: 66, height: 11),
      Paint()..color = Colors.black.withValues(alpha: .4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    final parts = [..._base, ...(_defs[type] ?? _defs['p']!)];
    for (final part in parts) {
      switch (part.k) {
        case _K.body:
          _body(canvas, _parse(part.d));
        case _K.trim:
          _trim(canvas, _parse(part.d));
        case _K.line:
          _line(canvas, _parse(part.d));
        case _K.dot:
          final v = part.d.split(' ').map(double.parse).toList();
          _dot(canvas, Offset(v[0], v[1]), v[2]);
      }
    }
    canvas.restore();
  }

  void _body(Canvas canvas, Path path) {
    final b = path.getBounds();
    final cols = white ? _whiteBody : _blackBody;
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(colors: cols, stops: const [0, .32, .72, 1]).createShader(b),
    );
    canvas.save();
    canvas.clipPath(path);
    // إضاءة رأسية: أعلى أفتح وأسفل أغمق
    canvas.drawRect(
      b,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: white ? .30 : .14), Colors.transparent, Colors.black.withValues(alpha: white ? .16 : .28)],
          stops: const [0, .5, 1],
        ).createShader(b),
    );
    // لمعة طولية على الجانب المضاء
    if (b.height >= 12 && b.width >= 8) {
      canvas.drawOval(
        Rect.fromLTWH(b.left + b.width * .2, b.top + b.height * .1, b.width * .16, b.height * .6),
        Paint()..color = Colors.white.withValues(alpha: white ? .6 : .3)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
      );
    }
    canvas.restore();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9
        ..strokeJoin = StrokeJoin.round
        ..color = white ? const Color(0xFF6A5330).withValues(alpha: .9) : Colors.black.withValues(alpha: .95),
    );
    if (!white) {
      // حافة ضوء رفيعة تفصل السوداء عن الخلفية الداكنة
      canvas.drawPath(
        path.shift(const Offset(-.5, -.5)),
        Paint()..style = PaintingStyle.stroke..strokeWidth = .5..color = const Color(0xFFB9A57A).withValues(alpha: .35),
      );
    }
  }

  void _trim(Canvas canvas, Path path) {
    final b = path.getBounds();
    canvas.drawPath(path, Paint()..shader = LinearGradient(colors: _gold).createShader(b));
    canvas.drawPath(
      path,
      Paint()..style = PaintingStyle.stroke..strokeWidth = .6..color = const Color(0xFF5A3B0E).withValues(alpha: .9),
    );
    canvas.drawRect(
      Rect.fromLTWH(b.left, b.top, b.width, b.height * .35),
      Paint()..color = Colors.white.withValues(alpha: .22),
    );
  }

  void _line(Canvas canvas, Path path) {
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = white ? 1.5 : 1.3
        ..color = white ? const Color(0xFF7A6240).withValues(alpha: .9) : const Color(0xFFE2B04A).withValues(alpha: .85),
    );
  }

  void _dot(Canvas canvas, Offset c, double r) {
    // الأقراص الصغيرة: كرات التاج ذهبية، وعين/منخر الحصان داكنة
    final isEye = type == 'n';
    if (isEye) {
      canvas.drawCircle(c, r, Paint()..color = white ? const Color(0xFF2A1C0E) : const Color(0xFFF1D58A));
      return;
    }
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(c, r, Paint()..shader = const RadialGradient(center: Alignment(-.3, -.4), colors: [Color(0xFFFFF3BF), Color(0xFFE2A93A), Color(0xFF8A5A12)]).createShader(rect));
    canvas.drawCircle(c, r, Paint()..style = PaintingStyle.stroke..strokeWidth = .5..color = const Color(0xFF5A3B0E));
  }

  @override
  bool shouldRepaint(covariant PiecePainter old) => old.type != type || old.white != white;
}
