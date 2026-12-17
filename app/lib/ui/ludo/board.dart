import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/colors.dart';
import '../../core/profiles.dart';
import '../widgets.dart';
import 'geo.dart';
import '../tabletop/view.dart';
import '../tabletop/models.dart';

const _tokenAsset = <String>['assets/ludo/token_red.png', 'assets/ludo/token_green.png', 'assets/ludo/token_yellow.png', 'assets/ludo/token_blue.png'];
const _pigments = [0xFFE53935,0xFF2EBF4F,0xFFFFC107,0xFF1E88FF];
final _ludoColors = _pigments.map(Color.new).toList(growable:false);

class _Cap {
  final int by, piece;
  final Offset base;
  const _Cap(this.by, this.piece, this.base);
}

class _Anim {
  final int by, piece;
  final List<Offset> pts;
  final List<_Cap> caps;
  final int moveMs, capMs;
  const _Anim(this.by, this.piece, this.pts, this.caps, this.moveMs, this.capMs);
  int get total => moveMs + capMs;

  /// موضع القطعة المتحركة ورفعها (بوحدات الخلية) عند الزمن [ms].
  (Offset, double) at(double ms) {
    final n = pts.length - 1;
    final tm = (ms / moveMs).clamp(0.0, 1.0);
    final f = tm * n;
    final idx = math.min(f.floor(), n - 1);
    final frac = f - idx;
    final o = Offset.lerp(pts[idx], pts[idx + 1], Curves.easeInOut.transform(frac))!;
    return (o, math.sin(frac * math.pi) * .5);
  }

  /// موضع قطعة مأكولة: تبقى مكانها ثم تطير إلى قاعدتها.
  (Offset, double) capAt(double ms, _Cap c) {
    if (ms < moveMs || capMs == 0) return (pts.last, 0);
    final u = ((ms - moveMs) / capMs).clamp(0.0, 1.0);
    return (Offset.lerp(pts.last, c.base, Curves.easeIn.transform(u))!, math.sin(u * math.pi) * 1.1);
  }
}

class _Tok {
  final int seat, piece, color, p;
  Offset o;
  final double lift;
  final bool moving;
  double scale = 1;
  _Tok(this.seat, this.piece, this.color, this.p, this.o, this.lift, this.moving);
}

/// شاشة لودو: لوحة ضخمة بمنظور ثلاثي الأبعاد، نرد كبير، قطع تقفز خانة خانة وتُؤكل بحركة طيران.
/// كل القواعد على الخادم؛ هنا عرض وإدخال فقط (الرمي، اختيار القطعة).
class LudoBoard extends StatefulWidget {
  final Map board;
  final String me;
  final int secondsLeft;
  final bool busy;
  final Future<void> Function() onRoll;
  final Future<void> Function(int piece) onMove;
  final Future<void> Function() onResign;
  final VoidCallback onExit;
  final VoidCallback? onNewGame;
  const LudoBoard({
    super.key,
    required this.board,
    required this.me,
    required this.secondsLeft,
    required this.busy,
    required this.onRoll,
    required this.onMove,
    required this.onResign,
    required this.onExit,
    this.onNewGame,
  });

  @override
  State<LudoBoard> createState() => _LudoBoardState();
}

class _LudoBoardState extends State<LudoBoard> with TickerProviderStateMixin {
  late final AnimationController moveCtl = AnimationController(vsync: this);
  late final AnimationController rollCtl = AnimationController(vsync: this, duration: const Duration(milliseconds: 850));
  late final AnimationController pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);
  late final AnimationController spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat();

  int seenMove = 0, seenRoll = 0;
  _Anim? anim;
  bool waiting = false, sending = false;
  Timer? autoTimer;

  Map get b => widget.board;
  List<String> get players => (b['players'] as List).cast<String>();
  List<int> get colors => (b['colors'] as List).map((e) => (e as num).toInt()).toList();
  List<List<int>> get pos => (b['pos'] as List).map((r) => (r as List).map((e) => (e as num).toInt()).toList()).toList();
  int get you => (b['you'] as num?)?.toInt() ?? -1;
  int get turn => (b['turn'] as num?)?.toInt() ?? 0;
  int? get dice => (b['dice'] as num?)?.toInt();
  bool get over => b['over'] != null;
  bool get canRoll => b['canRoll'] == true && !sending && anim == null;
  List<int> get legal => ((b['legal'] ?? const []) as List).map((e) => (e as num).toInt()).toList();
  bool get rolling => waiting || rollCtl.isAnimating;

  String _name(String uid) => uid == widget.me ? 'أنت' : (Profiles.peek(uid)?.name ?? '...');

  @override
  void initState() {
    super.initState();
    seenMove = ((b['last'] as Map?)?['seq'] as num?)?.toInt() ?? 0;
    seenRoll = ((b['roll'] as Map?)?['seq'] as num?)?.toInt() ?? 0;
    rollCtl.addListener(() { if (mounted) setState(() {}); });
    _maybeAuto();
  }

  @override
  void didUpdateWidget(covariant LudoBoard old) {
    super.didUpdateWidget(old);
    final roll = b['roll'] as Map?;
    if (roll != null) {
      final seq = (roll['seq'] as num).toInt();
      if (seq > seenRoll) {
        seenRoll = seq;
        waiting = false;
        rollCtl.forward(from: 0);
        HapticFeedback.lightImpact();
      }
    }
    final last = b['last'] as Map?;
    if (last != null) {
      final seq = (last['seq'] as num).toInt();
      if (seq > seenMove) {
        seenMove = seq;
        _startMove(last);
      }
    }
    _maybeAuto();
  }

  @override
  void dispose() {
    autoTimer?.cancel();
    moveCtl.dispose();
    rollCtl.dispose();
    pulse.dispose();
    spin.dispose();
    super.dispose();
  }

  // ---------- الحركة ----------

  void _startMove(Map last) {
    final by = (last['by'] as num).toInt();
    final piece = (last['piece'] as num).toInt();
    final from = (last['from'] as num).toInt();
    final to = (last['to'] as num).toInt();
    final color = colors[by];
    final steps = from < 0 ? <int>[-1, 0] : <int>[for (var p = from; p <= to; p++) p];
    final pts = [for (final p in steps) ludoPos(color, piece, p)];
    final caps = <_Cap>[
      for (final c in ((last['captured'] ?? const []) as List).cast<Map>())
        _Cap((c['by'] as num).toInt(), (c['piece'] as num).toInt(), ludoPos(colors[(c['by'] as num).toInt()], (c['piece'] as num).toInt(), -1)),
    ];
    final moveMs = math.max(520, (pts.length - 1) * 230);
    final a = _Anim(by, piece, pts, caps, moveMs, caps.isEmpty ? 0 : 600);
    anim = a;
    moveCtl.duration = Duration(milliseconds: a.total);
    moveCtl.forward(from: 0).whenComplete(() {
      if (mounted && identical(anim, a)) setState(() => anim = null);
      _maybeAuto();
    });
  }

  /// قطعة وحيدة قابلة للتحريك: تُحرَّك تلقائيًا بعد لحظة (كباقي ألعاب لودو).
  void _maybeAuto() {
    autoTimer?.cancel();
    final l = legal;
    if (over || you < 0 || you != turn || dice == null || l.length != 1) return;
    final key = (b['roll'] as Map?)?['seq'];
    autoTimer = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted || anim != null || over) return;
      if ((b['roll'] as Map?)?['seq'] != key || legal.length != 1) return;
      _move(legal.first);
    });
  }

  Future<void> _move(int piece) async {
    if (sending || anim != null || !legal.contains(piece)) return;
    autoTimer?.cancel();
    setState(() => sending = true);
    HapticFeedback.selectionClick();
    try {
      await widget.onMove(piece);
    } catch (_) {}
    if (mounted) setState(() => sending = false);
  }

  Future<void> _roll() async {
    if (!canRoll || rolling) return;
    setState(() { sending = true; waiting = true; });
    HapticFeedback.mediumImpact();
    try {
      await widget.onRoll();
    } catch (_) {}
    if (mounted) setState(() { sending = false; waiting = false; });
  }

  Future<void> _pause() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: C.surface,
          title: Text('إيقاف مؤقت', style: kufi(17)),
          content: Text('الوقت يستمر للاعبين الآخرين. يمكنك المتابعة أو الانسحاب أو الخروج.', style: plex(13, color: C.muted)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('متابعة', style: plex(14, w: FontWeight.w600, color: C.amber))),
            if (!over && you >= 0)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  widget.onResign();
                },
                child: Text('انسحاب', style: plex(14, color: C.red)),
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

  // ---------- اللوحة والقطع ----------

  List<_Tok> _toks() {
    final ps = pos;
    final cs = colors;
    final ms = moveCtl.value * (anim?.total ?? 1);
    final out = <_Tok>[];
    for (var i = 0; i < players.length; i++) {
      for (var k = 0; k < 4; k++) {
        final p = ps[i][k];
        var o = ludoPos(cs[i], k, p);
        var lift = 0.0;
        var moving = false;
        final a = anim;
        if (a != null) {
          if (a.by == i && a.piece == k) {
            final r = a.at(ms);
            o = r.$1;
            lift = r.$2;
            moving = true;
          } else {
            for (final c in a.caps) {
              if (c.by == i && c.piece == k) {
                final r = a.capAt(ms, c);
                o = r.$1;
                lift = r.$2;
                moving = true;
              }
            }
          }
        }
        out.add(_Tok(i, k, cs[i], p, o, lift, moving));
      }
    }
    // قطع كثيرة في خانة واحدة: تُرصّ حول المركز بحجم أصغر
    final groups = <String, List<_Tok>>{};
    for (final t in out) {
      if (t.moving || t.p < 0 || t.p >= kLudoHome) continue;
      groups.putIfAbsent('${(t.o.dx * 10).round()}_${(t.o.dy * 10).round()}', () => []).add(t);
    }
    for (final g in groups.values) {
      if (g.length < 2) continue;
      for (var j = 0; j < g.length; j++) {
        final ang = -math.pi / 2 + j * 2 * math.pi / g.length;
        g[j].o = g[j].o + Offset(math.cos(ang), math.sin(ang)) * (g.length == 2 ? .2 : .26);
        g[j].scale = g.length > 2 ? .74 : .82;
      }
    }
    out.sort((a, c) {
      if (a.moving != c.moving) return a.moving ? 1 : -1;
      return a.o.dy.compareTo(c.o.dy);
    });
    return out;
  }

  Widget _boardStack(double side) {
    final cell = side / 15;
    final l = legal;
    final canPick = you >= 0 && you == turn && dice != null && !over && anim == null;
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(side * .03),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: .65), blurRadius: side * .08, offset: Offset(0, side * .04)),
              BoxShadow(color: _ludoColors[colors.isEmpty ? 0 : colors[math.min(turn, colors.length - 1)]].withValues(alpha: .35), blurRadius: side * .06),
            ],
          ),
          child: ClipRRect(borderRadius: BorderRadius.circular(side * .03), child: Image.asset('assets/ludo/board.webp', fit: BoxFit.fill, filterQuality: FilterQuality.medium)),
        ),
      ),
      AnimatedBuilder(
        animation: Listenable.merge([moveCtl, pulse]),
        builder: (_, __) {
          final toks = _toks();
          final size = cell * 1.18;
          return Stack(clipBehavior: Clip.none, children: [
            // وجهات الحركة الممكنة
            if (canPick)
              for (final k in l)
                () {
                  final p = pos[you][k];
                  final d = ludoPos(colors[you], k, p < 0 ? 0 : p + dice!);
                  final col = _ludoColors[colors[you]];
                  final s = cell * (.8 + .12 * pulse.value);
                  return Positioned(
                    left: d.dx * cell - s / 2,
                    top: d.dy * cell - s / 2,
                    width: s,
                    height: s,
                    child: IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: col.withValues(alpha: .28),
                          border: Border.all(color: Colors.white.withValues(alpha: .65 + .3 * pulse.value), width: 2.4),
                        ),
                      ),
                    ),
                  );
                }(),
            for (final t in toks) _token(t, cell, size, canPick && t.seat == you && l.contains(t.piece)),
          ]);
        },
      ),
    ]);
  }

  Widget _token(_Tok t, double cell, double size, bool movable) {
    final s = size * t.scale * (t.moving ? 1.14 : 1);
    final bob = movable ? pulse.value * cell * .16 : 0.0;
    final lift = t.lift * cell;
    return Positioned(
      key: ValueKey('tok-${t.seat}-${t.piece}'),
      left: t.o.dx * cell - s / 2,
      top: t.o.dy * cell - s * .62 - lift - bob,
      width: s,
      height: s,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: movable ? () => _move(t.piece) : null,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          // ظل على الأرض
          Positioned(
            left: s * .16, right: s * .16, bottom: -s * .02 - lift - bob,
            height: s * .22,
            child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: .38), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .3), blurRadius: s * .12)])),
          ),
          if (movable)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: .55 + .35 * pulse.value), blurRadius: s * .36, spreadRadius: s * .04)]),
              ),
            ),
          SizedBox.square(dimension:s,child:TableObject(
            TableModels.token(_pigments[t.color]),
            pitch:t.moving ? 0.45:.29,
            flat:Image.asset(_tokenAsset[t.color], width: s, height: s, filterQuality: FilterQuality.medium))),
        ]),
      ),
    );
  }

  // ---------- العناصر ----------

  Widget _chip(int color) {
    final i = colors.indexOf(color);
    if (i < 0) return const SizedBox.shrink();
    final uid = players[i];
    final col = _ludoColors[color];
    final turnNow = !over && turn == i;
    final out = (b['out'] as List)[i] == true;
    final home = pos[i].where((p) => p == kLudoHome).length;
    return Opacity(
      opacity: out ? .45 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 5, 9, 5),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .4),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: turnNow ? col : col.withValues(alpha: .4), width: turnNow ? 2.6 : 1.3),
          boxShadow: turnNow ? [BoxShadow(color: col.withValues(alpha: .7), blurRadius: 16)] : null,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            Avatar(name: Profiles.peek(uid)?.name ?? '', key2: uid, size: 42),
            Positioned(right: -6, bottom: -6, child: Image.asset(_tokenAsset[color], width: 20, height: 20)),
          ]),
          const SizedBox(width: 9),
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 70), child: Text(out ? 'انسحب' : _name(uid), maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(11.5, w: FontWeight.w600, color: Colors.white))),
            const SizedBox(height: 3),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var k = 0; k < 4; k++)
                Container(
                  width: 9, height: 9,
                  margin: const EdgeInsets.only(right: 3),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: k < home ? col : Colors.white12, border: Border.all(color: col.withValues(alpha: .8), width: 1)),
                ),
            ]),
          ]),
        ]),
      ),
    );
  }

  Widget _pill() {
    String t;
    if (over) {
      t = 'انتهت اللعبة';
    } else if (you >= 0 && turn == you) {
      t = 'دورك  •  ${widget.secondsLeft}ث';
    } else {
      t = 'دور ${_name(players[turn])}  •  ${widget.secondsLeft}ث';
    }
    final col = _ludoColors[colors.isEmpty ? 0 : colors[math.min(turn, colors.length - 1)]];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF14102E).withValues(alpha: .9),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: col, width: 1.8),
        boxShadow: [BoxShadow(color: col.withValues(alpha: .4), blurRadius: 12)],
      ),
      child: Directionality(textDirection: TextDirection.rtl, child: Text(t, textAlign: TextAlign.center, style: kufi(14.5, w: FontWeight.w700, color: Colors.white))),
    );
  }

  Widget _diceView() {
    final pending = dice;
    final r = b['roll'] as Map?;
    final value = pending ?? (r?['value'] as num?)?.toInt();
    final mine = you >= 0 && you == turn && !over;
    final glow = _ludoColors[colors.isEmpty ? 0 : colors[math.min(turn, colors.length - 1)]];
    Widget img;
    if (rolling) {
      final ang = waiting ? spin.value * 2 * math.pi : rollCtl.value * 4 * math.pi;
      final shake = math.sin(rollCtl.value * math.pi * 6) * 6;
      img = Transform.translate(offset: Offset(shake, -math.sin(rollCtl.value * math.pi) * 14), child: Transform.rotate(angle: ang, child: Image.asset('assets/ludo/dice_rolling.webp', width: 96, height: 96)));
    } else if (value != null && value >= 1 && value <= 6) {
      img = Image.asset('assets/ludo/dice_$value.png', width: 96, height: 96);
    } else {
      img = Image.asset('assets/ludo/dice_rolling.webp', width: 96, height: 96);
    }
    if(TableGraphics.enabled.value){
      img=waiting?AnimatedBuilder(animation:spin,
        builder:(_,__)=>RollingDie(value:value,rolling:true,waiting:true,progress:spin.value)):
        RollingDie(value:value,rolling:rolling,progress:rollCtl.value);
    }
    final active = canRoll && mine && !rolling;
    return GestureDetector(
      onTap: active ? _roll : null,
      child: AnimatedBuilder(
        animation: pulse,
        builder: (_, child) => Transform.scale(
          scale: active ? 1 + .07 * pulse.value : 1,
          child: Container(
            width: 112, height: 112,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [glow.withValues(alpha: active ? .55 : .22), Colors.transparent]),
              boxShadow: active ? [BoxShadow(color: glow.withValues(alpha: .6), blurRadius: 24 + 10 * pulse.value)] : null,
            ),
            child: child,
          ),
        ),
        child: img,
      ),
    );
  }

  String _hint() {
    if (over) return 'انتهت اللعبة';
    if (you < 0) return 'أنت تشاهد اللعبة';
    if (rolling) return '...';
    if (you == turn) {
      if (dice == null) return 'دورك — اضغط النرد';
      return legal.length > 1 ? 'اختر قطعة لتحريكها' : 'جارٍ التحريك…';
    }
    final roll = b['roll'] as Map?;
    if (roll != null && roll['skipped'] == true && (roll['by'] as num).toInt() != you) {
      return '${_name(players[(roll['by'] as num).toInt()])} رمى ${roll['value']} بلا حركة';
    }
    return 'دور ${_name(players[turn])}';
  }

  Widget _roundBtn(IconData icon, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 48, height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: .4),
            border: Border.all(color: const Color(0xFFE0A93B), width: 1.8),
          ),
          child: Icon(icon, color: Colors.white, size: 26),
        ),
      );

  Widget _overlay() {
    final w = b['winnerUid'] as String?;
    final ps = pos;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: .66),
        alignment: Alignment.center,
        child: Container(
          width: 300,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFF1B1440),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE0A93B), width: 2.4),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(w == null ? 'انتهت اللعبة' : (w == widget.me ? 'فزت! 🎉' : 'فاز ${_name(w)}'), style: kufi(24, w: FontWeight.w800, color: const Color(0xFFFFD34D))),
            const SizedBox(height: 14),
            for (var i = 0; i < players.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Image.asset(_tokenAsset[colors[i]], width: 26, height: 26),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_name(players[i]), style: plex(14, color: Colors.white))),
                  Text('${ps[i].where((p) => p == kLudoHome).length}/4', style: kufi(17, color: Colors.white)),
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

  Widget _corner(int color, Alignment al) => Expanded(child: Align(alignment: al, child: FittedBox(fit: BoxFit.scaleDown, alignment: al, child: _chip(color))));

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.25), radius: 1.15, colors: [Color(0xFF3E2C86), Color(0xFF1B1347), Color(0xFF0A0722)])))),
      SafeArea(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Column(children: [
                Row(children: [_corner(3, Alignment.centerLeft), _corner(0, Alignment.centerRight)]),
                const SizedBox(height: 8),
                _pill(),
              ]),
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, c) {
                final side = math.max(120.0, math.min(c.maxWidth - 6, c.maxHeight));
                return Center(
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0006)
                      ..rotateX(-0.2),
                    child: SizedBox(width: side, height: side, child: _boardStack(side)),
                  ),
                );
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                _corner(2, Alignment.centerLeft),
                _diceView(),
                _corner(1, Alignment.centerRight),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
              child: Row(children: [
                _roundBtn(Icons.pause_rounded, _pause),
                Expanded(child: Directionality(textDirection: TextDirection.rtl, child: Text(_hint(), textAlign: TextAlign.center, style: kufi(15, w: FontWeight.w700, color: Colors.white)))),
                const SizedBox(width: 48),
              ]),
            ),
          ]),
        ),
      ),
      if (over) _overlay(),
    ]);
  }
}
