import 'package:flutter/material.dart';
import 'tabletop/view.dart';
import 'tabletop/models.dart';

import '../core/colors.dart';
import 'widgets.dart';

class DominoBoard extends StatelessWidget {
  final Map board;
  final String me;
  final String? winner;
  final bool busy;
  final int seconds;
  final String Function(String) name;
  final void Function(Map<String, dynamic>) onAction;

  const DominoBoard({super.key, required this.board, required this.me,
    required this.winner, required this.busy, required this.seconds,
    required this.name, required this.onAction});

  Future<void> _play(BuildContext context, String tile, List<String> sides) async {
    final side = sides.length == 1 ? sides.single : await showModalBottomSheet<String>(
      context: context, backgroundColor: C.surface,
      builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.all(16), child: Text('أين تضع الحجر؟', style: kufi(16))),
        ListTile(leading: const Icon(Icons.arrow_back, textDirection: TextDirection.ltr, color: C.amber),
          title: Text('الطرف الأيسر', style: plex(15)), onTap: () => Navigator.pop(ctx, 'left')),
        ListTile(leading: const Icon(Icons.arrow_forward, textDirection: TextDirection.ltr, color: C.amber),
          title: Text('الطرف الأيمن', style: plex(15)), onTap: () => Navigator.pop(ctx, 'right')),
      ])),
    );
    if (side != null && context.mounted) onAction({'type': 'play', 'tile': tile, 'side': side});
  }

  @override
  Widget build(BuildContext context) {
    final chain = (board['chain'] as List).cast<String>();
    final hand = (board['hand'] as List).cast<Map>();
    final turn = board['turnUid'] as String?;
    final players = (board['players'] as List).cast<Map>();
    final status = turn == null
        ? (winner == null ? 'انتهت الجولة بالتعادل' : winner == me ? 'فزت بالجولة' : 'الفائز ${name(winner!)}')
        : turn == me ? 'دورك' : 'دور ${name(turn)}';
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, runSpacing: 6, children: [
        for (final p in players) Chip(
          backgroundColor: p['uid'] == turn ? C.amber : C.surface2,
          label: Text('${name(p['uid'] as String)} · ${p['count']}', style: plex(12, color: p['uid'] == turn ? C.ink : C.cream))),
      ]),
      const SizedBox(height: 12),
      Semantics(liveRegion: true, child: Text(status, style: kufi(19))),
      if (turn != null) Text('بقي $seconds ث · أحجار السحب ${board['stockCount']}', style: plex(13, color: C.muted)),
      if (board['result'] == 'blocked') Text('أُغلق الطرفان. يُحسم الفوز بأقل مجموع نقاط في اليد.', style: plex(13)),
      const SizedBox(height: 14),
      Container(
        constraints: const BoxConstraints(minHeight: 140),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
          color: const Color(0xff164a43), border: Border.all(color: const Color(0xffad9055)),
          image: const DecorationImage(image: AssetImage('assets/domino/bg_game_domino.webp'),
            fit: BoxFit.cover, opacity: 0.12)),
        child: chain.isEmpty ? Text('الطاولة تنتظر الحجر الأول', style: plex(14))
          : Wrap(textDirection: TextDirection.ltr, spacing: 4, runSpacing: 6, children: [
              for (final t in chain) _Tile(t),
            ]),
      ),
      if (hand.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text('أحجارك', style: kufi(16)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final t in hand) _handTile(context, t),
        ]),
      ] else if (!players.any((p) => p['uid'] == me))
        Padding(padding: const EdgeInsets.all(12), child: Text('أنت تشاهد الجولة', style: plex(14))),
      if (board['canDraw'] == true || board['canPass'] == true)
        Padding(padding: const EdgeInsets.only(top: 12), child: FilledButton(
          onPressed: busy ? null : () => onAction({'type': board['canDraw'] == true ? 'draw' : 'pass'}),
          child: Text(board['canDraw'] == true ? 'اسحب حجرًا' : 'مرّر الدور'),
        )),
    ]);
  }

  Widget _handTile(BuildContext context, Map entry) {
    final tile = entry['tile'] as String;
    final sides = (entry['sides'] as List).cast<String>();
    final canPlay = !busy && sides.isNotEmpty;
    return Semantics(button: true, enabled: canPlay, child: InkWell(
      key: ValueKey('domino-hand-$tile'),
      borderRadius: BorderRadius.circular(6),
      onTap: canPlay ? () => _play(context, tile, sides) : null,
      child: SizedBox(height: 48, child: Center(child: Opacity(
        opacity: board['turnUid'] == me && sides.isEmpty ? .55 : 1, child: _Tile(tile)))),
    ));
  }
}

class _Tile extends StatelessWidget {
  final String tile;
  const _Tile(this.tile);
  static const pips = [
    <int>[], [4], [0, 8], [0, 4, 8], [0, 2, 6, 8], [0, 2, 4, 6, 8], [0, 2, 3, 5, 6, 8],
  ];

  @override
  Widget build(BuildContext context) {
    Widget half(String digit) => SizedBox(width: 20, height: 20, child: Stack(children: [
      for (final i in pips[int.parse(digit)]) Align(alignment: Alignment((i % 3) - 1.0, (i ~/ 3) - 1.0),
        child: const DecoratedBox(decoration: BoxDecoration(color: Color(0xff203833), shape: BoxShape.circle),
          child: SizedBox.square(dimension: 4))),
    ]));
    final flat=Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: const Color(0xfffff3d9), borderRadius: BorderRadius.circular(5)),
      child: Row(textDirection: TextDirection.ltr, mainAxisSize: MainAxisSize.min, children: [
        half(tile[0]), Container(width: 1, height: 21, color: const Color(0xffaf9b74), margin: const EdgeInsets.symmetric(horizontal: 4)), half(tile[1]),
      ]),
    );
    return Semantics(label:'حجر ${tile[0]} و${tile[1]}',child:
      SizedBox(width:65,height:39,child:TableObject(TableModels.slab,
        details:TableModels.domino(tile),pitch:.38,flat:flat)));
  }
}
