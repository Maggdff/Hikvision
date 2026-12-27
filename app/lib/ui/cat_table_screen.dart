import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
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
  bool busy = false; // طلب جارٍ (يمنع الاستعلام الدوري فقط)
  String? error;
  // رهانات محلية لم يؤكدها الخادم بعد: تتراكم الضغطات فورًا وتُرسل بالترتيب
  final List<int> _extra = List.filled(8, 0);
  final List<_Pending> _queue = [];
  bool _draining = false;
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
      if (mounted && !busy && !_draining) setState(() { _set(m); error = null; });
    } on ApiException catch (e) {
      if (mounted && st == null) setState(() => error = e.message);
    }
  }

  String _msg(ApiException e) {
    switch (e.code) {
      case 'insufficient_funds': return 'رصيدك من العملات لا يكفي لهذا الرهان';
      case 'bet_limit': return 'تجاوزت سقف الرهان في الجولة (2000 عملة)';
      case 'stale_round':
      case 'betting_closed': return 'أُغلق الرهان لهذه الجولة';
      default: return e.message;
    }
  }

  void _enqueue(_Pending p) {
    final roundId = st?['roundId'];
    if (roundId is! int) return;
    p.body['roundId'] = roundId;
    for (final it in p.items) {
      _extra[it] += p.amount;
    }
    _queue.add(p);
    setState(() {});
    _drain();
  }

  void _undo(_Pending p) {
    for (final it in p.items) {
      _extra[it] = (_extra[it] - p.amount).clamp(0, 1 << 30);
    }
  }

  Future<void> _drain() async {
    if (_draining) return;
    _draining = true;
    while (_queue.isNotEmpty && mounted) {
      final p = _queue.removeAt(0);
      busy = true;
      try {
        final m = await Api.i.post(p.path, body: p.body, idemKey: p.requestId) as Map;
        if (mounted) setState(() { _undo(p); _set(m); });
      } on ApiException catch (e) {
        if (mounted) {
          setState(() => _undo(p));
          toast(context, _msg(e));
        }
      }
    }
    busy = false;
    _draining = false;
    if (mounted) setState(() {});
  }

  void _bet(int i) => _enqueue(_Pending('/cat/bet', {'item': i, 'amount': chip}, [i], chip));
  void _group(String g) => _enqueue(_Pending('/cat/bet', {'group': g, 'amount': chip}, g == 'veg' ? const [1, 3, 5, 7] : const [0, 2, 4, 6], chip));

  Future<void> _clear() async {
    // الرهانات التي لم تُرسل بعد تُلغى محليًا، ثم يُرسل المسح بعد الطلب الجاري
    for (final p in _queue) {
      _undo(p);
    }
    _queue.clear();
    setState(() {});
    while (_draining && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 40)); // ننتظر الطلب الجاري كي لا يصل بعد المسح
    }
    try {
      final m = await Api.i.post('/cat/clear') as Map;
      if (mounted) setState(() => _set(m));
    } on ApiException catch (e) {
      if (mounted) toast(context, _msg(e));
    }
  }

  int _left() {
    final s = st, a = at;
    if (s == null || a == null) return 0;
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
    final srv = (s['myBets'] as List).map((e) => (e as num).toInt()).toList();
    final myBets = [for (var i = 0; i < srv.length; i++) srv[i] + _extra[i]];
    final pendingCost = _extra.fold<int>(0, (a, x) => a + x);
    final winners = ((s['winners'] as List?) ?? const []).cast<Map>().map((w) {
      final uid = w['uid'] as String;
      if (Profiles.peek(uid) == null) Profiles.get(uid).then((_) { if (mounted) setState(() {}); });
      return {'name': Profiles.peek(uid)?.name ?? '…', 'payout': w['payout']};
    }).toList();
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
      score: (s['balance'] as num).toInt() - pendingCost,
      spent: spent,
      round: ((s['roundId'] as num).toInt()) % 10000,
      rounds: 0,
      secondsLeft: betting ? _left() : 0,
      phase: s['phase'] as String,
      resultLeft: betting ? 0 : _left(),
      hot: (s['hot'] as num?)?.toInt() ?? -1,
      winners: winners,
      onGroup: _group,
      myDelta: last == null ? 0 : (last['delta'] as num).toInt(),
      canBet: betting,
      ready: false,
      over: false,
      isHost: false,
      winnerText: null,
      instant: true,
      onChip: (v) => setState(() => chip = v),
      onBet: _bet,
      onReady: () {},
      onClear: _clear,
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

class _Pending {
  static final _random = Random.secure();
  final String requestId = List.generate(16, (_) => _random.nextInt(256))
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  final String path;
  final Map<String, dynamic> body;
  final List<int> items;
  final int amount;
  _Pending(this.path, this.body, this.items, this.amount);
}
