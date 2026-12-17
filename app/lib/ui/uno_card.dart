// ignore_for_file: avoid_renaming_method_parameters
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'tabletop/view.dart';
import 'tabletop/models.dart';

const unoColors = <String, Color>{
  'R': Color(0xFFE5484D),
  'Y': Color(0xFFE9B949),
  'G': Color(0xFF3FA66B),
  'B': Color(0xFF3E7BE0),
};

/// ورقة UNO مرسومة بالكود (تصميم أصلي): تدرج لوني، بيضاوي مائل في الوسط، أرقام في الزوايا، ورموز خاصة مرسومة.
class UnoCard extends StatelessWidget {
  final String c, v;
  final double w;
  final bool dim;
  const UnoCard({super.key, required this.c, required this.v, this.w = 58, this.dim = false});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: dim ? .5 : 1,
      child: Container(
        width: w, height: w * 1.45,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(w * .16),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: CustomPaint(painter: _CardPainter(c, v)),
      ),
    );
  }
}

class UnoBack extends StatelessWidget {
  final double w;
  final Widget? child;
  const UnoBack({super.key, this.w = 70, this.child});
  @override
  Widget build(BuildContext context) => Container(
        width: w, height: w * 1.45,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(w * .16), boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 3))]),
        child: ValueListenableBuilder<bool>(
          valueListenable:TableGraphics.enabled,
          child:CustomPaint(painter: _BackPainter(), child: Center(child: child)),
          builder:(_,on,face)=>!on?face!:Stack(alignment:Alignment.center,fit:StackFit.expand,children:[
            TableObject(TableModels.deck,pitch:-.32,yaw:-.22,zoom:1.53),
            Transform(alignment:Alignment.center,transform:Matrix4.identity()
              ..setEntry(3,2,-.0013)..translate(-w*.048,-w*.077)..rotateX(.32)..rotateY(.22)..scale(.897,.897,1.0),child:face),
          ])),
      );
}

class _BackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * .16));
    canvas.drawRRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A3A31), Color(0xFF0F1512)]).createShader(Offset.zero & s));
    canvas.drawRRect(r, Paint()..color = const Color(0xFFF4EFE6)..style = PaintingStyle.stroke..strokeWidth = s.width * .04);
    canvas.save();
    canvas.translate(s.width / 2, s.height / 2);
    canvas.rotate(-.42);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: s.width * .78, height: s.height * .56), Paint()..shader = const LinearGradient(colors: [Color(0xFFFFC862), Color(0xFFF4A93B)]).createShader(Rect.fromCenter(center: Offset.zero, width: s.width * .78, height: s.height * .56)));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BackPainter o) => false;
}

class _CardPainter extends CustomPainter {
  final String c, v;
  _CardPainter(this.c, this.v);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final wild = c == 'W';
    final base = wild ? const Color(0xFF1B1B1B) : unoColors[c]!;
    final rr = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(w * .16));
    canvas.drawRRect(rr, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(base, Colors.white, .22)!, base]).createShader(Offset.zero & s));
    canvas.drawRRect(rr.deflate(w * .02), Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = w * .045);

    final ctr = Offset(w / 2, h / 2);
    // البيضاوي المائل
    canvas.save();
    canvas.translate(ctr.dx, ctr.dy);
    canvas.rotate(-.5);
    final oval = Rect.fromCenter(center: Offset.zero, width: w * .86, height: h * .62);
    if (wild) {
      final cols = ['R', 'Y', 'G', 'B'].map((k) => unoColors[k]!).toList();
      for (var i = 0; i < 4; i++) {
        canvas.save();
        canvas.clipPath(Path()..addOval(oval));
        final q = Rect.fromLTWH(i % 2 == 0 ? oval.left : 0, i < 2 ? oval.top : 0, oval.width / 2, oval.height / 2);
        canvas.drawRect(q, Paint()..color = cols[i]);
        canvas.restore();
      }
    } else {
      canvas.drawOval(oval, Paint()..color = Colors.white);
    }
    canvas.restore();

    _symbol(canvas, ctr, w * .26, base, wild);

    // زوايا
    final small = _label(v);
    if (small != null) {
      _text(canvas, small, Offset(w * .13, h * .06), w * .2, Colors.white);
      canvas.save();
      canvas.translate(w * .87, h * .94);
      canvas.rotate(math.pi);
      _text(canvas, small, Offset.zero, w * .2, Colors.white);
      canvas.restore();
    }
    // تظليل لامع
    canvas.drawRRect(rr, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.center, colors: [Colors.white.withValues(alpha: .18), Colors.transparent]).createShader(Offset.zero & s));
  }

  String? _label(String v) {
    switch (v) {
      case 'S': return '∅';
      case 'R': return '⇄';
      case 'D': return '+2';
      case 'F': return '+4';
      case 'W': return 'W';
      default: return v;
    }
  }

  void _text(Canvas canvas, String t, Offset o, double size, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: col, shadows: const [Shadow(color: Colors.black38, blurRadius: 2, offset: Offset(0, 1))])),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, o);
  }

  void _symbol(Canvas canvas, Offset c, double u, Color col, bool wild) {
    final fill = Paint()..color = col;
    final line = Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = u * .42..strokeCap = StrokeCap.round;
    switch (v) {
      case 'S': // منع: دائرة بخط مائل
        canvas.drawCircle(c, u * 1.05, line);
        canvas.drawLine(c + Offset(-u * .75, u * .75), c + Offset(u * .75, -u * .75), line);
        break;
      case 'R': // عكس: سهمان
        for (final sg in [-1.0, 1.0]) {
          final p = Path()
            ..moveTo(c.dx - sg * u * .9, c.dy - sg * u * .38)
            ..lineTo(c.dx + sg * u * .55, c.dy - sg * u * .38);
          canvas.drawPath(p, line..strokeWidth = u * .34);
          final head = Path()
            ..moveTo(c.dx + sg * u * 1.05, c.dy - sg * u * .38)
            ..lineTo(c.dx + sg * u * .45, c.dy - sg * u * .85)
            ..lineTo(c.dx + sg * u * .45, c.dy + sg * u * .09)
            ..close();
          canvas.drawPath(head, fill);
        }
        break;
      case 'D': // +2: بطاقتان صغيرتان
        _mini(canvas, c + Offset(-u * .15, -u * .1), u, col, -.25);
        _mini(canvas, c + Offset(u * .25, u * .12), u, col.withValues(alpha: .75), .2);
        break;
      case 'F': // +4: أربع بطاقات ملونة
        final cs = ['R', 'Y', 'G', 'B'].map((k) => unoColors[k]!).toList();
        final offs = [Offset(-u * .55, -u * .35), Offset(-u * .1, -u * .55), Offset(u * .3, -u * .3), Offset(u * .62, -u * .05)];
        for (var i = 0; i < 4; i++) {
          _mini(canvas, c + offs[i] + Offset(0, u * .35), u * .72, cs[i], -.4 + i * .28);
        }
        break;
      case 'W': // لون حر: لا رمز إضافي (البيضاوي الملون)
        break;
      default:
        _text2(canvas, v, c, u * 2.3, col);
    }
  }

  void _mini(Canvas canvas, Offset c, double u, Color col, double rot) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rot);
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: u * .85, height: u * 1.25), Radius.circular(u * .15));
    canvas.drawRRect(r, Paint()..color = col);
    canvas.drawRRect(r, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = u * .1);
    canvas.restore();
  }

  void _text2(Canvas canvas, String t, Offset c, double size, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: col, height: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_CardPainter o) => o.c != c || o.v != v;
}
