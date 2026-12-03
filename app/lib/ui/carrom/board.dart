import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/colors.dart';
import '../../core/profiles.dart';
import '../widgets.dart';
import 'art.dart';
import 'model.dart';

const _seatColors = <Color>[Color(0xFF3FA9F5), Color(0xFFFF5DA2), Color(0xFF3DDC97), Color(0xFFFFB02E)];

/// شاشة الكاروم: لوحة بمنظور ثلاثي الأبعاد، تصويب بالسحب (مقلاع)، وإعادة تشغيل لقطات الخادم.
/// الفيزياء كلها على الخادم؛ هنا عرض وإدخال فقط.
class CarromBoard extends StatefulWidget {
  final Map board;
  final String me;
  final int secondsLeft;
  final bool busy;
  final Future<void> Function(double t, double angle, double power) onShoot;
  final ValueChanged<int> onSeen;
  final Future<void> Function() onResign;
  final VoidCallback onExit;
  final VoidCallback? onNewGame;
  const CarromBoard({
    super.key,
    required this.board,
    required this.me,
    required this.secondsLeft,
    required this.busy,
    required this.onShoot,
    required this.onSeen,
    required this.onResign,
    required this.onExit,
    this.onNewGame,
  });

  @override
  State<CarromBoard> createState() => _CarromBoardState();
}

class _CarromBoardState extends State<CarromBoard> with SingleTickerProviderStateMixin {
  final scene = CarromScene();
  late final Ticker ticker;
  CShot? playing;
  int lastSeq = 0;
  final Set<int> evDone = {};
  final Set<int> pkDone = {};

  double t = .5, angle = 0, power = 0;
  bool pulling = false, sending = false;
  String mode = '';
  Pt? finger;
  String? flash;
  Timer? flashTimer;
  double side = 300;
  bool wasMyTurn = false;

  Map get b => widget.board;
  int get mySide => (b['mySide'] as num?)?.toInt() ?? 0;
  List<String> get players => (b['players'] as List).cast<String>();
  int get you => (b['you'] as num?)?.toInt() ?? -1;
  int get turn => (b['turn'] as num?)?.toInt() ?? 0;
  bool get over => b['over'] != null;
  bool get myTurn => !over && you >= 0 && turn == you && playing == null && !sending;

  String _name(String uid) => uid == widget.me ? 'أنت' : (Profiles.peek(uid)?.name ?? '...');

  List<CCoin> get _viewCoins => [
        for (final c in (b['coins'] as List).cast<Map>())
          () {
            final k = CCoin.fromJson(c);
            final v = toView(k.x, k.y, mySide);
            return CCoin(k.id, k.k, v.x, v.y);
          }(),
      ];

  Pt get _striker => Pt(kBaseX0 + t * (kBaseX1 - kBaseX0), kBaseY);

  @override
  void initState() {
    super.initState();
    ticker = createTicker(_tick);
    lastSeq = (b['shotSeq'] as num?)?.toInt() ?? 0;
    widget.onSeen(lastSeq);
    wasMyTurn = myTurn;
    _sync();
  }

  @override
  void didUpdateWidget(covariant CarromBoard old) {
    super.didUpdateWidget(old);
    final shot = b['shot'];
    if (shot is Map) {
      final seq = (shot['seq'] as num).toInt();
      if (seq > lastSeq) {
        final hasFrames = ((shot['frames'] ?? const []) as List).length > 1;
        lastSeq = seq;
        if (hasFrames) {
          widget.onSeen(seq);
          _startReplay(CShot.fromJson(shot));
          return;
        }
      }
    }
    if (myTurn && !wasMyTurn) {
      t = .5;
      angle = 0;
      power = 0;
      pulling = false;
    }
    wasMyTurn = myTurn;
    if (playing == null) _sync();
  }

  @override
  void dispose() {
    ticker.dispose();
    flashTimer?.cancel();
    super.dispose();
  }

  // ---------- إعادة التشغيل ----------

  void _startReplay(CShot s) {
    playing = s;
    evDone.clear();
    pkDone.clear();
    pulling = false;
    ticker.stop();
    ticker.start();
    _tick(Duration.zero);
    if (mounted) setState(() {});
  }

  void _tick(Duration el) {
    final s = playing;
    if (s == null) return;
    final fp = el.inMicroseconds / 1e6 * 30;
    final last = s.frames.length - 1;
    if (fp >= last) {
      _finishReplay(s);
      return;
    }
    final i = fp.floor();
    final fr = fp - i;
    final a = s.frames[i], n = s.frames[i + 1];
    final out = <SceneCoin>[];
    Pt? striker;
    var sScale = 1.0;
    for (var j = 0; j <= s.ids.length; j++) {
      final ax = a[2 * j], ay = a[2 * j + 1], nx = n[2 * j], ny = n[2 * j + 1];
      if (ax < 0) continue;
      var x = ax / 10, y = ay / 10, sc = 1.0;
      if (nx < 0) {
        // يدخل الجيب: ينزلق نحو أقرب جيب ويصغر
        var bx = kPockets[0][0], by = kPockets[0][1], bd = double.infinity;
        for (final p in kPockets) {
          final d = (p[0] - x) * (p[0] - x) + (p[1] - y) * (p[1] - y);
          if (d < bd) {
            bd = d;
            bx = p[0];
            by = p[1];
          }
        }
        x += (bx - x) * fr;
        y += (by - y) * fr;
        sc = 1 - fr;
      } else {
        x += (nx / 10 - x) * fr;
        y += (ny / 10 - y) * fr;
      }
      final v = toView(x, y, mySide);
      if (j == 0) {
        striker = v;
        sScale = sc;
      } else {
        final id = s.ids[j - 1];
        out.add(SceneCoin(id, kindOfId(id), v.x, v.y, sc));
      }
    }
    for (final e in s.events) {
      final f = e[0].toInt();
      if (f <= i + 1 && evDone.add(f)) {
        if (e[1] > .3) HapticFeedback.lightImpact();
      }
    }
    for (final p in s.pocketed) {
      if (p.f <= i + 1 && pkDone.add(p.id)) HapticFeedback.mediumImpact();
    }
    scene
      ..coins = out
      ..striker = striker
      ..strikerScale = sScale
      ..strikerActive = false
      ..aim = null
      ..pulling = false
      ..phase = el.inMilliseconds / 1000;
    scene.changed();
  }

  void _finishReplay(CShot s) {
    ticker.stop();
    playing = null;
    final who = s.by < players.length ? _name(players[s.by]) : '';
    final pts = s.pocketed.fold<int>(0, (a, p) => a + p.scored);
    final msgs = <String>[];
    if (pts > 0) msgs.add('$who +$pts');
    if (s.pocketed.any((p) => p.scored == 0)) msgs.add('قرص الخصم يعود للوسط');
    if (s.foul) msgs.add('خطأ: دخل الضارب (-1)');
    if (msgs.isNotEmpty) _flash(msgs.join(' • '));
    wasMyTurn = myTurn;
    if (myTurn) {
      t = .5;
      angle = 0;
      power = 0;
    }
    _sync();
    if (mounted) setState(() {});
  }

  void _flash(String m) {
    flashTimer?.cancel();
    setState(() => flash = m);
    flashTimer = Timer(const Duration(milliseconds: 3200), () {
      if (mounted) setState(() => flash = null);
    });
  }

  // ---------- المشهد ----------

  void _sync() {
    final coins = _viewCoins;
    final active = myTurn;
    final st = _striker;
    scene
      ..coins = [for (final c in coins) SceneCoin(c.id, c.k, c.x, c.y)]
      ..striker = active ? st : null
      ..strikerScale = 1
      ..strikerActive = active
      ..strikerBlocked = active && strikerBlocked(coins, st.x, st.y)
      ..aim = active ? aimPreview(coins, st, angle) : null
      ..aimAngle = angle
      ..finger = finger
      ..power = power
      ..pulling = pulling;
    scene.changed();
  }

  // ---------- الإدخال ----------

  Pt _toView(Offset local) {
    final u = local.dx / side * kTotal - kFrame;
    final v = local.dy / side * kTotal - kFrame;
    return Pt(u, v);
  }

  void _panStart(DragStartDetails d) {
    if (!myTurn || widget.busy) return;
    final p = _toView(d.localPosition);
    final st = _striker;
    final dist = math.sqrt((p.x - st.x) * (p.x - st.x) + (p.y - st.y) * (p.y - st.y));
    final inBand = p.y > kBaseY - 75 && p.y < kBaseY + 75 && p.x > kBaseX0 - 70 && p.x < kBaseX1 + 70;
    if (dist >= 60 && inBand) {
      mode = 'move';
      _moveTo(p);
    } else {
      mode = 'pull';
      _pullTo(p);
    }
  }

  void _panUpdate(DragUpdateDetails d) {
    if (mode.isEmpty) return;
    final p = _toView(d.localPosition);
    if (mode == 'move') {
      _moveTo(p);
    } else {
      _pullTo(p);
    }
  }

  void _moveTo(Pt p) {
    final v = (p.x - kBaseX0) / (kBaseX1 - kBaseX0);
    t = v < 0 ? 0.0 : (v > 1 ? 1.0 : v);
    _sync();
  }

  void _pullTo(Pt p) {
    final r = pullToShot(_striker, p);
    angle = r.angle;
    power = r.power;
    finger = p;
    pulling = true;
    _sync();
    if (mounted) setState(() {});
  }

  Future<void> _panEnd([DragEndDetails? _]) async {
    final m = mode;
    mode = '';
    if (m != 'pull') return;
    final shoot = power > 0.02 && myTurn;
    final a = angle, p = power, tt = t;
    pulling = false;
    finger = null;
    if (!shoot) {
      power = 0;
      _sync();
      if (mounted) setState(() {});
      return;
    }
    if (strikerBlocked(_viewCoins, _striker.x, _striker.y)) {
      power = 0;
      _flash('الضارب فوق قرص — حرّكه على الخط');
      _sync();
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => sending = true);
    _sync();
    try {
      await widget.onShoot(tt, a, p);
    } catch (_) {}
    if (mounted) {
      setState(() {
        sending = false;
        power = 0;
      });
      if (playing == null) _sync();
    }
  }

  void _undo() {
    if (!myTurn) return;
    t = .5;
    angle = 0;
    power = 0;
    pulling = false;
    finger = null;
    mode = '';
    _sync();
    _flash('أُعيد ضبط التصويب');
    setState(() {});
  }

  Future<void> _pause() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: C.surface,
          title: Text('إيقاف مؤقت', style: kufi(17)),
          content: Text('الوقت يستمر للاعبين الآخرين. يمكنك المتابعة أو الاستسلام أو الخروج.', style: plex(13, color: C.muted)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('متابعة', style: plex(14, w: FontWeight.w600, color: C.amber))),
            if (!over)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  widget.onResign();
                },
                child: Text('استسلام', style: plex(14, color: C.red)),
              ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onExit();
              },
              child: Text('خروج', style: plex(14, color: C.muted)),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- الواجهة ----------

  Widget _chip(int i, int count) {
    final uid = players[i];
    final turnNow = !over && turn == i;
    final col = _seatColors[i % _seatColors.length];
    final team = (b['teams'] as List)[i];
    final score = ((b['scores'] as List)[i] as num).toInt();
    final size = count > 2 ? 34.0 : 44.0;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: turnNow ? col : col.withValues(alpha: .35), width: turnNow ? 2.4 : 1.2),
        boxShadow: turnNow ? [BoxShadow(color: col.withValues(alpha: .6), blurRadius: 14)] : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Avatar(name: Profiles.peek(uid)?.name ?? '', key2: uid, size: size),
        const SizedBox(width: 7),
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (team != null)
              Container(
                width: 9, height: 9,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(shape: BoxShape.circle, color: team == 'w' ? Colors.white : Colors.black, border: Border.all(color: Colors.white54)),
              ),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: count > 2 ? 44 : 78),
              child: Text(_name(uid), maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(11, color: Colors.white70)),
            ),
          ]),
          Text('$score', style: kufi(count > 2 ? 17 : 22, w: FontWeight.w800, color: Colors.white, height: 1.05)),
        ]),
      ]),
    );
  }

  Widget _header() {
    final n = players.length;
    final order = [for (var k = 0; k < n; k++) (you >= 0 ? (you + k) % n : k)];
    String pill;
    if (over) {
      pill = 'انتهت اللعبة';
    } else if (flash != null) {
      pill = flash!;
    } else if (playing != null) {
      pill = '...';
    } else if (myTurn || (you >= 0 && turn == you)) {
      pill = 'دورك  •  ${widget.secondsLeft}ث';
    } else {
      pill = 'دور ${_name(players[turn])}  •  ${widget.secondsLeft}ث';
    }
    final left = b['left'] as Map;
    Widget dot(Color c, int v) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: c, border: Border.all(color: Colors.white54))),
          const SizedBox(width: 4),
          Text('$v', style: plex(11.5, w: FontWeight.w600, color: Colors.white70)),
        ]);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (final i in order) _chip(i, n)]),
          const SizedBox(height: 10),
          Container(
            constraints: const BoxConstraints(minWidth: 170),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1E0F07).withValues(alpha: .85),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE0A93B), width: 1.6),
              boxShadow: [BoxShadow(color: const Color(0xFFFFB84D).withValues(alpha: .35), blurRadius: 12)],
            ),
            child: Directionality(textDirection: TextDirection.rtl, child: Text(pill, textAlign: TextAlign.center, style: kufi(16, w: FontWeight.w700, color: Colors.white))),
          ),
          const SizedBox(height: 7),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            dot(Colors.white, (left['w'] as num).toInt()),
            const SizedBox(width: 14),
            dot(Colors.black, (left['b'] as num).toInt()),
            const SizedBox(width: 14),
            dot(const Color(0xFFD42B2B), (left['q'] as num).toInt()),
          ]),
        ]),
      ),
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .45 : 1,
          child: Container(
            width: 52, height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5B3517), Color(0xFF2B1608)]),
              border: Border.all(color: const Color(0xFFE0A93B), width: 3),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .5), blurRadius: 8, offset: const Offset(0, 3))],
            ),
            child: Icon(icon, color: const Color(0xFFFFC83D), size: 28),
          ),
        ),
      );

  Widget _powerBar() => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final x = (power < 0 ? 0.0 : (power > 1 ? 1.0 : power)) * (w - 34);
        return SizedBox(
          height: 40,
          child: Stack(alignment: Alignment.centerLeft, children: [
            Container(
              height: 24,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: const Color(0xFF1A0E07),
                border: Border.all(color: const Color(0xFFE0A93B), width: 2.4),
              ),
              clipBehavior: Clip.antiAlias,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: power < 0.02 ? 0.02 : (power > 1 ? 1.0 : power),
                  child: Container(
                    decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF39D353), Color(0xFFE6E22E), Color(0xFFFF8A1F), Color(0xFFE5242B)])),
                  ),
                ),
              ),
            ),
            Positioned(
              left: x,
              child: Container(
                width: 34, height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(colors: [Color(0xFFFFE9A0), Color(0xFFE0A93B)]),
                  border: Border.all(color: const Color(0xFF7A5324), width: 2),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .5), blurRadius: 6)],
                ),
              ),
            ),
          ]),
        );
      });

  Widget _overlay() {
    final w = b['winnerUid'] as String?;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: .62),
        alignment: Alignment.center,
        child: Container(
          width: 290,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFF2A160A),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE0A93B), width: 2.4),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(w == null ? 'تعادل' : (w == widget.me ? 'فزت!' : 'فاز ${_name(w)}'), style: kufi(24, w: FontWeight.w800, color: const Color(0xFFFFD34D))),
            const SizedBox(height: 14),
            for (var i = 0; i < players.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Expanded(child: Text(_name(players[i]), style: plex(14, color: Colors.white))),
                  Text('${((b['scores'] as List)[i] as num).toInt()}', style: kufi(18, color: Colors.white)),
                ]),
              ),
            const SizedBox(height: 18),
            Row(children: [
              if (widget.onNewGame != null)
                Expanded(
                  child: GestureDetector(
                    onTap: widget.onNewGame,
                    child: Container(height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFFE0A93B), borderRadius: BorderRadius.circular(14)), child: Text('لعبة جديدة', style: plex(14.5, w: FontWeight.w700, color: const Color(0xFF2A1A00)))),
                  ),
                ),
              if (widget.onNewGame != null) const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: widget.onExit,
                  child: Container(height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(14)), child: Text('خروج', style: plex(14.5, w: FontWeight.w600))),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      const Positioned.fill(child: CustomPaint(painter: TablePainter())),
      Column(children: [
        _header(),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            side = math.min(c.maxWidth, c.maxHeight);
            return Center(
              child: Transform.translate(
                offset: Offset(0, -side * 0.04),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0008)
                    ..rotateX(-0.32)
                    ..scale(0.9, 0.9, 1.0),
                  child: SizedBox(
                    width: side,
                    height: side,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: _panStart,
                      onPanUpdate: _panUpdate,
                      onPanEnd: _panEnd,
                      onPanCancel: _panEnd,
                      child: Stack(fit: StackFit.expand, children: [
                        const RepaintBoundary(child: CustomPaint(painter: BoardArt())),
                        CustomPaint(painter: PiecesPainter(scene)),
                      ]),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
            child: Row(children: [
              _roundBtn(Icons.pause_rounded, _pause),
              const SizedBox(width: 14),
              Expanded(child: _powerBar()),
              const SizedBox(width: 14),
              _roundBtn(Icons.undo_rounded, myTurn ? _undo : null),
            ]),
          ),
        ),
      ]),
      if (over) _overlay(),
    ]);
  }
}
