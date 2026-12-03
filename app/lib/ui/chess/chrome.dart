// ignore_for_file: avoid_renaming_method_parameters
import 'package:flutter/material.dart';

import '../../core/profiles.dart';
import '../widgets.dart';

const _goldCols = [Color(0xFFFFF0B0), Color(0xFFE8B84A), Color(0xFFA9741C)];

/// فرق المادة من الـFEN: (أبيض − أسود) بقيم القطع المعتادة. يُعرض على الدرع كأفضلية.
int materialDiff(String fen) {
  const v = {'p': 1, 'n': 3, 'b': 3, 'r': 5, 'q': 9};
  var d = 0;
  for (final ch in fen.split(' ').first.split('')) {
    final x = v[ch.toLowerCase()];
    if (x == null) continue;
    d += ch == ch.toUpperCase() ? x : -x;
  }
  return d;
}

String clockText(int seconds) {
  final m = seconds ~/ 60, s = seconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

class ChessSide {
  final String uid;
  final String name;
  final bool white;
  final String clock; // «09:45» أو «--:--»
  final bool active;
  final int shield;
  const ChessSide({required this.uid, required this.name, required this.white, required this.clock, required this.active, required this.shield});
}

/// الشريط العلوي: لاعبان بصورتين بإطار ذهبي وتاج، ساعة، ودرع ملوّن بالأفضلية، وتاج كبير بينهما.
class ChessHeader extends StatelessWidget {
  final ChessSide left, right;
  const ChessHeader({super.key, required this.left, required this.right});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: SizedBox(
          height: 78,
          child: Row(children: [
            Expanded(child: _plate(left, mirrored: false, tint: const Color(0xFF2F63D8))),
            SizedBox(width: 64, child: CustomPaint(painter: CrownPainter(big: true))),
            Expanded(child: _plate(right, mirrored: true, tint: const Color(0xFFD8323B))),
          ]),
        ),
      ),
    );
  }

  Widget _plate(ChessSide s, {required bool mirrored, required Color tint}) {
    final avatar = SizedBox(
      width: 60,
      height: 66,
      child: Stack(alignment: Alignment.bottomCenter, children: [
        Container(
          width: 52,
          height: 52,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: _goldCols),
            boxShadow: s.active ? [BoxShadow(color: const Color(0xFFFFC857).withValues(alpha: .8), blurRadius: 14)] : null,
          ),
          child: ClipOval(child: Avatar(name: Profiles.peek(s.uid)?.name ?? '', key2: s.uid, size: 46)),
        ),
        Positioned(top: 0, child: SizedBox(width: 30, height: 18, child: CustomPaint(painter: CrownPainter()))),
      ]),
    );
    final info = Expanded(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: mirrored ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(12.5, w: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 3),
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFFF2C65C)),
          const SizedBox(width: 3),
          Text(s.clock, style: plex(12.5, w: FontWeight.w700, color: s.active ? const Color(0xFFFFE08A) : Colors.white70)),
        ]),
      ]),
    );
    final shield = SizedBox(
      width: 34,
      height: 40,
      child: Stack(alignment: Alignment.center, children: [
        CustomPaint(size: const Size(34, 40), painter: _ShieldPainter(tint)),
        Padding(padding: const EdgeInsets.only(bottom: 3), child: Text('${s.shield}', style: kufi(15, w: FontWeight.w800, color: Colors.white))),
      ]),
    );
    final children = mirrored ? [shield, const SizedBox(width: 6), info, const SizedBox(width: 6), avatar] : [avatar, const SizedBox(width: 6), info, const SizedBox(width: 6), shield];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: mirrored ? Alignment.centerRight : Alignment.centerLeft,
          end: mirrored ? Alignment.centerLeft : Alignment.centerRight,
          colors: [tint.withValues(alpha: .55), Colors.black.withValues(alpha: .3)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: s.active ? const Color(0xFFFFC857) : const Color(0xFFE2B04A).withValues(alpha: .45), width: s.active ? 1.8 : 1),
      ),
      child: Row(children: children),
    );
  }
}

class _ShieldPainter extends CustomPainter {
  final Color tint;
  _ShieldPainter(this.tint);
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Path()
      ..moveTo(w * .5, 0)
      ..quadraticBezierTo(w * .8, h * .1, w, h * .1)
      ..lineTo(w, h * .55)
      ..quadraticBezierTo(w * .95, h * .85, w * .5, h)
      ..quadraticBezierTo(w * .05, h * .85, 0, h * .55)
      ..lineTo(0, h * .1)
      ..quadraticBezierTo(w * .2, h * .1, w * .5, 0)
      ..close();
    final r = Offset.zero & size;
    canvas.drawPath(p, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(tint, Colors.white, .25)!, tint, Color.lerp(tint, Colors.black, .45)!]).createShader(r));
    canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..shader = const LinearGradient(colors: _goldCols).createShader(r));
  }

  @override
  bool shouldRepaint(covariant _ShieldPainter old) => old.tint != tint;
}

/// تاج ذهبي بخمس رؤوس وجواهر.
class CrownPainter extends CustomPainter {
  final bool big;
  CrownPainter({this.big = false});
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final base = big ? h * .64 : h * .9;
    final top = big ? h * .08 : 0.0;
    final path = Path()
      ..moveTo(w * .08, base)
      ..lineTo(w * .0, top + h * .22)
      ..lineTo(w * .26, top + h * .45)
      ..lineTo(w * .36, top + h * .1)
      ..lineTo(w * .5, top + h * .42)
      ..lineTo(w * .64, top + h * .1)
      ..lineTo(w * .74, top + h * .45)
      ..lineTo(w * 1.0, top + h * .22)
      ..lineTo(w * .92, base)
      ..close();
    final r = path.getBounds();
    if (big) {
      canvas.drawPath(path, Paint()..color = const Color(0xFFFFC857).withValues(alpha: .35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    }
    canvas.drawPath(path, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _goldCols).createShader(r));
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = big ? 1.6 : 1..color = const Color(0xFF5A3B0E));
    for (final c in [Offset(w * .0, top + h * .2), Offset(w * .36, top + h * .08), Offset(w * .64, top + h * .08), Offset(w * 1.0, top + h * .2)]) {
      canvas.drawCircle(c, big ? 3.4 : 2, Paint()..color = const Color(0xFFFFF0B0));
    }
    // جواهر
    final gem = Paint()..shader = const RadialGradient(center: Alignment(-.3, -.4), colors: [Colors.white, Color(0xFF8E6BE0), Color(0xFF3B1F7A)]).createShader(Rect.fromCircle(center: Offset(w * .5, base - h * .12), radius: big ? 6 : 3));
    canvas.drawCircle(Offset(w * .5, base - (big ? h * .12 : h * .25)), big ? 6 : 3, gem);
    if (big) {
      final band = Path()
        ..moveTo(w * .08, base)
        ..lineTo(w * .92, base)
        ..lineTo(w * .88, base + h * .22)
        ..lineTo(w * .12, base + h * .22)
        ..close();
      canvas.drawPath(band, Paint()..shader = const LinearGradient(colors: _goldCols).createShader(band.getBounds()));
      canvas.drawPath(band, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = const Color(0xFF5A3B0E));
      for (var i = 0; i < 4; i++) {
        canvas.drawCircle(Offset(w * (.26 + i * .16), base + h * .11), 2.2, Paint()..color = i.isEven ? const Color(0xFFD8323B) : const Color(0xFF2F63D8));
      }
    }
  }

  @override
  bool shouldRepaint(covariant CrownPainter old) => old.big != big;
}

/// زر ذهبي داكن بشكل حبة، بأيقونة ونص.
class GoldButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool highlight;
  const GoldButton({super.key, required this.icon, required this.label, required this.onTap, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: highlight ? const [Color(0xFF6A4A12), Color(0xFF2A1C06)] : const [Color(0xFF3A3340), Color(0xFF0F0D12)],
            ),
            border: Border.all(color: const Color(0xFFE2B04A), width: 2),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .5), blurRadius: 8, offset: const Offset(0, 3)), if (highlight) BoxShadow(color: const Color(0xFFFFC857).withValues(alpha: .5), blurRadius: 12)],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: const Color(0xFFF2C65C), size: 24),
            const SizedBox(width: 8),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(14, w: FontWeight.w700, color: Colors.white))),
          ]),
        ),
      ),
    );
  }
}
