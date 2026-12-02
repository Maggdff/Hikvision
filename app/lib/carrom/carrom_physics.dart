// محرك فيزياء الكاروم — Dart نقي بلا أي اعتماد على Flutter (قابل للاختبار بسهولة).
//
// نظام الإحداثيات: لوحة مربعة 1000×1000 وحدة، المحور y لأسفل. الجيوب في الزوايا الأربع.
// كل الأطوال/السرعات بهذه الوحدات (السرعة = وحدة/ثانية).
import 'dart:math' as math;

const double kBoard = 1000;
const double kCoinR = 24;
const double kStrikerR = 30;

/// مركز الحفرة بالنسبة للزاوية، ونصف القطر المرئي، ومسافة سقوط القرص (مركز القرص ↔ مركز الحفرة).
const double kPocketInset = 34;
const double kPocketVisR = 44;
const double kPocketCatch = 40;

/// خط الضرب السفلي (للاعب الأول) والعلوي (للاعب الثاني)، ونطاق x المسموح لمركز القرص الضارب.
const double kBaseY = 832;
const double kBaseYTop = kBoard - kBaseY;
const double kBaseX0 = 168;
const double kBaseX1 = kBoard - kBaseX0;

/// احتكاك: تخميد نسبي + تباطؤ ثابت (وحدة/ث²) + سرعة التوقف.
const double kDamp = 0.9;
const double kDecel = 220;
const double kStop = 7;

/// معاملات الارتداد.
const double kWallRest = 0.78;
const double kDiscRest = 0.88;

/// سرعة الضربة: من kMinSpeed (قوة 0) إلى kMaxSpeed (قوة 1).
const double kMinSpeed = 420;
const double kMaxSpeed = 3000;

const double _kStep = 1 / 360; // خطوة المحاكاة الثابتة
const double _kSinkTime = 0.32; // زمن حركة السقوط في الحفرة

enum DiscKind { black, white, queen, striker }

class Disc {
  final int id;
  final DiscKind kind;
  final double r;
  final double mass;
  double x, y, vx = 0, vy = 0;
  bool pocketed = false;
  int pocket = -1;
  double sink = 0; // 0..1 أثناء السقوط

  Disc(this.id, this.kind, this.x, this.y)
      : r = kind == DiscKind.striker ? kStrikerR : kCoinR,
        mass = kind == DiscKind.striker ? 2.0 : 1.0;

  bool get isCoin => kind != DiscKind.striker;
  bool get moving => !pocketed && (vx != 0 || vy != 0);
}

enum PhysEventType { hitDisc, hitWall, pocket }

class PhysEvent {
  final PhysEventType type;
  final double strength; // سرعة الاصطدام العمودية (وحدة/ث)
  final Disc? disc;
  const PhysEvent(this.type, this.strength, [this.disc]);
}

/// نتيجة توقّع مسار الضربة (للخط المنقّط).
class AimResult {
  /// نقاط مسار مركز القرص الضارب (خط مكسور؛ ينكسر عند ارتداده عن الجدار).
  final List<math.Point<double>> path;
  final Disc? hit;
  final math.Point<double>? contact; // مركز الضارب لحظة الاصطدام بقرص
  final math.Point<double>? targetDir; // اتجاه حركة القرص المضروب
  const AimResult(this.path, this.hit, this.contact, this.targetDir);
}

class DiscState {
  final int id;
  final double x, y;
  final bool pocketed;
  const DiscState(this.id, this.x, this.y, this.pocketed);
}

class CarromWorld {
  static final List<math.Point<double>> pockets = [
    const math.Point(kPocketInset, kPocketInset),
    const math.Point(kBoard - kPocketInset, kPocketInset),
    const math.Point(kPocketInset, kBoard - kPocketInset),
    const math.Point(kBoard - kPocketInset, kBoard - kPocketInset),
  ];

  final List<Disc> discs = [];
  final List<PhysEvent> events = [];
  late Disc striker;

  /// true أثناء التصويب: الضارب «شبح» لا يصطدم بالأقراص (يُطفأ لحظة الإطلاق).
  bool strikerGhost = true;
  double _acc = 0;

  CarromWorld() {
    reset();
  }

  Iterable<Disc> get coins => discs.where((d) => d.isCoin);
  Iterable<Disc> get activeCoins => discs.where((d) => d.isCoin && !d.pocketed);

  /// يعيد ترتيب القرص: ملكة بالمركز + 18 قرصاً (9 أبيض و9 أسود) بتناوب لوني.
  void reset() {
    discs.clear();
    events.clear();
    _acc = 0;
    strikerGhost = true;
    striker = Disc(0, DiscKind.striker, kBoard / 2, kBaseY);
    discs.add(striker);
    final c = kBoard / 2;
    final gap = kCoinR * 2 + 0.6;
    var id = 1;
    discs.add(Disc(id++, DiscKind.queen, c, c));
    // نقاط الحلقتين (سداسية متراصّة): 6 داخلية و12 خارجية، مرتّبة بالزاوية.
    final ring = <math.Point<double>>[];
    final inner = <math.Point<double>>[];
    for (var i = 0; i < 6; i++) {
      final a = math.pi / 3 * i;
      inner.add(math.Point(c + gap * math.cos(a), c + gap * math.sin(a)));
    }
    final outer = <MapEntry<double, math.Point<double>>>[];
    for (var i = 0; i < 6; i++) {
      final a = math.pi / 3 * i;
      outer.add(MapEntry(a, math.Point(c + 2 * gap * math.cos(a), c + 2 * gap * math.sin(a))));
      final b = a + math.pi / 6;
      final rr = gap * math.sqrt(3);
      outer.add(MapEntry(b, math.Point(c + rr * math.cos(b), c + rr * math.sin(b))));
    }
    outer.sort((p, q) => p.key.compareTo(q.key));
    ring.addAll(inner);
    ring.addAll(outer.map((e) => e.value));
    for (var i = 0; i < ring.length; i++) {
      // داخلية: أبيض/أسود بالتناوب، خارجية: تناوب مستقل بدءاً بالأسود.
      final isInner = i < 6;
      final k = isInner ? i : i - 6;
      final black = isInner ? k.isOdd : k.isEven;
      discs.add(Disc(id++, black ? DiscKind.black : DiscKind.white, ring[i].x, ring[i].y));
    }
  }

  bool get moving => discs.any((d) => d.moving);
  bool get sinking => discs.any((d) => d.pocketed && d.sink < 1);

  Disc? byId(int id) {
    for (final d in discs) {
      if (d.id == id) return d;
    }
    return null;
  }

  // ───────── التحكم ─────────

  /// يضع القرص الضارب على [x] فوق خط الضرب ذي الارتفاع [y].
  void placeStriker(double x, double y) {
    striker
      ..x = x.clamp(kBaseX0, kBaseX1).toDouble()
      ..y = y
      ..vx = 0
      ..vy = 0
      ..pocketed = false
      ..sink = 0
      ..pocket = -1;
  }

  /// هل يمكن وضع الضارب هنا دون تداخل مع أقراص؟
  bool canPlaceStriker(double x, double y) {
    for (final d in discs) {
      if (d.pocketed || identical(d, striker)) continue;
      final dx = d.x - x, dy = d.y - y;
      final m = d.r + kStrikerR + 1;
      if (dx * dx + dy * dy < m * m) return false;
    }
    return true;
  }

  /// أقرب x صالح لـ [x] على الخط، أو null إن لم يوجد.
  double? nearestValidStrikerX(double x, double y) {
    final base = x.clamp(kBaseX0, kBaseX1).toDouble();
    if (canPlaceStriker(base, y)) return base;
    for (var off = 4.0; off <= kBaseX1 - kBaseX0; off += 4) {
      for (final s in [base + off, base - off]) {
        if (s >= kBaseX0 && s <= kBaseX1 && canPlaceStriker(s, y)) return s;
      }
    }
    return null;
  }

  static double speedForPower(double power) => kMinSpeed + power.clamp(0.0, 1.0) * (kMaxSpeed - kMinSpeed);

  /// يطلق الضارب باتجاه (dx,dy) (لا يُشترط تطبيعه) وبقوة 0..1.
  void shoot(double dx, double dy, double power) {
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-9) return;
    final v = speedForPower(power);
    striker
      ..vx = dx / len * v
      ..vy = dy / len * v;
  }

  // ───────── اللقطات (للتراجع) ─────────

  List<DiscState> capture() => [for (final d in discs) DiscState(d.id, d.x, d.y, d.pocketed)];

  void restore(List<DiscState> s) {
    for (final st in s) {
      final d = byId(st.id)!;
      d
        ..x = st.x
        ..y = st.y
        ..vx = 0
        ..vy = 0
        ..pocketed = st.pocketed
        ..pocket = -1
        ..sink = st.pocketed ? 1 : 0;
    }
    events.clear();
    _acc = 0;
  }

  /// يعيد قرصاً إلى المركز (أو أقرب موضع خالٍ حوله).
  void returnToCenter(Disc d) {
    final c = kBoard / 2;
    d
      ..vx = 0
      ..vy = 0
      ..pocketed = false
      ..sink = 0
      ..pocket = -1;
    bool free(double x, double y) {
      for (final o in discs) {
        if (identical(o, d) || o.pocketed) continue;
        final dx = o.x - x, dy = o.y - y;
        final m = o.r + d.r + 0.5;
        if (dx * dx + dy * dy < m * m) return false;
      }
      return true;
    }

    if (free(c, c)) {
      d
        ..x = c
        ..y = c;
      return;
    }
    for (var rad = 8.0; rad < 480; rad += 8) {
      final n = math.max(8, (2 * math.pi * rad / 10).round());
      for (var i = 0; i < n; i++) {
        final a = 2 * math.pi * i / n;
        final x = c + rad * math.cos(a), y = c + rad * math.sin(a);
        if (x > d.r && x < kBoard - d.r && y > d.r && y < kBoard - d.r && free(x, y)) {
          d
            ..x = x
            ..y = y;
          return;
        }
      }
    }
    d
      ..x = c
      ..y = c;
  }

  // ───────── المحاكاة ─────────

  /// يقدّم المحاكاة بزمن [dt] ثانية (خطوات ثابتة داخلياً لثبات الفيزياء).
  void update(double dt) {
    _acc += dt.clamp(0.0, 0.05).toDouble();
    while (_acc >= _kStep) {
      _substep(_kStep);
      _acc -= _kStep;
    }
  }

  List<PhysEvent> drainEvents() {
    final e = List<PhysEvent>.from(events);
    events.clear();
    return e;
  }

  void _substep(double h) {
    for (final d in discs) {
      if (d.pocketed) {
        if (d.sink < 1) d.sink = math.min(1.0, d.sink + h / _kSinkTime);
        continue;
      }
      final sp2 = d.vx * d.vx + d.vy * d.vy;
      if (sp2 > 0) {
        final sp = math.sqrt(sp2);
        final ns = sp * (1 - kDamp * h) - kDecel * h;
        if (ns < kStop) {
          d.vx = 0;
          d.vy = 0;
        } else {
          final f = ns / sp;
          d.vx *= f;
          d.vy *= f;
        }
        d.x += d.vx * h;
        d.y += d.vy * h;
      }
    }
    _checkPockets();
    for (var it = 0; it < 2; it++) {
      for (final d in discs) {
        if (!d.pocketed) _wall(d);
      }
      for (var i = 0; i < discs.length; i++) {
        final a = discs[i];
        if (a.pocketed) continue;
        for (var j = i + 1; j < discs.length; j++) {
          final b = discs[j];
          if (b.pocketed) continue;
          _pair(a, b);
        }
      }
    }
    _checkPockets();
  }

  void _checkPockets() {
    for (final d in discs) {
      if (d.pocketed) continue;
      for (var i = 0; i < pockets.length; i++) {
        final p = pockets[i];
        final dx = d.x - p.x, dy = d.y - p.y;
        if (dx * dx + dy * dy < kPocketCatch * kPocketCatch) {
          d
            ..pocketed = true
            ..pocket = i
            ..sink = 0
            ..vx = 0
            ..vy = 0;
          events.add(PhysEvent(PhysEventType.pocket, 0, d));
          break;
        }
      }
    }
  }

  void _wall(Disc d) {
    var hit = 0.0;
    if (d.x < d.r) {
      d.x = d.r;
      if (d.vx < 0) {
        hit = -d.vx;
        d.vx = -d.vx * kWallRest;
      }
    } else if (d.x > kBoard - d.r) {
      d.x = kBoard - d.r;
      if (d.vx > 0) {
        hit = d.vx;
        d.vx = -d.vx * kWallRest;
      }
    }
    if (d.y < d.r) {
      d.y = d.r;
      if (d.vy < 0) {
        hit = math.max(hit, -d.vy);
        d.vy = -d.vy * kWallRest;
      }
    } else if (d.y > kBoard - d.r) {
      d.y = kBoard - d.r;
      if (d.vy > 0) {
        hit = math.max(hit, d.vy);
        d.vy = -d.vy * kWallRest;
      }
    }
    if (hit > 90) events.add(PhysEvent(PhysEventType.hitWall, hit, d));
  }

  void _pair(Disc a, Disc b) {
    if (strikerGhost && (identical(a, striker) || identical(b, striker))) return;
    var dx = b.x - a.x, dy = b.y - a.y;
    final min = a.r + b.r;
    final d2 = dx * dx + dy * dy;
    if (d2 >= min * min) return;
    var dist = math.sqrt(d2);
    if (dist < 1e-9) {
      dx = 1;
      dy = 0;
      dist = 1e-9;
    }
    final nx = dx / dist, ny = dy / dist;
    final ia = 1 / a.mass, ib = 1 / b.mass;
    final overlap = min - dist;
    // تصحيح التداخل بنسبة الكتلة العكسية.
    a.x -= nx * overlap * ia / (ia + ib);
    a.y -= ny * overlap * ia / (ia + ib);
    b.x += nx * overlap * ib / (ia + ib);
    b.y += ny * overlap * ib / (ia + ib);
    final rvx = a.vx - b.vx, rvy = a.vy - b.vy;
    final vn = rvx * nx + rvy * ny; // > 0 يعني الاقتراب
    if (vn <= 0) return;
    final j = (1 + kDiscRest) * vn / (ia + ib);
    a.vx -= j * ia * nx;
    a.vy -= j * ia * ny;
    b.vx += j * ib * nx;
    b.vy += j * ib * ny;
    if (vn > 60) events.add(PhysEvent(PhysEventType.hitDisc, vn));
  }

  // ───────── توقّع المسار ─────────

  /// يتتبّع مسار الضارب من موضعه الحالي باتجاه (dx,dy): حتى أول قرص، مع ارتداد واحد عن الجدار.
  AimResult predictAim(double dx, double dy) {
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-9) return AimResult([math.Point(striker.x, striker.y)], null, null, null);
    var ux = dx / len, uy = dy / len;
    var px = striker.x, py = striker.y;
    final path = <math.Point<double>>[math.Point(px, py)];
    const rs = kStrikerR;
    for (var seg = 0; seg < 2; seg++) {
      // أقرب قرص على المسار
      Disc? hit;
      var tHit = double.infinity;
      for (final d in discs) {
        if (d.pocketed || identical(d, striker)) continue;
        final t = _sweep(px, py, ux, uy, d.x, d.y, rs + d.r);
        if (t != null && t < tHit) {
          tHit = t;
          hit = d;
        }
      }
      // أقرب جدار
      var tWall = double.infinity;
      var wallX = false;
      if (ux > 1e-9) {
        final t = (kBoard - rs - px) / ux;
        if (t < tWall) {
          tWall = t;
          wallX = true;
        }
      } else if (ux < -1e-9) {
        final t = (rs - px) / ux;
        if (t < tWall) {
          tWall = t;
          wallX = true;
        }
      }
      if (uy > 1e-9) {
        final t = (kBoard - rs - py) / uy;
        if (t < tWall) {
          tWall = t;
          wallX = false;
        }
      } else if (uy < -1e-9) {
        final t = (rs - py) / uy;
        if (t < tWall) {
          tWall = t;
          wallX = false;
        }
      }
      if (hit != null && tHit <= tWall) {
        final cx = px + ux * tHit, cy = py + uy * tHit;
        path.add(math.Point(cx, cy));
        var tx = hit.x - cx, ty = hit.y - cy;
        final tl = math.sqrt(tx * tx + ty * ty);
        if (tl > 0) {
          tx /= tl;
          ty /= tl;
        }
        return AimResult(path, hit, math.Point(cx, cy), math.Point(tx, ty));
      }
      if (tWall.isInfinite) break;
      px += ux * tWall;
      py += uy * tWall;
      path.add(math.Point(px, py));
      if (wallX) {
        ux = -ux;
      } else {
        uy = -uy;
      }
    }
    return AimResult(path, null, null, null);
  }

  static double? _sweep(double px, double py, double ux, double uy, double cx, double cy, double R) {
    final fx = px - cx, fy = py - cy;
    final b = fx * ux + fy * uy;
    final c = fx * fx + fy * fy - R * R;
    final disc = b * b - c;
    if (disc < 0) return null;
    final t = -b - math.sqrt(disc);
    if (t < 0) return null;
    return t;
  }
}

/// مسافة انزلاق قرص بدأ بسرعة [v0] حتى يتوقف (تكامل عددي بنفس معادلة الاحتكاك).
double stopDistance(double v0) {
  var v = v0, d = 0.0;
  const h = 1 / 240;
  while (v > kStop) {
    d += v * h;
    v = v * (1 - kDamp * h) - kDecel * h;
  }
  return d;
}

/// السرعة المتبقية بعد انزلاق مسافة [dist] بدءاً من [v0] (0 إن توقف قبلها).
double speedAfter(double v0, double dist) {
  var v = v0, d = 0.0;
  const h = 1 / 240;
  while (d < dist) {
    if (v <= kStop) return 0;
    d += v * h;
    v = v * (1 - kDamp * h) - kDecel * h;
  }
  return v;
}
