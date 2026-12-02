import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import 'cat/screen.dart';
import 'widgets.dart';

/// القط الجشع — طاولة عالمية: جولة كل 30 ثانية يشترك فيها كل المستخدمين، والرهان بعملات المحفظة.
class CatTableScreen extends StatefulWidget {
  const CatTableScreen({super.key});
  @override
  State<CatTableScreen> createState() => _CatTableScreenState();
}

class _CatTableScreenState extends State<CatTableScreen> {
  Map? st;
  DateTime? at;
  int chip = 10;
  bool busy = false;
  String? error;
  Timer? poll, tick;

  @override
  void initState() {
    super.initState();
    _poll();
    poll = Timer.periodic(const Duration(milliseconds: 1200), (_) => _poll());
    tick = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    poll?.cancel();
    tick?.cancel();
    super.dispose();
  }

  void _set(Map m) {
    st = m;
    at = DateTime.now();
    final chips = (m['chips'] as List).map((e) => (e as num).toInt()).toList();
    if (!chips.contains(chip)) chip = chips.first;
  }

  Future<void> _poll() async {
    if (busy) return;
    try {
      final m = await Api.i.get('/cat') as Map;
      if (mounted) setState(() { _set(m); error = null; });
    } on ApiException catch (e) {
      if (mounted && st == null) setState(() => error = e.message);
    }
  }

  String _msg(ApiException e) {
    switch (e.code) {
      case 'insufficient_funds': return 'رصيدك من العملات لا يكفي لهذا الرهان';
      case 'bet_limit': return 'تجاوزت سقف الرهان في الجولة (2000 عملة)';
      case 'betting_closed': return 'أُغلق الرهان لهذه الجولة';
      default: return e.message;
    }
  }

  Future<void> _act(String path, [Map<String, dynamic>? body]) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final m = await Api.i.post(path, body: body) as Map;
      if (mounted) setState(() => _set(m));
    } on ApiException catch (e) {
      if (mounted) toast(context, _msg(e));
    }
    if (mounted) setState(() => busy = false);
  }

  int _secs() {
    final s = st, a = at;
    if (s == null || a == null || s['phase'] != 'betting') return 0;
    final left = (s['msLeft'] as num).toInt() - DateTime.now().difference(a).inMilliseconds;
    return left <= 0 ? 0 : (left / 1000).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final s = st;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: C.ink,
        body: s == null
            ? (error != null ? ErrorBox(message: error!, onRetry: () { setState(() => error = null); _poll(); }) : const Loading())
            : _board(s),
      ),
    );
  }

  Widget _board(Map s) {
    final myBets = (s['myBets'] as List).map((e) => (e as num).toInt()).toList();
    final spent = myBets.fold<int>(0, (a, x) => a + x);
    final last = s['last'] as Map?;
    final betting = s['phase'] == 'betting';
    return CatBoard(
      mults: (s['items'] as List).map((e) => ((e as Map)['m'] as num).toInt()).toList(),
      chips: (s['chips'] as List).map((e) => (e as num).toInt()).toList(),
      last: last,
      log: ((s['log'] as List?) ?? const []).cast<Map>(),
      history: ((s['history'] as List?) ?? const []).map((e) => (e as num).toInt()).toList(),
      myBets: myBets,
      chip: chip,
      score: (s['balance'] as num).toInt(),
      spent: spent,
      round: ((s['roundId'] as num).toInt()) % 10000,
      rounds: 0,
      secondsLeft: _secs(),
      myDelta: last == null ? 0 : (last['delta'] as num).toInt(),
      canBet: betting && !busy,
      ready: false,
      over: false,
      isHost: false,
      winnerText: null,
      instant: true,
      onChip: (v) => setState(() => chip = v),
      onBet: (i) => _act('/cat/bet', {'item': i, 'amount': chip}),
      onReady: () {},
      onClear: () => _act('/cat/clear'),
      onBack: () => Navigator.maybePop(context),
      onEnd: () {},
      onNewGame: () {},
      extra: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: C.surface.withValues(alpha: .92), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
        child: Row(children: [
          const Icon(Icons.groups_rounded, color: C.amber, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text('${s['bettors']} لاعب راهنوا في هذه الجولة — الجميع يشاركون النتيجة نفسها', style: plex(12.5, color: C.cream))),
        ]),
      ),
    );
  }
}
