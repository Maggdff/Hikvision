import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../carrom/carrom_game.dart';
import '../carrom/carrom_painter.dart';
import '../carrom/carrom_physics.dart';
import '../carrom/carrom_projection.dart';
import '../core/colors.dart';
import 'widgets.dart';

/// الكاروم — لعبة ضد البوت على لوحة مائلة ثلاثية الأبعاد.
/// السحب على الضارب يحرّكه على الخط، والسحب في أي مكان آخر للخلف يصوّب ويحدّد القوة، والإفلات يطلق الضربة.
class CarromScreen extends StatefulWidget {
  final String humanName;
  const CarromScreen({super.key, this.humanName = 'أنت'});
  @override
  State<CarromScreen> createState() => _CarromScreenState();
}

enum _Drag { none, striker, aim }

class _Tick extends ChangeNotifier {
  void bump() => notifyListeners();
}

class _CarromScreenState extends State<CarromScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final CarromGame game;
  late final Ticker _ticker;
  final _tick = _Tick();
  Duration _last = Duration.zero;

  _Drag _drag = _Drag.none;
  Offset? _aimStart; // بوحدات اللوحة
  BoardProjection? _proj;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    game = CarromGame(humanName: widget.humanName);
    game.onEvent = _onEvent;
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) game.paused = true;
  }

  void _onEvent(CarromEvent e) {
    switch (e.type) {
      case CarromEventType.shot:
        HapticFeedback.mediumImpact();
      case CarromEventType.pocket:
      case CarromEventType.queen:
        HapticFeedback.heavyImpact();
      case CarromEventType.foul:
        HapticFeedback.vibrate();
      case CarromEventType.hit:
        if (e.strength > 700) HapticFeedback.selectionClick();
      default:
        break;
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _last == Duration.zero ? 0.016 : (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    game.update(dt);
    _tick.bump();
  }

  // ───────── اللمس ─────────

  Offset? _toBoard(Offset local) {
    final p = _proj;
    if (p == null) return null;
    final f = p.unproject(local.dx, local.dy);
    if (f == null) return null;
    return Offset(f.$1 / p.s * kTotal - kFrame, f.$2 / p.s * kTotal - kFrame);
  }

  void _panStart(DragStartDetails d) {
    if (game.phase != CarromPhase.aiming || !game.isHumanTurn || game.paused) return;
    final b = _toBoard(d.localPosition);
    if (b == null) return;
    final st = game.world.striker;
    if ((b - Offset(st.x, st.y)).distance < 90) {
      _drag = _Drag.striker;
      game.cancelAim();
    } else {
      _drag = _Drag.aim;
      _aimStart = b;
    }
  }

  void _panUpdate(DragUpdateDetails d) {
    final b = _toBoard(d.localPosition);
    if (b == null) return;
    if (_drag == _Drag.striker) {
      game.setStrikerX(b.dx);
    } else if (_drag == _Drag.aim && _aimStart != null) {
      final v = _aimStart! - b; // سحب للخلف = اتجاه الضربة
      final len = v.distance;
      if (len > 8) game.setAim(v.dx, v.dy, (len - 8) / 260);
    }
  }

  void _panEnd(DragEndDetails d) {
    if (_drag == _Drag.aim) {
      if (game.aiming && game.aimPower > 0.04) {
        if (!game.fire()) toast(context, 'لا يمكن وضع الضارب فوق قرص — حرّكه أولاً');
      }
      game.cancelAim();
    }
    _drag = _Drag.none;
    _aimStart = null;
  }

  // ───────── الواجهة ─────────

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: C.ink,
        appBar: AppBar(
          backgroundColor: C.ink,
          elevation: 0,
          iconTheme: const IconThemeData(color: C.cream),
          title: Text('الكاروم', style: kufi(18)),
          actions: [
            AnimatedBuilder(
              animation: _tick,
              builder: (_, __) => IconButton(
                tooltip: 'تراجع',
                onPressed: game.canUndo ? () => setState(game.undo) : null,
                icon: Icon(Icons.undo_rounded, color: game.canUndo ? C.cream : C.muted),
              ),
            ),
            IconButton(
              tooltip: 'إعادة',
              onPressed: () => setState(game.restart),
              icon: const Icon(Icons.refresh_rounded, color: C.cream),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(children: [
            AnimatedBuilder(animation: _tick, builder: (_, __) => _playerBar(1)),
            Expanded(child: _board()),
            AnimatedBuilder(animation: _tick, builder: (_, __) => _playerBar(0)),
            Padding(
              padding: const EdgeInsets.only(bottom: 8, top: 2),
              child: Text('اسحب الضارب لتحريكه • اسحب للخلف للتصويب • أفلت للإطلاق', style: plex(11.5, color: C.muted)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _board() {
    return LayoutBuilder(builder: (context, box) {
      final proj = BoardProjection.fit(box.maxWidth, box.maxHeight);
      _proj = proj;
      final s = proj.s;
      return Stack(children: [
        const Positioned.fill(child: CustomPaint(painter: CarromTablePainter())),
        Center(
          child: SizedBox(
            width: proj.width,
            height: proj.height,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: _panStart,
              onPanUpdate: _panUpdate,
              onPanEnd: _panEnd,
              onPanCancel: () => _panEnd(DragEndDetails()),
              child: Stack(clipBehavior: Clip.none, children: [
                CustomPaint(size: Size(proj.width, proj.height), painter: CarromShadowPainter(proj)),
                IgnorePointer(
                  child: Transform(
                    transform: Matrix4.fromList(proj.toMatrix4()),
                    child: SizedBox(
                      width: s,
                      height: s,
                      child: Stack(children: [
                        RepaintBoundary(child: CustomPaint(size: Size(s, s), painter: CarromBoardPainter())),
                        CustomPaint(size: Size(s, s), painter: CarromDiscsPainter(game, _tick)),
                      ]),
                    ),
                  ),
                ),
                Positioned.fill(child: AnimatedBuilder(animation: _tick, builder: (_, __) => _overlay())),
              ]),
            ),
          ),
        ),
      ]);
    });
  }

  Widget _overlay() {
    if (game.phase == CarromPhase.gameOver) {
      final won = game.winner == 0;
      return Container(
        color: Colors.black54,
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(won ? 'فزت! 🎉' : 'فاز الخصم', style: kufi(30, color: won ? C.amber : C.cream)),
          const SizedBox(height: 6),
          Text('${game.score(0)} - ${game.score(1)}', style: plex(18, color: C.cream)),
          const SizedBox(height: 16),
          _restartButton(),
        ]),
      );
    }
    final b = game.banner;
    if (b == null) return const SizedBox.shrink();
    return Align(
      alignment: const Alignment(0, -.1),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.amber)),
        child: Text(b, style: kufi(15, color: C.amber)),
      ),
    );
  }

  Widget _restartButton() => GestureDetector(
        onTap: () => setState(game.restart),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
          decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(14)),
          child: Text('العب مجدداً', style: plex(14, w: FontWeight.w700, color: C.onAmber)),
        ),
      );

  Widget _playerBar(int i) {
    final p = game.players[i];
    final active = game.turn == i && game.phase != CarromPhase.gameOver;
    final isWhite = p.color == DiscKind.white;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: active ? C.amber : C.line, width: active ? 1.6 : 1),
      ),
      child: Row(children: [
        ClipOval(child: SizedBox(width: 40, height: 40, child: CustomPaint(painter: CartoonAvatarPainter(female: i == 1)))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: plex(14, w: FontWeight.w600)),
            const SizedBox(height: 3),
            Row(children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isWhite ? const Color(0xFFF3E9D6) : const Color(0xFF1B1B20),
                  border: Border.all(color: C.muted, width: 1),
                ),
              ),
              const SizedBox(width: 6),
              Text('المتبقي ${game.remaining(i)}', style: plex(11.5, color: C.muted)),
              if (game.queenOwner == i) ...[
                const SizedBox(width: 8),
                const Icon(Icons.star_rounded, size: 14, color: Color(0xFFE5484D)),
              ],
            ]),
          ]),
        ),
        Text('${game.score(i)}', style: kufi(22, color: active ? C.amber : C.cream)),
      ]),
    );
  }
}
