import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../arcade/web_game_route.dart';
import '../arcade/web_launch.dart';
import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import '../core/sfx.dart';
import 'domino_board.dart';
import 'opponent_waiting_icon.dart';
import 'orbit_board.dart';
import 'cat/screen.dart';
import 'carrom/board.dart';
import 'ludo/board.dart';
import 'chess/board_art.dart';
import 'chess/chrome.dart';
import 'chess_board.dart';
import 'uno_card.dart';
import 'wheel_board.dart';
import 'widgets.dart';
import 'tabletop/view.dart';
import 'tabletop/lobby.dart';
import 'visible_polling.dart';

const _cardColors = <String, Color>{
  'R': Color(0xFFE5484D),
  'Y': Color(0xFFE9B949),
  'G': Color(0xFF3FA66B),
  'B': Color(0xFF3E7BE0),
};
const _colorNames = <String, String>{'R': 'أحمر', 'Y': 'أصفر', 'G': 'أخضر', 'B': 'أزرق'};
const gameKindNames = <String, String>{'orbit': 'مدار ٤', 'uno': 'UNO', 'chess': 'الشطرنج', 'wheel': 'عجلة الحظ', 'carrom': 'الكاروم', 'ludo': 'لودو', 'domino': 'الدومينو', 'cat': 'القط الجشع'};

/// لعبة UNO داخل الغرفة. الخادم هو الحَكَم: التطبيق يعرض الحالة ويرسل الحركات فقط.
class GameScreen extends StatefulWidget {
  final String? roomId; // null = طاولة عامة خارج الغرف
  final String? initialGameId;
  const GameScreen({super.key, this.roomId, this.initialGameId});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver, VisiblePolling<GameScreen> {
  @override
  Duration get refreshInterval=>const Duration(milliseconds:1500);
  @override
  Future<void> refreshVisible()=>_poll();
  final me = FirebaseAuth.instance.currentUser!.uid;
  String? gameId;
  Map? game;
  DateTime? receivedAt;
  String? error;
  bool loading = true, busy = false;
  Timer? tick;
  bool refreshing=false,again=false;
  int carromSeen = -1;

  @override
  void initState() {
    super.initState();
    gameId = widget.initialGameId;

    tick = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted && WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed && TickerMode.of(context)) setState(() {}); });
  }

  @override
  void dispose() {

    tick?.cancel();
    super.dispose();
  }

  String get _createPath => widget.roomId == null ? '/games' : '/rooms/${widget.roomId}/games';

  Future<void> _poll() async {
    if(!mounted)return;
    if(refreshing){again=true;return;}
    refreshing=true;
    try {
      if (gameId == null && widget.roomId != null) {
        final r = await Api.i.get('/rooms/${widget.roomId}/game') as Map;
        final g = r['game'] as Map?;
        if (!mounted) return;
        if (g != null) gameId ??= g['id'] as String;
      }
      if (gameId != null) {
        final q = (game?['kind'] == 'carrom' && carromSeen >= 0) ? '?seq=$carromSeen' : '';
        final g = await Api.i.get('/games/$gameId$q') as Map;
        if (!mounted || gameId != g['id']) return;
        _set(g);
        if (g['status'] == 'cancelled') gameId = null;
      }
      if (mounted) setState(() { loading = false; error = null; });
    } on ApiException catch (e) {
      if (mounted) { setState(() {
        loading = false;
        if (e.status == 401 || e.status == 403 || e.status == 404) game = null;
        if (game == null) error = e.status==404 ? 'أُغلقت الطاولة أو انتهت الدعوة' : e.message;
      }); }
    } finally {
      refreshing=false;
      if(again && mounted){again=false;unawaited(_poll());}
    }
  }

  void _set(Map g) {
    if (g['id'] != gameId) return;
    if (game?['id'] == g['id'] && (game!['version'] as int) > (g['version'] as int)) return;
    game = g['status'] == 'cancelled' ? null : g;
    receivedAt = DateTime.now();
    final board = g['board'] as Map?;
    final ids = <String>{
      ...((g['lobbyPlayers'] as List?) ?? const []).cast<String>(),
      if (board != null && board['players'] is List) ...((board['players'] as List).map((p) => p is Map ? p['uid'] as String : p as String)),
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
      if (!mounted) return;
      if (r is Map && r['board'] != null) _set(r);
      await _poll();
    } on ApiException catch (e) {
      if (mounted) toast(context, _msg(e));
      if (mounted && e.code == 'game_changed') await _poll();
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
      case 'betting_closed': return 'أُغلق الرهان لهذه الجولة';
      case 'insufficient_funds': return 'رصيدك من العملات لا يكفي لهذا الرهان';
      case 'bet_limit': return 'تجاوزت سقف الرهان في الجولة (2000 عملة)';
      case 'game_full': return 'اللعبة ممتلئة';
      case 'striker_blocked': return 'الضارب فوق قرص، حرّكه على الخط';
      case 'invalid_shot': return 'ضربة غير صالحة';
      case 'illegal_move': case 'invalid_move': return 'حركة غير قانونية';
      case 'no_draw_offer': return 'لا يوجد عرض تعادل';
      case 'game_started': return 'بدأت اللعبة بالفعل';
      case 'host_only': return 'البدء للمضيف فقط';
      case 'host_or_staff_only': return 'الإلغاء لمنشئ اللعبة أو مشرف الغرفة';
      case 'game_not_playing': return 'انتهت اللعبة';
      case 'game_changed': return 'تغيّرت الطاولة. اختر حركتك مجددًا.';
      case 'play_available': return 'لديك حجر يمكنك لعبه';
      case 'stock_empty': return 'نفدت أحجار السحب';
      case 'already_rolled': return 'رميت النرد بالفعل — حرّك قطعة';
      case 'roll_first': return 'ارمِ النرد أولاً';
      case 'game_finished': return 'انتهت اللعبة';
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
    final snapshot=game;
    String? color;
    if (card['c'] == 'W') {
      color = await _pickColor();
      if (!mounted || color == null || game?['id']!=snapshot?['id'] || game?['version']!=snapshot?['version']) return;
    }
    await _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'play', 'card': i, if (color != null) 'color': color}));
  }

  // ---------- عناصر العرض ----------

  Widget _card(Map c, {double w = 58, bool dim = false, bool lifted = false}) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      margin: EdgeInsets.only(bottom: lifted ? 14 : 0),
      child: UnoCard(c: c['c'] as String, v: c['v'] as String, w: w, dim: dim),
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
    final automatic = g['automaticStart'] == true;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: ListView(children: [
        if (automatic && joined) ...[
          const Center(child: OpponentWaitingIcon()),
          const SizedBox(height: 8),
          Text(
            players.length < (g['min'] as int) ? 'بانتظار انضمام الخصم' : 'جارٍ تجهيز المباراة',
            textAlign: TextAlign.center,
            style: kufi(18),
          ),
        ] else ...[
          LobbyPreview(g['kind'] as String,key:ValueKey(g['id'])),
          Text(g['privateGame']==true?'طاولة تحدٍّ خاصة':'بانتظار اللاعبين', style: kufi(18)),
        ],
        if (automatic) Text(g['startsAtMs'] == null
            ? 'تبدأ المباراة تلقائيًا عند اكتمال المطابقة'
            : 'تبدأ المباراة خلال ${_secondsLeft({...g, "deadlineMs": g["startsAtMs"]})} ث', style: plex(13, color: C.amber)),
        if(!automatic && g['privateGame']==true) Text(players.length==1?'بانتظار موافقة صديقك خلال دقيقتين':'اكتمل العدد. يبدأ المضيف التحدي خلال دقيقتين.',style:plex(13,color:C.amber)),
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
              if (!automatic && p == host) Text('المضيف', style: plex(11.5, color: C.amber)),
            ]),
          ),
        const SizedBox(height:24),
        Row(children: [
          if (!joined) Expanded(child: _btn('انضمام', () => _do(() => Api.i.post('/games/$gameId/join')))),
          if (joined && (automatic || host != me)) Expanded(child: _btn('مغادرة', () => _do(() => Api.i.post('/games/$gameId/leave')), filled: false)),
          if (!automatic && host == me) ...[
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
    final diff = materialDiff(b['fen'] as String);
    ChessSide sideOf(String uid) => ChessSide(
          uid: uid,
          name: _name(uid),
          white: uid == white,
          clock: turnUid == uid && over == null
              ? clockText(_secondsLeft(g))
              : clockText((((b['clocks'] as Map?)?[uid == white ? 'w' : 'b'] as num? ?? 600000) / 1000).ceil()),
          active: turnUid == uid && over == null,
          shield: uid == white ? (diff > 0 ? diff : 0) : (diff < 0 ? -diff : 0),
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
    return Stack(children: [
      const Positioned.fill(child: CustomPaint(painter: ChessBackdrop())),
      Column(children: [
        ChessHeader(left: sideOf(top), right: sideOf(bottom)),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ChessBoard(
                fen: b['fen'] as String,
                flipped: flipped,
                legal: legal,
                lastMove: b['lastMove'] as Map?,
                inCheck: b['inCheck'] == true,
                turn: b['turn'] as String,
                enabled: myTurn && over == null && !busy,
                onMove: (f, t, p) => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'move', 'from': f, 'to': t, if (p != null) 'promotion': p})),
              ),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(top: 4, bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .45),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2B04A).withValues(alpha: .6)),
          ),
          child: Text(status(), style: plex(14, w: FontWeight.w700, color: over != null ? const Color(0xFFFFD36B) : C.cream)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Row(children: [
            if (you != null && over == null) ...[
              Expanded(
                child: offer != null && offer != me
                    ? GoldButton(icon: Icons.handshake_rounded, label: 'قبول التعادل', highlight: true, onTap: busy ? null : () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'acceptDraw'})))
                    : GoldButton(
                        icon: Icons.handshake_rounded,
                        label: offer == me ? 'تم العرض' : 'تعادل',
                        onTap: (offer == me || busy) ? null : () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'offerDraw'})),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(child: GoldButton(icon: Icons.flag_rounded, label: 'استسلام', onTap: busy ? null : () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'resign'})))),
              const SizedBox(width: 10),
            ],
            if (over != null && g['hostUid'] == me && g['privateGame']!=true) ...[
              Expanded(
                child: GoldButton(
                  icon: Icons.refresh_rounded,
                  label: 'لعبة جديدة',
                  highlight: true,
                  onTap: busy ? null : () => _do(() async {
                        final r = await Api.i.post(_createPath, body: {'kind': 'chess'}) as Map;
                        gameId = r['id'] as String;
                      }),
                ),
              ),
              const SizedBox(width: 10),
            ],
            GoldButton(icon: Icons.menu_rounded, label: 'خروج', onTap: () => Navigator.pop(context)),
          ]),
        ),
      ]),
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
          onSpin: () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'spin'})),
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
              final r = await Api.i.post(_createPath, body: {'kind': 'wheel'}) as Map;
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
    final chips = (b['chips'] as List).map((e) => (e as num).toInt()).toList();
    if (!chips.contains(catChip)) catChip = chips.first;
    final myBets = ((b['myBets'] as List?) ?? const []).map((e) => (e as num).toInt()).toList();
    final mine = players.where((p) => p['uid'] == me);
    final score = mine.isEmpty ? 0 : (mine.first['score'] as num).toInt();
    final ready = mine.isNotEmpty && mine.first['ready'] == true;
    final spent = myBets.fold<int>(0, (a, x) => a + x);
    final myDelta = last == null ? 0 : (((last['deltas'] as Map)[me]) as num?)?.toInt() ?? 0;
    final extra = Column(children: [
      for (final p in players)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: C.surface.withValues(alpha: .92), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
          child: Row(children: [
            Avatar(name: Profiles.peek(p['uid'] as String)?.name ?? '', key2: p['uid'] as String, size: 32),
            const SizedBox(width: 10),
            Expanded(child: Text(_name(p['uid'] as String), style: plex(14, w: FontWeight.w500))),
            if (!over && p['ready'] == true) Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: Text('جاهز', style: plex(11.5, color: C.amber))),
            Text('${p['score']}', style: kufi(17, color: C.amber)),
          ]),
        ),
      if (!over && g['automaticStart'] != true && g['hostUid'] == me)
        TextButton(onPressed: () => _do(() => Api.i.post('/games/$gameId/cancel')), child: Text('إنهاء اللعبة', style: plex(13, color: C.red))),
    ]);
    return CatBoard(
      mults: items.map((e) => (e['m'] as num).toInt()).toList(),
      chips: chips,
      last: last,
      log: ((b['log'] as List?) ?? const []).cast<Map>(),
      history: ((b['history'] as List?) ?? const []).map((e) => (e as num).toInt()).toList(),
      myBets: myBets,
      chip: catChip,
      score: score - spent,
      spent: spent,
      round: (b['round'] as num).toInt(),
      rounds: (b['rounds'] as num).toInt(),
      secondsLeft: _secondsLeft(g),
      myDelta: myDelta,
      canBet: !over && !busy && mine.isNotEmpty,
      ready: ready,
      over: over,
      isHost: g['hostUid'] == me,
      winnerText: over ? (winner == null ? 'انتهت اللعبة — تعادل!' : 'انتهت اللعبة — الفائز: ${_name(winner)}') : null,
      onChip: (v) => setState(() => catChip = v),
      onBet: (i) => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'bet', 'item': i, 'amount': catChip})),
      onReady: () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'ready'})),
      onClear: () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'clear'})),
      onBack: () => Navigator.maybePop(context),
      onEnd: () => _do(() => Api.i.post('/games/$gameId/cancel')),
      onNewGame: () => _do(() async {
        final r = await Api.i.post(_createPath, body: {'kind': 'cat'}) as Map;
        gameId = r['id'] as String;
      }),
      extra: extra,
    );
  }

  Widget _carrom(Map g) {
    return CarromBoard(
      key: ValueKey('carrom-${g['id']}'),
      board: g['board'] as Map,
      me: me,
      secondsLeft: _secondsLeft(g),
      busy: busy,
      onSeen: (s) => carromSeen = s,
      onShoot: (t, a, p) => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'shoot', 'x': t, 'angle': a, 'power': p})),
      onResign: () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'resign'})),
      onExit: () => Navigator.pop(context),
      onNewGame: () => _do(() async {
        final r = await Api.i.post(_createPath, body: {'kind': 'carrom'}) as Map;
        carromSeen = -1;
        gameId = r['id'] as String;
      }),
    );
  }

  Widget _ludo(Map g) {
    return LudoBoard(
      key: ValueKey('ludo-${g['id']}'),
      board: g['board'] as Map,
      me: me,
      secondsLeft: _secondsLeft(g),
      busy: busy,
      onRoll: () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'roll'})),
      onMove: (piece) => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'move', 'piece': piece})),
      onResign: () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'resign'})),
      onExit: () => Navigator.pop(context),
      onNewGame: () => _do(() async {
        final r = await Api.i.post(_createPath, body: {'kind': 'ludo'}) as Map;
        gameId = r['id'] as String;
      }),
    );
  }

  Widget _board(Map g) {
    if (g['kind'] == 'orbit') {
      return OrbitBoard(
        key: ValueKey(g['id']), board: g['board'] as Map, seconds: _secondsLeft(g),
        me: me, busy: busy, name: _name,
        onAction: (action) => _do(() => Api.i.post('/games/${g['id']}/action', body: {...action, 'version':g['version']})),
        onAgain: g['hostUid'] != me || g['privateGame']==true ? null : () => _do(() async {
          final r = await Api.i.post(_createPath, body: {'kind':'orbit'}) as Map;
          gameId = r['id'] as String;
        }),
      );
    }
    if (g['kind'] == 'domino') {
      return DominoBoard(board: g['board'] as Map, me: me, winner: g['winnerUid'] as String?,
        busy: busy, seconds: _secondsLeft(g), name: _name, onAction: (action) => _do(() async {
          final result = await Api.i.post('/games/${g['id']}/action', body: {...action, 'version': g['version']});
          if (action['type'] == 'draw' || action['type'] == 'pass') {
            Sfx.play('domino_${action['type']}', ext: 'mp3', volume: .45);
          }
          return result;
        }),
      );
    }
    if (g['kind'] == 'ludo') return _ludo(g);
    if (g['kind'] == 'carrom') return _carrom(g);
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
                  final r = await Api.i.post(_createPath, body: {'kind': 'uno'}) as Map;
                  gameId = r['id'] as String;
                })),
            const SizedBox(height: 18),
          ],
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            GestureDetector(
              onTap: myTurn && !drawn && winner == null ? () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'draw'})) : null,
              child: Column(children: [
                UnoBack(w: 70, child: Text('${b['deckCount']}', style: plex(16, w: FontWeight.w700, color: C.ink))),
                const SizedBox(height: 6),
                Text('سحب', style: plex(12, color: myTurn && !drawn ? C.amber : C.muted)),
              ]),
            ),
            const SizedBox(width: 28),
            Column(children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (ch, a) => ScaleTransition(scale: a, child: RotationTransition(turns: Tween(begin: -.06, end: 0.0).animate(a), child: FadeTransition(opacity: a, child: ch))),
                child: KeyedSubtree(key: ValueKey('${(b['top'] as Map)['c']}${(b['top'] as Map)['v']}${b['color']}${b['turnUid']}'), child: _card(b['top'] as Map, w: 70)),
              ),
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
        Padding(padding: const EdgeInsets.only(bottom: 10), child: _btn('تمرير', () => _do(() => Api.i.post('/games/$gameId/action', body: {'version':game?['version'],'type': 'pass'})), filled: false)),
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

  Widget _empty() => SingleChildScrollView(padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('لا توجد لعبة نشطة في الغرفة', style: plex(14, color: C.muted)),
          const SizedBox(height: 16),
          for (final entry in arcadeCoinTitles.entries)
            if (configuredArcadeZone?.supports(entry.key) == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ArcadeTableButton(
                  slug: entry.key, matchId: arcadeCoinContext, label: entry.value,
                ),
              ),
          for (final k in const [['orbit', 'ابدأ مدار ٤'], ['uno', 'ابدأ UNO'], ['chess', 'ابدأ الشطرنج'], ['carrom', 'ابدأ الكاروم'], ['ludo', 'ابدأ لودو'], ['domino', 'ابدأ الدومينو']])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _btn(k[1], () => _do(() async {
                    final r = await Api.i.post(_createPath, body: {'kind': k[0]}) as Map;
                    gameId = r['id'] as String;
                  })),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable:TableGraphics.enabled,
    builder:(_,enabled,child)=>_page(),
  );

  Widget _page() {
    final g = game;
    final host = g?['hostUid'] == me;
    final webOnly = arcadeWebOnly || configuredArcadeZone != null;
    final fullCat = !webOnly && g != null && g['kind'] == 'cat' && g['status'] != 'lobby' && g['board'] != null;
    final webButton = g != null && canOpenWebTable(g['kind']) && (g['status'] == 'playing' || g['status'] == 'finished') && gameId != null
        ? ArcadeTableButton(key: ValueKey(gameId), slug: g['kind'] as String, matchId: gameId!) : null;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: C.ink,
        appBar: fullCat ? null : AppBar(
          backgroundColor: C.ink,
          elevation: 0,
          iconTheme: const IconThemeData(color: C.cream),
          title: Text(gameKindNames[g?['kind']] ?? 'الألعاب', style: kufi(18)),
          actions: [
            if (webButton != null && !webOnly) webButton,
            if (!webOnly) const GraphicsButton(),
            if (g != null && g['status'] == 'playing' && host)
              TextButton(onPressed: () => _do(() => Api.i.post('/games/$gameId/cancel')), child: Text('إنهاء اللعبة', style: plex(13, color: C.red))),
          ],
        ),
        body: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: () { setState(() { loading = true; error = null; }); _poll(); })
                : g == null
                    ? widget.roomId==null ? Center(child:TextButton(
                      onPressed:()=>Navigator.maybePop(context),
                      child:Text('أُغلقت الطاولة، اضغط للعودة',style:plex(15)))) : _empty()
                    : g['status'] == 'lobby'
                        ? _lobby(g)
                        : webOnly
                            ? Center(
                                child: g['kind'] == 'wheel' || g['kind'] == 'cat'
                                    ? ArcadeTableButton(slug: g['kind'] as String, matchId: arcadeCoinContext, label: 'افتح اللعبة', autoOpen: true)
                                    : webButton == null
                                    ? const Text('اللعبة غير متاحة حاليًا')
                                    : ArcadeTableButton(
                                        slug: g['kind'] as String,
                                        matchId: gameId!,
                                        label: 'افتح اللعبة',
                                        autoOpen: true,
                                      ),
                              )
                            : _board(g),
      ),
    );
  }
}
