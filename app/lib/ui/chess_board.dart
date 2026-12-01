import 'package:flutter/material.dart';

import '../core/colors.dart';

const _glyph = <String, String>{
  'k': '♚︎', 'q': '♛︎', 'r': '♜︎',
  'b': '♝︎', 'n': '♞︎', 'p': '♟︎',
};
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
                      Text(_glyph[e.key]!, style: TextStyle(fontSize: 28, color: widget.turn == 'w' ? C.cream : C.muted)),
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
                        bg = Color.alphaBlend(C.amber.withOpacity(.45), bg);
                      }
                      if (sq == sel) bg = Color.alphaBlend(C.amber.withOpacity(.75), bg);
                      if (sq == kingSq) bg = Color.alphaBlend(C.red.withOpacity(.65), bg);
                      final isTarget = targets.contains(sq);
                      return GestureDetector(
                        onTap: () => _tap(sq, pcs),
                        child: Container(
                          width: cell, height: cell,
                          color: bg,
                          alignment: Alignment.center,
                          child: Stack(alignment: Alignment.center, children: [
                            if (p != null)
                              Text(
                                _glyph[p.toLowerCase()]!,
                                style: TextStyle(
                                  fontSize: cell * .78,
                                  height: 1,
                                  color: isWhite ? const Color(0xFFFFFDF7) : C.ink,
                                  shadows: [
                                    Shadow(color: isWhite ? C.ink : const Color(0xFFFFFDF7), blurRadius: 1.5, offset: const Offset(.6, .6)),
                                    Shadow(color: isWhite ? C.ink : const Color(0xFFFFFDF7), blurRadius: 1.5, offset: const Offset(-.6, -.6)),
                                  ],
                                ),
                              ),
                            if (isTarget)
                              Container(
                                width: p == null ? cell * .28 : cell * .9,
                                height: p == null ? cell * .28 : cell * .9,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: p == null ? C.amber.withOpacity(.85) : null,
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
