import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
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
      if (board != null) ...((board['players'] as List).map((p) => (p as Map)['uid'] as String)),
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
      case 'not_enough_players': return 'تحتاج لاعبَين على الأقل';
      case 'game_full': return 'اللعبة ممتلئة (6 لاعبين)';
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
    final base = col == 'W' ? const Color(0xFF25252D) : _cardColors[col]!;
    final light = Color.lerp(base, Colors.white, .18)!;
    final fg = col == 'Y' ? const Color(0xFF2A1A00) : Colors.white;
    Widget face;
    if (v == 'S') {
      face = Icon(Icons.block_rounded, color: fg, size: w * .5);
    } else if (v == 'R') {
      face = Icon(Icons.swap_horiz_rounded, color: fg, size: w * .58);
    } else if (v == 'D') {
      face = Text('+2', style: plex(w * .36, w: FontWeight.w800, color: fg));
    } else if (v == 'F') {
      face = Text('+4', style: plex(w * .36, w: FontWeight.w800, color: fg));
    } else if (v == 'W') {
      face = SizedBox(
        width: w * .52,
        height: w * .52,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: GridView.count(
            crossAxisCount: 2,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [for (final k in ['R', 'Y', 'G', 'B']) Container(color: _cardColors[k])],
          ),
        ),
      );
    } else {
      face = Text(v, style: plex(w * .5, w: FontWeight.w800, color: fg));
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: w,
      height: w * 1.45,
      margin: EdgeInsets.only(bottom: lifted ? 12 : 0),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [dim ? light.withOpacity(.45) : light, dim ? base.withOpacity(.42) : base]),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.white.withOpacity(dim ? .25 : .9), width: 2),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(dim ? .04 : .24), blurRadius: lifted ? 16 : 8, offset: Offset(0, lifted ? 8 : 4)),
          if (lifted) BoxShadow(color: base.withOpacity(.28), blurRadius: 15, spreadRadius: 1),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Stack(alignment: Alignment.center, children: [
          Transform.rotate(
            angle: -.38,
            child: Container(
              width: w * .78,
              height: w * 1.05,
              decoration: BoxDecoration(color: Colors.white.withOpacity(dim ? .08 : .16), borderRadius: BorderRadius.circular(w)),
            ),
          ),
          Positioned(top: 4, left: 5, child: Text(v == 'S' ? '⊘' : v, style: plex(w * .17, w: FontWeight.w800, color: fg.withOpacity(.85)))),
          face,
          Positioned(bottom: 4, right: 5, child: Transform.rotate(angle: 3.14159, child: Text(v == 'S' ? '⊘' : v, style: plex(w * .17, w: FontWeight.w800, color: fg.withOpacity(.85))))),
        ]),
      ),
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
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF34305A), C.surface]),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF8C7BE0).withOpacity(.35)),
          ),
          child: Row(children: [
            Container(
              width: 58,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white.withOpacity(.1), borderRadius: BorderRadius.circular(14)),
              child: Text('UNO', style: plex(17, w: FontWeight.w800, color: Colors.white)),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('طاولة UNO', style: kufi(18)),
              const SizedBox(height: 4),
              Text('اجمع أصدقاءك وابدأ التحدي', style: plex(12, color: C.muted)),
              const SizedBox(height: 8),
              Text('${players.length} من 6 لاعبين', style: plex(11, w: FontWeight.w700, color: C.amber)),
            ])),
          ]),
        ),
        const SizedBox(height: 18),
        Row(children: [
          Text('اللاعبون', style: kufi(15)),
          const Spacer(),
          Text('تبدأ اللعبة عند انضمام لاعبين', style: plex(10.5, color: C.muted)),
        ]),
        const SizedBox(height: 10),
        Expanded(
          child: GridView.builder(
            itemCount: 6,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 9, crossAxisSpacing: 9, mainAxisExtent: 82),
            itemBuilder: (_, i) {
              final p = i < players.length ? players[i] : null;
              final isHost = p != null && p == host;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: isHost ? C.amber.withOpacity(.5) : C.line)),
                child: Row(children: [
                  if (p == null)
                    Container(width: 43, height: 43, decoration: BoxDecoration(color: C.surface2, shape: BoxShape.circle), child: const Icon(Icons.person_add_alt_1_rounded, color: C.muted, size: 19))
                  else
                    Avatar(name: Profiles.peek(p)?.name ?? '', key2: p, size: 43, ring: isHost),
                  const SizedBox(width: 9),
                  Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p == null ? 'مقعد متاح' : _name(p), maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(11.5, w: FontWeight.w600, color: p == null ? C.muted : C.cream)),
                    const SizedBox(height: 3),
                    Text(isHost ? 'منشئ اللعبة' : (p == null ? 'بانتظار لاعب' : 'جاهز'), style: plex(9.5, color: isHost ? C.amber : C.muted)),
                  ])),
                  if (isHost) const Icon(Icons.workspace_premium_rounded, color: C.amber, size: 17),
                ]),
              );
            },
          ),
        ),
        Row(children: [
          if (!joined) Expanded(child: _btn('انضمام للطاولة', () => _do(() => Api.i.post('/games/$gameId/join')))),
          if (joined && host != me) Expanded(child: _btn('مغادرة الطاولة', () => _do(() => Api.i.post('/games/$gameId/leave')), filled: false)),
          if (host == me) ...[
            Expanded(child: _btn('ابدأ اللعبة', players.length >= 2 ? () => _do(() => Api.i.post('/games/$gameId/start')) : null)),
            const SizedBox(width: 9),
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

  Widget _board(Map g) {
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
        height: 104,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: [
            for (final p in players)
              Container(
                width: 92,
                margin: const EdgeInsetsDirectional.only(end: 8),
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 5),
                decoration: BoxDecoration(
                  gradient: p['uid'] == turn ? LinearGradient(colors: [C.amber.withOpacity(.16), C.surface]) : null,
                  color: p['uid'] == turn ? null : C.surface,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: p['uid'] == turn ? C.amber : C.line, width: p['uid'] == turn ? 1.6 : 1),
                  boxShadow: p['uid'] == turn ? [BoxShadow(color: C.amber.withOpacity(.12), blurRadius: 12)] : const [],
                ),
                child: Column(children: [
                  Avatar(name: Profiles.peek(p['uid'] as String)?.name ?? '', key2: p['uid'] as String, size: 34, ring: p['uid'] == turn),
                  const SizedBox(height: 4),
                  Text(_name(p['uid'] as String), maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(10, w: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text('${p['cards']} ورقة', style: plex(9.5, color: (p['cards'] as int) == 1 ? C.amber : C.muted)),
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
          _btn('ابدأ UNO', () => _do(() async {
                final r = await Api.i.post('/rooms/${widget.roomId}/games', body: {'kind': 'uno'}) as Map;
                gameId = r['id'] as String;
              })),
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
          title: Text('UNO', style: kufi(18)),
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
