// ignore_for_file: avoid_renaming_method_parameters
import 'package:flutter/material.dart';

import '../core/colors.dart';
import 'chess/board_art.dart';
import 'chess/pieces.dart';

export 'chess/pieces.dart' show PieceView;

const _promoNames = <String, String>{'q': 'وزير', 'r': 'قلعة', 'b': 'فيل', 'n': 'حصان'};
const _gold = Color(0xFFE2B04A);

/// رقعة شطرنج 8×8 فاخرة. الخادم يرسل الحركات القانونية فقط؛ الرقعة تعرضها وتُبلغ عن الحركة المختارة.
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

class _ChessBoardState extends State<ChessBoard> with SingleTickerProviderStateMixin {
  String? sel;
  late final AnimationController travel=AnimationController(vsync:this,duration:const Duration(milliseconds:340));
  String? movingFrom,movingTo;

  @override
  void dispose(){travel.dispose();super.dispose();}

  Offset _center(String sq,double cell,double border) {
    final col=sq.codeUnitAt(0)-97,rank=int.parse(sq[1])-1;
    return Offset(border+((widget.flipped?7-col:col)+.5)*cell,
      border+((widget.flipped?rank:7-rank)+.5)*cell);
  }

  @override
  void didUpdateWidget(ChessBoard old) {
    super.didUpdateWidget(old);
    if (old.fen != widget.fen) {
      sel=null;
      final from=widget.lastMove?['from'], to=widget.lastMove?['to'];
      travel.stop();
      movingFrom=null;movingTo=null;
      if(from is String && to is String && RegExp(r'^[a-h][1-8]$').hasMatch(from) &&
        RegExp(r'^[a-h][1-8]$').hasMatch(to) && _pieces()[to]!=null &&
        !MediaQuery.disableAnimationsOf(context)) {
        movingFrom=from;movingTo=to;
        travel.forward(from:0).whenCompleteOrCancel((){
          if(mounted && travel.isCompleted)setState((){movingFrom=null;movingTo=null;});
        });
      }
    }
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
    if (!widget.enabled || travel.isAnimating) return;
    final s = sel;
    if (s != null && (widget.legal[s]?.contains(sq) ?? false)) {
      String? promo;
      final p = pcs[s];
      if (p != null && p.toLowerCase() == 'p' && (sq.endsWith('8') || sq.endsWith('1'))) {
        promo = await _askPromo();
        if (!mounted || promo == null || !widget.enabled || sel != s || !(widget.legal[s]?.contains(sq) ?? false)) return;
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
            backgroundColor: const Color(0xFF17120D),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: _gold, width: 2)),
            title: const Text('ترقية البيدق', style: TextStyle(color: Color(0xFFF2C65C), fontSize: 17, fontWeight: FontWeight.w700)),
            content: Wrap(spacing: 10, runSpacing: 10, children: [
              for (final e in _promoNames.entries)
                GestureDetector(
                  onTap: () => Navigator.pop(ctx, e.key),
                  child: Container(
                    width: 72, height: 82,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF4A3A2A), Color(0xFF241A10)]),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _gold.withValues(alpha: .7)),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      SizedBox(width: 48, height: 48, child: PieceView(type: e.key, white: widget.turn == 'w')),
                      Text(e.value, style: const TextStyle(color: C.cream, fontSize: 11.5)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      );

  Widget _cell(String sq, double cell, Map<String, String> pcs, List<String> targets, String? kingSq) {
    final lm = widget.lastMove;
    final p = pcs[sq];
    final isWhite = p != null && p == p.toUpperCase();
    final isTarget = targets.contains(sq);
    final isLast = lm != null && (lm['from'] == sq || lm['to'] == sq);
    final isSel = sq == sel;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _tap(sq, pcs),
      child: SizedBox(
        width: cell,
        height: cell,
        child: Stack(alignment: Alignment.center, children: [
          if (isLast) Positioned.fill(child: Container(color: const Color(0xFFFFC857).withValues(alpha: .30))),
          if (isSel)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFFFC857).withValues(alpha: .38),
                  border: Border.all(color: const Color(0xFFFFE08A), width: 2),
                ),
              ),
            ),
          if (sq == kingSq)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: RadialGradient(colors: [const Color(0xFFFF2D3A).withValues(alpha: .85), const Color(0xFFFF2D3A).withValues(alpha: 0)])),
              ),
            ),
          if (p != null && movingTo!=sq)
            Transform.translate(
              offset: Offset(0, isSel ? -cell * .07 : 0),
              child: SizedBox(width: cell * .94, height: cell * .94, child: PieceView(type: p.toLowerCase(), white: isWhite,raised:isSel)),
            ),
          if (isTarget)
            p == null
                ? Container(
                    width: cell * .3,
                    height: cell * .3,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFFFD36B),
                      border: Border.all(color: const Color(0xFF6A4A12), width: 1.5),
                      boxShadow: [BoxShadow(color: const Color(0xFFFFC857).withValues(alpha: .8), blurRadius: 8)],
                    ),
                  )
                : Container(
                    width: cell * .94,
                    height: cell * .94,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFFD36B), width: 3)),
                  ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pcs = _pieces();
    String? kingSq;
    if (widget.inCheck) {
      final k = widget.turn == 'w' ? 'K' : 'k';
      pcs.forEach((sq, p) {
        if (p == k) kingSq = sq;
      });
    }
    final targets = sel == null ? const <String>[] : (widget.legal[sel] ?? const <String>[]);
    return Directionality(
      textDirection: TextDirection.ltr, // الملفات a→h دائماً من اليسار
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(builder: (context, c) {
          final s = c.maxWidth;
          final f = s * kChessFrame;
          final cell = (s - 2 * f) / 8;
          final moving=pcs[movingTo];
          final board = SizedBox(
            width: s,
            height: s,
            child: Stack(children: [
              RepaintBoundary(child: CustomPaint(size: Size(s, s), painter: ChessBoardArt(widget.flipped))),
              Positioned(
                left: f,
                top: f,
                child: Column(children: [
                  for (var row = 0; row < 8; row++)
                    Row(children: [
                      for (var col = 0; col < 8; col++)
                        _cell(
                          '${String.fromCharCode(97 + (widget.flipped ? 7 - col : col))}${widget.flipped ? row + 1 : 8 - row}',
                          cell,
                          pcs,
                          targets,
                          kingSq,
                        ),
                    ]),
                ]),
              ),
              if(moving!=null && movingFrom!=null && movingTo!=null)
                AnimatedBuilder(animation:travel,
                  child:IgnorePointer(child:Center(child:PieceView(type:moving.toLowerCase(),white:moving==moving.toUpperCase(),raised:true))),
                  builder:(_,child){
                    final t=Curves.easeInOutCubic.transform(travel.value);
                    final pt=Offset.lerp(_center(movingFrom!,cell,f),_center(movingTo!,cell,f),t)!;
                    final height=4*t*(1-t);
                    final s=cell*(.94+.135*height);
                    return Positioned(left:pt.dx-s/2,top:pt.dy-s/2-height*cell*.236,width:s,height:s,child:child!);
                  }),
            ]),
          );
          // إمالة منظورية خفيفة؛ Transform يعكس المصفوفة في اختبار اللمس فتبقى الدقة سليمة.
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.9 / s)
              ..rotateX(-0.16)
              ..scale(0.94, 0.94, 1.0),
            child: board,
          );
        }),
      ),
    );
  }
}
