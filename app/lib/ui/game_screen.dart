import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import 'cat_board.dart';
import 'chess_board.dart';
import 'wheel_board.dart';
import 'widgets.dart';

const _cardColors = <String, Color>{
  'R': Color(0xFFE5484D),
  'Y': Color(0xFFE9B949),
  'G': Color(0xFF3FA66B),
  'B': Color(0xFF3E7BE0),
};
const _colorNames = <String, String>{'R': 'أحمر', 'Y': 'أصفر', 'G': 'أخضر', 'B': 'أزرق'};

/// لعبة UNO داخل الغرفة. الخادم هو الحَكَم: التطبيق يعرض الحالة ويرسل الحركات فقط.
class GameScreen extends StatefulWidget {
  final String roomId;
  const GameScreen({super.key, required this.roomId});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final me = FirebaseAuth.instance.currentUser!.uid;
  String? gameId;
  Map? game;
  DateTime? receivedAt;
  String? error;
  bool loading = true, busy = false;
  Timer? poll, tick;

  @override
  void initState() {
    super.initState();
    _poll();
    poll = Timer.periodic(const Duration(milliseconds: 1500), (_) => _poll());
    tick = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    poll?.cancel();
    tick?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    try {
      if (gameId == null) {
        final r = await Api.i.get('/rooms/${widget.roomId}/game') as Map;
        final g = r['game'] as Map?;
        if (g != null) gameId = g['id'] as String;
      }
      if (gameId != null) {
        final g = await Api.i.get('/games/$gameId') as Map;
        _set(g);
        if (g['status'] == 'cancelled') gameId = null;
      }
      if (mounted) setState(() { loading = false; error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { loading = false; if (game == null) error = e.message; });
    }
  }

  void _set(Map g) {
    game = g['status'] == 'cancelled' ? null : g;
    receivedAt = DateTime.now();
    final board = g['board'] as Map?;
    final ids = <String>{
      ...((g['lobbyPlayers'] as List?) ?? const []).cast<String>(),
      if (board != null && board['players'] is List) ...((board['players'] as List).map((p) => (p as Map)['uid'] as String)),
      if (board != null && board['white'] is String) ...[board['white'] as String, board['black'] as String],
    };
    for (final id in ids) {
      if (Profiles.peek(id) == null) Profiles.get(id).then((_) { if (mounted) setState(() {}); });
    }
  }

  Future<void> _do(Future<dynamic> Function() f) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final r = await f();
      if (r is Map && r['board'] != null) _set(r);
      await _poll();
    } on ApiException catch (e) {
      if (mounted) toast(context, _msg(e));
    }
    if (mounted) setState(() => busy = false);
  }

  String _msg(ApiException e) {
    switch (e.code) {
      case 'game_active': return 'توجد لعبة نشطة في الغرفة بالفعل';
      case 'not_your_turn': return 'ليس دورك';
      case 'card_not_playable': return 'لا يمكن لعب هذه الورقة الآن';
      case 'only_drawn_card': return 'يمكنك لعب الورقة التي سحبتها فقط، أو التمرير';
      case 'already_drew': return 'سحبت بالفعل في هذا الدور';
      case 'draw_first': return 'اسحب ورقة أولاً';
      case 'not_enough_players': return 'عدد اللاعبين غير كافٍ';
      case 'no_points': return 'نفدت نقاطك';
      case 'game_full': return 'اللعبة ممتلئة';
      case 'illegal_move': case 'invalid_move': return 'حركة غير قانونية';
      case 'no_draw_offer': return 'لا يوجد عرض تعادل';
      case 'game_started': return 'بدأت اللعبة بالفعل';
      case 'host_only': return 'البدء للمضيف فقط';
      case 'host_or_staff_only': return 'الإلغاء لمنشئ اللعبة أو مشرف الغرفة';
      case 'game_not_playing': return 'انتهت اللعبة';
      default: return e.message;
    }
  }

  String _name(String uid) => uid == me ? 'أنت' : (Profiles.peek(uid)?.name ?? '...');

  Future<String?> _pickColor() => showDialog<String>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: C.surface,
            title: Text('اختر اللون', style: kufi(17)),
            content: Wrap(spacing: 12, runSpacing: 12, children: [
              for (final e in _cardColors.entries)
                GestureDetector(
                  onTap: () => Navigator.pop(ctx, e.key),
                  child: Container(
                    width: 64, height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: e.value, borderRadius: BorderRadius.circular(16)),
                    child: Text(_colorNames[e.key]!, style: plex(12.5, w: FontWeight.w600, color: e.key == 'Y' ? const Color(0xFF2A1A00) : Colors.white)),
                  ),
                ),
            ]),
          ),
        ),
      );

  Future<void> _playCard(int i, Map card) async {
    String? color;
    if (card['c'] == 'W') {
      color = await _pickColor();
      if (color == null) return;
    }
    await _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'play', 'card': i, if (color != null) 'color': color}));
  }

  // ---------- عناصر العرض ----------

  Widget _card(Map c, {double w = 58, bool dim = false, bool lifted = false}) {
    final col = c['c'] as String;
    final v = c['v'] as String;
    final base = col == 'W' ? const Color(0xFF1B1B1B) : _cardColors[col]!;
    final fg = col == 'Y' ? const Color(0xFF2A1A00) : Colors.white;
    Widget face;
    if (v == 'S') {
      face = Icon(Icons.block, color: fg, size: w * .5);
    } else if (v == 'R') {
      face = Icon(Icons.swap_horiz, color: fg, size: w * .55);
    } else if (v == 'D') {
      face = Text('+2', style: plex(w * .36, w: FontWeight.w700, color: fg));
    } else if (v == 'F') {
      face = Text('+4', style: plex(w * .36, w: FontWeight.w700, color: fg));
    } else if (v == 'W') {
      face = SizedBox(
        width: w * .5, height: w * .5,
        child: GridView.count(
          crossAxisCount: 2, physics: const NeverScrollableScrollPhysics(),
          children: [for (final k in ['R', 'Y', 'G', 'B']) Container(color: _cardColors[k])],
        ),
      );
    } else {
      face = Text(v, style: plex(w * .5, w: FontWeight.w700, color: fg));
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: w, height: w * 1.45,
      margin: EdgeInsets.only(bottom: lifted ? 12 : 0),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: dim ? base.withOpacity(.4) : base,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withOpacity(dim ? .25 : .9), width: 2),
      ),
      child: face,
    );
  }

  Widget _btn(String label, VoidCallback? onTap, {bool filled = true, Color? color}) => GestureDetector(
        onTap: busy ? null : onTap,
        child: Opacity(
          opacity: onTap == null ? .45 : 1,
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: filled ? (color ?? C.amber) : C.surface2,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(label, style: plex(14.5, w: FontWeight.w600, color: filled ? C.onAmber : C.cream)),
          ),
        ),
      );

  Widget _lobby(Map g) {
    final players = (g['lobbyPlayers'] as List).cast<String>();
    final host = g['hostUid'] as String;
    final joined = players.contains(me);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('بانتظار اللاعبين', style: kufi(18)),
        const SizedBox(height: 4),
        Text(g['min'] == g['max'] ? 'لاعبان' : g['min'] == 1 ? 'لاعب واحد أو أكثر (حتى ${g['max']})' : 'من ${g['min']} إلى ${g['max']} لاعبين', style: plex(12.5, color: C.muted)),
        const SizedBox(height: 16),
        for (final p in players)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(children: [
              Avatar(name: Profiles.peek(p)?.name ?? '', key2: p, size: 40),
              const SizedBox(width: 12),
              Expanded(child: Text(_name(p), style: plex(14.5, w: FontWeight.w500))),
              if (p == host) Text('المضيف', style: plex(11.5, color: C.amber)),
            ]),
          ),
        const Spacer(),
        Row(children: [
          if (!joined) Expanded(child: _btn('انضمام', () => _do(() => Api.i.post('/games/$gameId/join')))),
          if (joined && host != me) Expanded(child: _btn('مغادرة', () => _do(() => Api.i.post('/games/$gameId/leave')), filled: false)),
          if (host == me) ...[
            Expanded(child: _btn('ابدأ اللعبة', players.length >= (g['min'] as int) ? () => _do(() => Api.i.post('/games/$gameId/start')) : null)),
            const SizedBox(width: 10),
            _btn('إلغاء', () => _do(() => Api.i.post('/games/$gameId/cancel')), filled: false),
          ],
        ]),
      ]),
    );
  }

  int _secondsLeft(Map g) {
    final dl = g['deadlineMs'];
    final st = g['serverTimeMs'];
    final at = receivedAt;
    if (dl == null || st == null || at == null) return 0;
    final nowServer = (st as num).toInt() + DateTime.now().difference(at).inMilliseconds;
    final left = ((dl as num).toInt() - nowServer) / 1000;
    return left < 0 ? 0 : left.ceil();
  }

  String _lastText(Map? last) {
    if (last == null) return '';
    final who = _name(last['uid'] as String);
    switch (last['kind']) {
      case 'play': return '$who لعب';
      case 'draw': return '$who سحب ورقة';
      case 'pass': return '$who مرّر';
      case 'auto': return '$who تأخر فسُحبت له ورقة';
      default: return '';
    }
  }

  Widget _chess(Map g) {
    final b = g['board'] as Map;
    final white = b['white'] as String, black = b['black'] as String;
    final you = b['you'] as String?;
    final over = b['over'] as Map?;
    final turnUid = b['turnUid'] as String?;
    final myTurn = turnUid == me;
    final legal = <String, List<String>>{
      for (final e in (b['legal'] as Map).entries) e.key as String: (e.value as List).cast<String>(),
    };
    final flipped = you == 'b';
    final top = flipped ? white : black, bottom = flipped ? black : white;
    final offer = b['drawOfferBy'] as String?;
    Widget side(String uid, bool isTop) => Padding(
          padding: EdgeInsets.fromLTRB(16, isTop ? 4 : 10, 16, isTop ? 10 : 4),
          child: Row(children: [
            Avatar(name: Profiles.peek(uid)?.name ?? '', key2: uid, size: 36),
            const SizedBox(width: 10),
            Expanded(child: Text(_name(uid), style: plex(14, w: FontWeight.w500))),
            Text(uid == white ? 'الأبيض' : 'الأسود', style: plex(11.5, color: C.muted)),
            if (turnUid == uid) ...[
              const SizedBox(width: 10),
              Text('${_secondsLeft(g)}ث', style: plex(12.5, w: FontWeight.w600, color: C.amber)),
            ],
          ]),
        );
    String status() {
      if (over != null) {
        final w = over['winner'] as String?;
        final why = const {
          'checkmate': 'كش مات', 'stalemate': 'تعادل (لا حركات)', 'draw': 'تعادل', 'resign': 'استسلام',
          'timeout': 'انتهى الوقت', 'agreement': 'تعادل بالاتفاق',
        }[over['reason']] ?? '';
        return w == null ? why : '$why — الفائز: ${_name(w)}';
      }
      if (b['inCheck'] == true) return myTurn ? 'كش! دورك' : 'كش على ${_name(turnUid ?? '')}';
      return myTurn ? 'دورك' : (you == null ? 'دور ${_name(turnUid ?? '')}' : 'بانتظار الخصم');
    }
    return Column(children: [
      side(top, true),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: ChessBoard(
          fen: b['fen'] as String,
          flipped: flipped,
          legal: legal,
          lastMove: b['lastMove'] as Map?,
          inCheck: b['inCheck'] == true,
          turn: b['turn'] as String,
          enabled: myTurn && over == null && !busy,
          onMove: (f, t, p) => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'move', 'from': f, 'to': t, if (p != null) 'promotion': p})),
        ),
      ),
      side(bottom, false),
      Text(status(), style: plex(14, w: FontWeight.w600, color: over != null ? C.amber : C.cream)),
      const SizedBox(height: 12),
      if (you != null && over == null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Expanded(child: _btn('استسلام', () => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'resign'})), filled: false)),
            const SizedBox(width: 10),
            Expanded(
              child: offer != null && offer != me
                  ? _btn('قبول التعادل', () => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'acceptDraw'})))
                  : _btn(offer == me ? 'تم عرض التعادل' : 'عرض تعادل', offer == me ? null : () => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'offerDraw'})), filled: false),
            ),
          ]),
        ),
      if (over != null && g['hostUid'] == me)
        Padding(padding: const EdgeInsets.only(top: 4), child: _btn('لعبة جديدة', () => _do(() async {
              final r = await Api.i.post('/rooms/${widget.roomId}/games', body: {'kind': 'chess'}) as Map;
              gameId = r['id'] as String;
            }))),
    ]);
  }

  Widget _wheel(Map g) {
    final b = g['board'] as Map;
    final players = (b['players'] as List).cast<Map>();
    final turn = b['turnUid'] as String?;
    final over = b['over'] == true;
    final winner = b['winnerUid'] as String?;
    final last = b['last'] as Map?;
    String lastText() {
      if (last == null) return 'ابدأ — اللاعب صاحب الدور يلفّ العجلة';
      final gained = (last['gained'] as num).toInt();
      return '${_name(last['uid'] as String)}: ${gained >= 0 ? '+$gained' : '$gained'} نقطة';
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      Center(child: Text(over ? 'انتهت اللعبة' : 'الجولة ${b['round']} من ${b['rounds']}', style: plex(13, color: C.muted))),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: WheelBoard(
          segments: (b['segments'] as List).cast<Map>(),
          last: last,
          canSpin: turn == me && !over && !busy,
          onSpin: () => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'spin'})),
        ),
      ),
      const SizedBox(height: 12),
      Center(child: Text(lastText(), style: plex(14, w: FontWeight.w600, color: C.amber))),
      const SizedBox(height: 4),
      Center(child: Text(over ? (winner == null ? 'تعادل!' : 'الفائز: ${_name(winner)}') : (turn == me ? 'دورك — ${_secondsLeft(g)}ث' : 'دور ${_name(turn ?? '')} — ${_secondsLeft(g)}ث'), style: plex(13, color: C.cream))),
      const SizedBox(height: 14),
      for (final p in players)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p['uid'] == turn ? C.amber : C.line, width: p['uid'] == turn ? 2 : 1),
          ),
          child: Row(children: [
            Avatar(name: Profiles.peek(p['uid'] as String)?.name ?? '', key2: p['uid'] as String, size: 34),
            const SizedBox(width: 10),
            Expanded(child: Text(_name(p['uid'] as String), style: plex(14, w: FontWeight.w500))),
            Text('${p['score']}', style: kufi(18, color: C.amber)),
          ]),
        ),
      if (over && g['hostUid'] == me)
        Padding(padding: const EdgeInsets.only(top: 8), child: _btn('لعبة جديدة', () => _do(() async {
              final r = await Api.i.post('/rooms/${widget.roomId}/games', body: {'kind': 'wheel'}) as Map;
              gameId = r['id'] as String;
            }))),
    ]);
  }

  int catChip = 10;

  Widget _cat(Map g) {
    final b = g['board'] as Map;
    final players = (b['players'] as List).cast<Map>();
    final over = b['over'] == true;
    final winner = b['winnerUid'] as String?;
    final last = b['last'] as Map?;
    final items = (b['items'] as List).cast<Map>();
    final chips = (b['chips'] as List).cast<int>();
    final myBets = ((b['myBets'] as List?) ?? const []).cast<int>();
    final mine = players.where((p) => p['uid'] == me);
    final score = mine.isEmpty ? 0 : (mine.first['score'] as num).toInt();
    final ready = mine.isNotEmpty && mine.first['ready'] == true;
    final spent = myBets.fold<int>(0, (a, x) => a + x);
    final myDelta = last == null ? 0 : (((last['deltas'] as Map)[me]) as num?)?.toInt() ?? 0;
    return ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 24), children: [
      CatBoard(
        items: items,
        chips: chips,
        last: last,
        history: ((b['history'] as List?) ?? const []).cast<int>(),
        myBets: myBets,
        chip: catChip,
        canBet: !over && !busy && mine.isNotEmpty,
        ready: ready,
        secondsLeft: _secondsLeft(g),
        score: score - spent,
        round: (b['round'] as num).toInt(),
        rounds: (b['rounds'] as num).toInt(),
        myDelta: myDelta,
        onChip: (v) => setState(() => catChip = v),
        onBet: (i) => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'bet', 'item': i, 'amount': catChip})),
        onReady: () => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'ready'})),
        onClear: () => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'clear'})),
      ),
      const SizedBox(height: 14),
      if (over) Center(child: Text(winner == null ? 'انتهت اللعبة — تعادل!' : 'انتهت اللعبة — الفائز: ${_name(winner)}', style: plex(15, w: FontWeight.w700, color: C.amber))),
      const SizedBox(height: 10),
      for (final p in players)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
          child: Row(children: [
            Avatar(name: Profiles.peek(p['uid'] as String)?.name ?? '', key2: p['uid'] as String, size: 34),
            const SizedBox(width: 10),
            Expanded(child: Text(_name(p['uid'] as String), style: plex(14, w: FontWeight.w500))),
            if (!over && p['ready'] == true) Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: Text('جاهز', style: plex(11.5, color: C.amber))),
            Text('${p['score']}', style: kufi(18, color: C.amber)),
          ]),
        ),
      if (over && g['hostUid'] == me)
        Padding(padding: const EdgeInsets.only(top: 8), child: _btn('لعبة جديدة', () => _do(() async {
              final r = await Api.i.post('/rooms/${widget.roomId}/games', body: {'kind': 'cat'}) as Map;
              gameId = r['id'] as String;
            }))),
    ]);
  }

  Widget _board(Map g) {
    if (g['kind'] == 'cat') return _cat(g);
    if (g['kind'] == 'chess') return _chess(g);
    if (g['kind'] == 'wheel') return _wheel(g);
    final b = g['board'] as Map;
    final players = (b['players'] as List).cast<Map>();
    final turn = b['turnUid'] as String?;
    final winner = b['winnerUid'] as String?;
    final you = b['you'] as Map?;
    final hand = you == null ? const <Map>[] : (you['hand'] as List).cast<Map>();
    final playable = you == null ? const <bool>[] : (you['playable'] as List).cast<bool>();
    final myTurn = turn == me;
    final drawn = you != null && you['drawn'] == true;
    final color = b['color'] as String;
    return Column(children: [
      SizedBox(
        height: 84,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: [
            for (final p in players)
              Container(
                width: 78,
                margin: const EdgeInsetsDirectional.only(end: 8),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p['uid'] == turn ? C.amber : C.line, width: p['uid'] == turn ? 2 : 1),
                ),
                child: Column(children: [
                  Text(_name(p['uid'] as String), maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(12, w: FontWeight.w500)),
                  const SizedBox(height: 6),
                  Text('${p['cards']} ورقة', style: plex(11.5, color: (p['cards'] as int) == 1 ? C.amber : C.muted)),
                ]),
              ),
          ],
        ),
      ),
      Expanded(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (winner != null) ...[
            Text(winner == me ? 'فزت!' : 'فاز ${_name(winner)}', style: kufi(26, color: C.amber)),
            const SizedBox(height: 14),
            _btn('لعبة جديدة', () => _do(() async {
                  final r = await Api.i.post('/rooms/${widget.roomId}/games', body: {'kind': 'uno'}) as Map;
                  gameId = r['id'] as String;
                })),
            const SizedBox(height: 18),
          ],
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            GestureDetector(
              onTap: myTurn && !drawn && winner == null ? () => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'draw'})) : null,
              child: Column(children: [
                Container(
                  width: 70, height: 101,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(10), border: Border.all(color: C.line, width: 2)),
                  child: Text('${b['deckCount']}', style: plex(16, color: C.muted)),
                ),
                const SizedBox(height: 6),
                Text('سحب', style: plex(12, color: myTurn && !drawn ? C.amber : C.muted)),
              ]),
            ),
            const SizedBox(width: 28),
            Column(children: [
              _card(b['top'] as Map, w: 70),
              const SizedBox(height: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 11, height: 11, decoration: BoxDecoration(color: _cardColors[color], shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(_colorNames[color]!, style: plex(12, color: C.muted)),
              ]),
            ]),
          ]),
          const SizedBox(height: 18),
          Text(
            winner != null ? '' : (myTurn ? 'دورك  ·  ${_secondsLeft(g)}' : 'دور ${_name(turn ?? '')}  ·  ${_secondsLeft(g)}'),
            style: plex(14, w: FontWeight.w600, color: myTurn ? C.amber : C.cream),
          ),
          const SizedBox(height: 4),
          Text(_lastText(b['last'] as Map?), style: plex(12, color: C.muted)),
        ]),
      ),
      if (drawn && winner == null)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: _btn('تمرير', () => _do(() => Api.i.post('/games/$gameId/action', body: {'type': 'pass'})), filled: false)),
      if (you != null)
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            itemCount: hand.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, i) {
              final ok = myTurn && winner == null && playable[i] && (!drawn || i == hand.length - 1);
              return GestureDetector(
                onTap: ok ? () => _playCard(i, hand[i]) : null,
                child: _card(hand[i], dim: !ok, lifted: ok),
              );
            },
          ),
        )
      else
        Padding(padding: const EdgeInsets.all(16), child: Text('أنت تشاهد اللعبة', style: plex(13, color: C.muted))),
      SizedBox(height: MediaQuery.of(context).padding.bottom + 6),
    ]);
  }

  Widget _empty() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('لا توجد لعبة نشطة في الغرفة', style: plex(14, color: C.muted)),
          const SizedBox(height: 16),
          for (final k in const [['uno', 'ابدأ UNO'], ['chess', 'ابدأ الشطرنج'], ['wheel', 'ابدأ عجلة الحظ'], ['cat', 'ابدأ القط الجشع']])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _btn(k[1], () => _do(() async {
                    final r = await Api.i.post('/rooms/${widget.roomId}/games', body: {'kind': k[0]}) as Map;
                    gameId = r['id'] as String;
                  })),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final g = game;
    final host = g?['hostUid'] == me;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: C.ink,
        appBar: AppBar(
          backgroundColor: C.ink,
          elevation: 0,
          iconTheme: const IconThemeData(color: C.cream),
          title: Text(g?['kind'] == 'chess' ? 'الشطرنج' : g?['kind'] == 'wheel' ? 'عجلة الحظ' : g?['kind'] == 'cat' ? 'القط الجشع' : (g?['kind'] == 'uno' ? 'UNO' : 'الألعاب'), style: kufi(18)),
          actions: [
            if (g != null && g['status'] == 'playing' && host)
              TextButton(onPressed: () => _do(() => Api.i.post('/games/$gameId/cancel')), child: Text('إنهاء اللعبة', style: plex(13, color: C.red))),
          ],
        ),
        body: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: () { setState(() { loading = true; error = null; }); _poll(); })
                : g == null
                    ? _empty()
                    : g['status'] == 'lobby'
                        ? _lobby(g)
                        : _board(g),
      ),
    );
  }
}
