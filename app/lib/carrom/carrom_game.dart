// منطق اللعبة (القواعد/الأدوار/التراجع) — Dart نقي ومفصول عن الواجهة والرسم.
import 'dart:math' as math;

import 'carrom_bot.dart';
import 'carrom_physics.dart';

enum CarromPhase { aiming, rolling, gameOver }

enum CarromEventType { shot, hit, wall, pocket, foul, queen, turn, win, lose }

class CarromEvent {
  final CarromEventType type;
  final double strength;
  const CarromEvent(this.type, [this.strength = 0]);
}

class CarromPlayer {
  final String name;
  final DiscKind color; // black أو white
  final bool bot;
  CarromPlayer(this.name, this.color, {this.bot = false});
}

class _Snap {
  final List<DiscState> discs;
  final List<int> white, black;
  final bool queenPending;
  final int queenOwner;
  final int turn;
  final double strikerX;
  _Snap(this.discs, this.white, this.black, this.queenPending, this.queenOwner, this.turn, this.strikerX);
}

/// قيمة نقاط القرص العادي والملكة.
const int kCoinPoints = 1;
const int kQueenPoints = 3;
const int kCoinsPerColor = 9;

class CarromGame {
  final CarromWorld world = CarromWorld();
  final List<CarromPlayer> players;
  final bool vsBot;
  final CarromBot _bot;

  /// يُستدعى لكل حدث (ضربة/اصطدام/جيب/خطأ...) — للاهتزاز/الصوت في الواجهة.
  void Function(CarromEvent)? onEvent;

  CarromPhase phase = CarromPhase.aiming;
  int turn = 0;
  int? winner;
  bool paused = false;

  /// رسالة عابرة تُعرض فوق اللوحة (مثل «خطأ!»).
  String? banner;
  double bannerLeft = 0;

  // حالة التصويب المشتركة (لاعب بشري أو بوت) — تقرؤها الواجهة للرسم.
  bool aiming = false;
  double aimDx = 0, aimDy = -1, aimPower = 0.6;
  double strikerX = kBoard / 2;

  // الملكة
  bool queenPending = false; // دخلت الجيب وتنتظر التغطية
  int queenOwner = -1; // من غطّاها (-1 لا أحد)

  // الأقراص التي سقطت لكل لون (معرّفاتها)، بترتيب السقوط.
  final List<int> _pocketedWhite = [];
  final List<int> _pocketedBlack = [];

  final List<Disc> _shotPocketed = [];
  bool _strikerFoul = false;
  bool _queenPendingBefore = false;

  final List<_Snap> _history = [];

  // مراحل البوت
  double _botT = 0;
  int _botStage = 0;
  BotShot? _botShot;
  double _botFromX = 0;

  CarromGame({
    required String humanName,
    String opponentName = 'الخصم',
    this.vsBot = true,
    math.Random? random,
    double botSkill = 0.72,
  })  : players = [
          CarromPlayer(humanName, DiscKind.white),
          CarromPlayer(opponentName, DiscKind.black, bot: vsBot),
        ],
        _bot = CarromBot(random ?? math.Random(), skill: botSkill) {
    _prepareTurn();
  }

  // ───────── استعلامات ─────────

  CarromPlayer get current => players[turn];
  bool get isHumanTurn => !current.bot;
  double get baseY => turn == 0 ? kBaseY : kBaseYTop;

  List<int> _pocketedOf(DiscKind c) => c == DiscKind.white ? _pocketedWhite : _pocketedBlack;
  int pocketedCount(int player) => _pocketedOf(players[player].color).length;
  int remaining(int player) => kCoinsPerColor - pocketedCount(player);

  /// النقاط: كل قرص من لونك دخل الجيب (بيد أي لاعب) + الملكة إن غطّيتها.
  int score(int player) => pocketedCount(player) * kCoinPoints + (queenOwner == player ? kQueenPoints : 0);

  bool get strikerValid => world.canPlaceStriker(strikerX, baseY);
  bool get canUndo {
    if (phase != CarromPhase.aiming || !isHumanTurn || _history.isEmpty) return false;
    return vsBot ? _history.any((s) => s.turn == 0) : true;
  }

  // ───────── إدخال اللاعب ─────────

  void setStrikerX(double x) {
    if (phase != CarromPhase.aiming || !isHumanTurn || paused) return;
    strikerX = x.clamp(kBaseX0, kBaseX1).toDouble();
    world.placeStriker(strikerX, baseY);
  }

  /// يحدّد التصويب أثناء السحب (اتجاه الضربة وقوتها 0..1).
  void setAim(double dx, double dy, double power) {
    if (phase != CarromPhase.aiming || !isHumanTurn || paused) return;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-6) return;
    aiming = true;
    aimDx = dx / len;
    aimDy = dy / len;
    aimPower = power.clamp(0.0, 1.0).toDouble();
  }

  void cancelAim() {
    aiming = false;
  }

  /// يطلق الضربة من حالة التصويب الحالية. يعيد false إن لم تنفَّذ.
  bool fire() {
    if (phase != CarromPhase.aiming || !isHumanTurn || paused || !aiming) return false;
    if (!strikerValid) return false;
    return _launch(aimDx, aimDy, aimPower);
  }

  bool _launch(double dx, double dy, double power) {
    _history.add(_Snap(world.capture(), List.of(_pocketedWhite), List.of(_pocketedBlack), queenPending, queenOwner, turn, strikerX));
    if (_history.length > 40) _history.removeAt(0);
    _shotPocketed.clear();
    _strikerFoul = false;
    _queenPendingBefore = queenPending;
    world.placeStriker(strikerX, baseY);
    world.strikerGhost = false;
    world.shoot(dx, dy, power);
    phase = CarromPhase.rolling;
    aiming = false;
    _emit(CarromEvent(CarromEventType.shot, power));
    return true;
  }

  // ───────── التراجع ─────────

  void undo() {
    if (!canUndo) return;
    _Snap? target;
    if (vsBot) {
      while (_history.isNotEmpty) {
        final s = _history.removeLast();
        if (s.turn == 0) {
          target = s;
          break;
        }
      }
    } else {
      target = _history.removeLast();
    }
    if (target == null) return;
    world.restore(target.discs);
    _pocketedWhite
      ..clear()
      ..addAll(target.white);
    _pocketedBlack
      ..clear()
      ..addAll(target.black);
    queenPending = target.queenPending;
    queenOwner = target.queenOwner;
    turn = target.turn;
    strikerX = target.strikerX;
    phase = CarromPhase.aiming;
    world.strikerGhost = true;
    winner = null;
    aiming = false;
    _botStage = 0;
    _botT = 0;
    world.placeStriker(strikerX, baseY);
  }

  // ───────── الحلقة الزمنية ─────────

  void update(double dt) {
    if (paused) return;
    if (bannerLeft > 0) {
      bannerLeft -= dt;
      if (bannerLeft <= 0) banner = null;
    }
    world.update(dt);
    for (final e in world.drainEvents()) {
      switch (e.type) {
        case PhysEventType.pocket:
          final d = e.disc!;
          if (d.kind == DiscKind.striker) {
            _strikerFoul = true;
          } else {
            _shotPocketed.add(d);
          }
          _emit(const CarromEvent(CarromEventType.pocket));
        case PhysEventType.hitDisc:
          _emit(CarromEvent(CarromEventType.hit, e.strength));
        case PhysEventType.hitWall:
          _emit(CarromEvent(CarromEventType.wall, e.strength));
      }
    }
    if (phase == CarromPhase.rolling) {
      if (!world.moving && !world.sinking) _resolveShot();
    } else if (phase == CarromPhase.aiming && current.bot) {
      _botUpdate(dt);
    }
  }

  // ───────── البوت ─────────

  void _botUpdate(double dt) {
    _botT += dt;
    switch (_botStage) {
      case 0: // تفكير
        if (_botT >= 0.9) {
          _botShot = _bot.plan(world, color: current.color, baseY: baseY, queenAllowed: !queenPending);
          _botFromX = strikerX;
          _botStage = 1;
          _botT = 0;
        }
      case 1: // تحريك الضارب إلى موضعه
        final s = _botShot!;
        final k = (_botT / 0.55).clamp(0.0, 1.0).toDouble();
        final e = k * k * (3 - 2 * k);
        strikerX = _botFromX + (s.x - _botFromX) * e;
        world.placeStriker(strikerX, baseY);
        if (k >= 1) {
          _botStage = 2;
          _botT = 0;
          aiming = true;
          aimDx = s.dx;
          aimDy = s.dy;
          aimPower = 0.0;
        }
      case 2: // إظهار التصويب وتعبئة القوة
        final s = _botShot!;
        final k = (_botT / 0.7).clamp(0.0, 1.0).toDouble();
        aimPower = s.power * k;
        if (k >= 1) {
          _botStage = 0;
          _botT = 0;
          _launch(s.dx, s.dy, s.power);
        }
    }
  }

  // ───────── حل الدور ─────────

  void _resolveShot() {
    final me = turn;
    final p = players[me];
    final mine = _pocketedOf(p.color);
    String? msg;
    var keepTurn = false;

    if (_strikerFoul) {
      // خطأ: يعود كل ما سقط في هذه الضربة + قرص عقوبة من أقراصك المسجّلة.
      for (final d in _shotPocketed) {
        world.returnToCenter(d);
      }
      if (_queenPendingBefore) {
        final q = world.discs.firstWhere((d) => d.kind == DiscKind.queen);
        if (q.pocketed) world.returnToCenter(q);
      }
      queenPending = false;
      if (mine.isNotEmpty) {
        final d = world.byId(mine.removeLast());
        if (d != null) world.returnToCenter(d);
      }
      msg = 'خطأ! دخل القرص الضارب';
      _emit(const CarromEvent(CarromEventType.foul));
    } else {
      var own = 0;
      var queenIn = false;
      for (final d in _shotPocketed) {
        if (d.kind == DiscKind.queen) {
          queenIn = true;
        } else {
          _pocketedOf(d.kind).add(d.id);
          if (d.kind == p.color) own++;
        }
      }
      if (queenIn) {
        if (own > 0) {
          queenOwner = me;
          msg = 'الملكة! +$kQueenPoints';
          _emit(const CarromEvent(CarromEventType.queen));
        } else {
          queenPending = true;
          keepTurn = true;
          msg = 'الملكة — غطِّها بقرص من لونك';
        }
      } else if (queenPending) {
        final q = world.discs.firstWhere((d) => d.kind == DiscKind.queen);
        if (own > 0) {
          queenOwner = me;
          msg = 'تمت تغطية الملكة! +$kQueenPoints';
          _emit(const CarromEvent(CarromEventType.queen));
        } else {
          world.returnToCenter(q);
          msg = 'لم تُغطَّ الملكة';
        }
        queenPending = false;
      }
      // آخر قرص قبل الملكة: يعود (قاعدة الفوز).
      var lastCoinReturned = false;
      if (mine.length == kCoinsPerColor && queenOwner == -1) {
        final d = world.byId(mine.removeLast());
        if (d != null) world.returnToCenter(d);
        lastCoinReturned = true;
        keepTurn = false;
        msg = 'الملكة أولاً! عاد آخر قرص';
      }
      if (own > 0 && !lastCoinReturned) keepTurn = true;
      if (keepTurn && msg == null && own > 0) msg = '+$own';
    }

    // نهاية اللعبة: انتهى لون كامل وتمت الملكة.
    for (var i = 0; i < players.length; i++) {
      if (pocketedCount(i) == kCoinsPerColor && queenOwner != -1) {
        winner = i;
      }
    }
    if (winner != null) {
      phase = CarromPhase.gameOver;
      aiming = false;
      world.striker.pocketed = true;
      world.striker.sink = 1;
      _emit(CarromEvent(players[winner!].bot ? CarromEventType.lose : CarromEventType.win));
      return;
    }

    if (!keepTurn || _strikerFoul) {
      turn = 1 - turn;
      _emit(const CarromEvent(CarromEventType.turn));
    }
    if (msg != null) _showBanner(msg);
    _prepareTurn();
  }

  void _prepareTurn() {
    phase = CarromPhase.aiming;
    aiming = false;
    aimPower = 0.6;
    aimDx = 0;
    aimDy = turn == 0 ? -1 : 1;
    _botStage = 0;
    _botT = 0;
    world.strikerGhost = true;
    final x = world.nearestValidStrikerX(kBoard / 2, baseY);
    strikerX = x ?? kBoard / 2;
    world.placeStriker(strikerX, baseY);
  }

  void _showBanner(String m) {
    banner = m;
    bannerLeft = 1.8;
  }

  void _emit(CarromEvent e) => onEvent?.call(e);

  // ───────── إعادة ─────────

  void restart() {
    world.reset();
    _pocketedWhite.clear();
    _pocketedBlack.clear();
    _shotPocketed.clear();
    _history.clear();
    queenPending = false;
    queenOwner = -1;
    winner = null;
    turn = 0;
    paused = false;
    banner = null;
    bannerLeft = 0;
    _prepareTurn();
  }
}
