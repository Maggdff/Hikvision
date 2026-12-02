// ignore_for_file: avoid_renaming_method_parameters
import 'package:flutter/material.dart';

import '../core/colors.dart';

const _promoNames = <String, String>{'q': 'وزير', 'r': 'قلعة', 'b': 'فيل', 'n': 'حصان'};

/// رقعة شطرنج 8×8. الخادم يرسل الحركات القانونية فقط؛ الرقعة تعرضها وتُبلغ عن الحركة المختارة.
class ChessBoard extends StatefulWidget {
  final String fen;
  final bool flipped; // اللاعب الأسود يرى رقعته من جهته
  final Map<String, List<String>> legal;
  final Map? lastMove;
  final bool inCheck;
  final String turn; // 'w' | 'b'
  final bool enabled;
  final void Function(String from, String to, String? promotion) onMove;
  const ChessBoard({
    super.key,
    required this.fen,
    required this.flipped,
    required this.legal,
    required this.lastMove,
    required this.inCheck,
    required this.turn,
    required this.enabled,
    required this.onMove,
  });
  @override
  State<ChessBoard> createState() => _ChessBoardState();
}

class _ChessBoardState extends State<ChessBoard> {
  static const light = Color(0xFFE9E0CF);
  static const dark = Color(0xFF5B7266);
  String? sel;

  @override
  void didUpdateWidget(ChessBoard old) {
    super.didUpdateWidget(old);
    if (old.fen != widget.fen) sel = null;
  }

  Map<String, String> _pieces() {
    final m = <String, String>{};
    final rows = widget.fen.split(' ').first.split('/');
    for (var r = 0; r < 8; r++) {
      var f = 0;
      for (final ch in rows[r].split('')) {
        final n = int.tryParse(ch);
        if (n != null) {
          f += n;
        } else {
          m['${String.fromCharCode(97 + f)}${8 - r}'] = ch;
          f++;
        }
      }
    }
    return m;
  }

  Future<void> _tap(String sq, Map<String, String> pcs) async {
    if (!widget.enabled) return;
    final s = sel;
    if (s != null && (widget.legal[s]?.contains(sq) ?? false)) {
      String? promo;
      final p = pcs[s];
      if (p != null && p.toLowerCase() == 'p' && (sq.endsWith('8') || sq.endsWith('1'))) {
        promo = await _askPromo();
        if (promo == null) return;
      }
      setState(() => sel = null);
      widget.onMove(s, sq, promo);
      return;
    }
    setState(() => sel = widget.legal.containsKey(sq) ? sq : null);
  }

  Future<String?> _askPromo() => showDialog<String>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: C.surface,
            title: const Text('ترقية البيدق', style: TextStyle(color: C.cream, fontSize: 16)),
            content: Wrap(spacing: 10, runSpacing: 10, children: [
              for (final e in _promoNames.entries)
                GestureDetector(
                  onTap: () => Navigator.pop(ctx, e.key),
                  child: Container(
                    width: 64, height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(14)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      SizedBox(width: 34, height: 34, child: PieceView(type: e.key, white: widget.turn == 'w')),
                      Text(e.value, style: const TextStyle(color: C.cream, fontSize: 11)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pcs = _pieces();
    final lm = widget.lastMove;
    String? kingSq;
    if (widget.inCheck) {
      final k = widget.turn == 'w' ? 'K' : 'k';
      pcs.forEach((sq, p) { if (p == k) kingSq = sq; });
    }
    final targets = sel == null ? const <String>[] : (widget.legal[sel] ?? const <String>[]);
    return Directionality(
      textDirection: TextDirection.ltr, // الملفات a→h دائماً من اليسار
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(builder: (context, c) {
          final cell = c.maxWidth / 8;
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Column(children: [
              for (var row = 0; row < 8; row++)
                Row(children: [
                  for (var col = 0; col < 8; col++)
                    Builder(builder: (_) {
                      final file = widget.flipped ? 7 - col : col;
                      final rank = widget.flipped ? row + 1 : 8 - row;
                      final sq = '${String.fromCharCode(97 + file)}$rank';
                      final isDark = (file + rank) % 2 == 0;
                      final p = pcs[sq];
                      final isWhite = p != null && p == p.toUpperCase();
                      var bg = isDark ? dark : light;
                      if (lm != null && (lm['from'] == sq || lm['to'] == sq)) {
                        bg = Color.alphaBlend(C.amber.withValues(alpha: .45), bg);
                      }
                      if (sq == sel) bg = Color.alphaBlend(C.amber.withValues(alpha: .75), bg);
                      if (sq == kingSq) bg = Color.alphaBlend(C.red.withValues(alpha: .65), bg);
                      final isTarget = targets.contains(sq);
                      return GestureDetector(
                        onTap: () => _tap(sq, pcs),
                        child: Container(
                          width: cell, height: cell,
                          color: bg,
                          alignment: Alignment.center,
                          child: Stack(alignment: Alignment.center, children: [
                            if (p != null)
                              SizedBox(width: cell * .86, height: cell * .86, child: PieceView(type: p.toLowerCase(), white: isWhite)),
                            if (isTarget)
                              Container(
                                width: p == null ? cell * .28 : cell * .9,
                                height: p == null ? cell * .28 : cell * .9,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: p == null ? C.amber.withValues(alpha: .85) : null,
                                  border: p == null ? null : Border.all(color: C.amber, width: 3),
                                ),
                              ),
                          ]),
                        ),
                      );
                    }),
                ]),
            ]),
          );
        }),
      ),
    );
  }
}

/// قطعة شطرنج مرسومة بالكود (تصميم أصلي): البيضاء عاجية بحدّ داكن، والسوداء داكنة بحدّ فاتح.
class PieceView extends StatelessWidget {
  final String type; // k q r b n p
  final bool white;
  const PieceView({super.key, required this.type, required this.white});
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _PiecePainter(type, white), size: Size.infinite);
}

class _PiecePainter extends CustomPainter {
  final String type;
  final bool white;
  _PiecePainter(this.type, this.white);

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - u) / 2, (size.height - u) / 2);
    canvas.scale(u);
    final fill = Paint()..color = white ? const Color(0xFFFFF8E6) : const Color(0xFF2B2622);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .045
      ..strokeJoin = StrokeJoin.round
      ..color = white ? const Color(0xFF3A2F25) : const Color(0xFFE9DFC8);
    final path = _shape(type);
    // ظل خفيف لفصل القطعة عن المربع
    canvas.drawPath(path.shift(const Offset(.012, .02)), Paint()..color = Colors.black.withValues(alpha: .22));
    canvas.drawPath(path, fill);
    canvas.drawPath(path, edge);
    // لمعة صغيرة تعطي حجماً
    final hi = Paint()..color = (white ? Colors.white : const Color(0xFFE9DFC8)).withValues(alpha: white ? .7 : .22);
    canvas.drawOval(const Rect.fromLTWH(.36, .42, .08, .2), hi);
    canvas.restore();
  }

  Path _base() => Path()
    ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(.2, .8, .6, .1), const Radius.circular(.04)))
    ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(.27, .72, .46, .09), const Radius.circular(.03)));

  Path _shape(String t) {
    final p = _base();
    switch (t) {
      case 'p':
        p.addOval(const Rect.fromLTWH(.38, .16, .24, .24));
        p.addPath(Path()..moveTo(.42, .38)..lineTo(.58, .38)..lineTo(.68, .74)..lineTo(.32, .74)..close(), Offset.zero);
        break;
      case 'r':
        p.addRect(const Rect.fromLTWH(.3, .32, .4, .42));
        p.addRect(const Rect.fromLTWH(.26, .2, .1, .16));
        p.addRect(const Rect.fromLTWH(.45, .2, .1, .16));
        p.addRect(const Rect.fromLTWH(.64, .2, .1, .16));
        p.addRect(const Rect.fromLTWH(.26, .3, .48, .08));
        break;
      case 'n':
        p.addPath(
          Path()
            ..moveTo(.3, .74)
            ..cubicTo(.3, .5, .36, .42, .46, .34)
            ..lineTo(.4, .3)
            ..lineTo(.44, .2)
            ..lineTo(.52, .22)
            ..lineTo(.56, .14)
            ..lineTo(.62, .24)
            ..cubicTo(.74, .3, .76, .5, .72, .74)
            ..close(),
          Offset.zero,
        );
        break;
      case 'b':
        p.addOval(const Rect.fromLTWH(.34, .3, .32, .44));
        p.addOval(const Rect.fromLTWH(.43, .12, .14, .16));
        break;
      case 'q':
        p.addPath(Path()..moveTo(.3, .74)..lineTo(.2, .28)..lineTo(.38, .46)..lineTo(.5, .2)..lineTo(.62, .46)..lineTo(.8, .28)..lineTo(.7, .74)..close(), Offset.zero);
        for (final x in const [.2, .5, .8]) {
          p.addOval(Rect.fromCircle(center: Offset(x, x == .5 ? .17 : .25), radius: .05));
        }
        break;
      default: // k
        p.addPath(Path()..moveTo(.3, .74)..lineTo(.34, .36)..lineTo(.66, .36)..lineTo(.7, .74)..close(), Offset.zero);
        p.addRect(const Rect.fromLTWH(.46, .08, .08, .26));
        p.addRect(const Rect.fromLTWH(.39, .15, .22, .08));
        break;
    }
    return p;
  }

  @override
  bool shouldRepaint(covariant _PiecePainter old) => old.type != type || old.white != white;
}
