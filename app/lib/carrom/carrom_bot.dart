// ذكاء الخصم: يختار موضع الضارب والاتجاه والقوة بحساب «القرص الشبح» لكل قرص×جيب.
import 'dart:math' as math;

import 'carrom_physics.dart';

class BotShot {
  final double x; // موضع الضارب على الخط
  final double dx, dy; // اتجاه موحَّد
  final double power; // 0..1
  const BotShot(this.x, this.dx, this.dy, this.power);
}

class CarromBot {
  final math.Random rnd;

  /// 0..1: كلما زادت قلّ خطأ التصويب والقوة.
  final double skill;
  CarromBot(this.rnd, {this.skill = 0.72});

  BotShot plan(CarromWorld w, {required DiscKind color, required double baseY, bool queenAllowed = true}) {
    const rs = kStrikerR;
    final targets = w.activeCoins.where((d) => d.kind == color || (queenAllowed && d.kind == DiscKind.queen)).toList();
    final others = w.activeCoins.toList();

    // مواضع الضارب الصالحة
    final xs = <double>[];
    for (var x = kBaseX0; x <= kBaseX1 + 0.1; x += 33) {
      if (w.canPlaceStriker(x, baseY)) xs.add(x);
    }
    if (xs.isEmpty) {
      final x = w.nearestValidStrikerX(kBoard / 2, baseY) ?? kBoard / 2;
      return BotShot(x, 0, baseY > kBoard / 2 ? -1 : 1, 0.5);
    }

    final forward = baseY > kBoard / 2 ? -1.0 : 1.0; // اتجاه اللعب
    double bestScore = -1e18;
    BotShot? best;
    double bestDSG = 0, bestDCP = 0, bestCos = 1;

    for (final t in targets) {
      for (final p in CarromWorld.pockets) {
        final cpx = p.x - t.x, cpy = p.y - t.y;
        final dCP = math.sqrt(cpx * cpx + cpy * cpy);
        if (dCP < 1) continue;
        final ux = cpx / dCP, uy = cpy / dCP;
        // مسار القرص إلى الجيب يجب أن يخلو من أقراص أخرى
        if (_blocked(others, t, t.x, t.y, p.x, p.y, t.r + kCoinR + 1)) continue;
        final gx = t.x - ux * (rs + t.r), gy = t.y - uy * (rs + t.r);
        if (gx < rs || gx > kBoard - rs || gy < rs || gy > kBoard - rs) continue;

        for (final sx in xs) {
          final ax = gx - sx, ay = gy - baseY;
          final dSG = math.sqrt(ax * ax + ay * ay);
          if (dSG < 1) continue;
          if (ay * forward <= 0) continue; // لا نضرب للخلف
          final cosA = (ax / dSG) * ux + (ay / dSG) * uy;
          if (cosA < 0.35) continue; // زاوية قطع حادّة جداً
          if (_blocked(others, t, sx, baseY, gx, gy, rs + kCoinR + 1)) continue;
          // الأفضلية: قطع أسهل (cos أكبر) ومسافات أقصر، والملكة بوزن إضافي صغير
          final score = cosA * 100 - (dSG + dCP) * 0.045 + (t.kind == DiscKind.queen ? 4 : 0) + rnd.nextDouble() * 3;
          if (score > bestScore) {
            bestScore = score;
            best = BotShot(sx, ax / dSG, ay / dSG, 0.6);
            bestDSG = dSG;
            bestDCP = dCP;
            bestCos = cosA;
          }
        }
      }
    }

    if (best == null) {
      // لا توجد ضربة نظيفة: اضرب أقرب قرص خاص مباشرةً بقوة متوسطة.
      final sx = xs[rnd.nextInt(xs.length)];
      final pool = targets.isNotEmpty ? targets : others;
      final t = pool[rnd.nextInt(pool.length)];
      final ax = t.x - sx, ay = t.y - baseY;
      final l = math.sqrt(ax * ax + ay * ay);
      return BotShot(sx, ax / l, ay / l, 0.62 + rnd.nextDouble() * 0.2);
    }

    // القوة: سرعة القرص المطلوبة للوصول للجيب مع هامش، ثم السرعة الابتدائية للضارب.
    final needCoin = _speedForDistance(bestDCP * 1.25 + 140);
    final needStriker = needCoin / (1.25 * math.max(bestCos, 0.35));
    var lo = kMinSpeed, hi = kMaxSpeed;
    for (var i = 0; i < 22; i++) {
      final mid = (lo + hi) / 2;
      if (speedAfter(mid, bestDSG) >= needStriker) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    var power = ((hi - kMinSpeed) / (kMaxSpeed - kMinSpeed)).clamp(0.12, 1.0).toDouble();

    // أخطاء بشرية
    final err = (1 - skill);
    final ang = (rnd.nextDouble() - 0.5) * 2 * err * 0.045;
    power = (power * (1 + (rnd.nextDouble() - 0.5) * 0.3 * err)).clamp(0.1, 1.0).toDouble();
    final c = math.cos(ang), s = math.sin(ang);
    final dx = best.dx * c - best.dy * s;
    final dy = best.dx * s + best.dy * c;
    return BotShot(best.x, dx, dy, power);
  }

  /// أصغر سرعة ابتدائية لقرص تنزلق على مسافة ≥ [dist].
  static double _speedForDistance(double dist) {
    var lo = 100.0, hi = kMaxSpeed * 1.2;
    for (var i = 0; i < 22; i++) {
      final mid = (lo + hi) / 2;
      if (stopDistance(mid) >= dist) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return hi;
  }

  /// هل يوجد قرص آخر (غير [skip]) أقرب من [clear] إلى القطعة (x0,y0)-(x1,y1)؟
  static bool _blocked(List<Disc> discs, Disc skip, double x0, double y0, double x1, double y1, double clear) {
    final dx = x1 - x0, dy = y1 - y0;
    final l2 = dx * dx + dy * dy;
    for (final o in discs) {
      if (identical(o, skip)) continue;
      var t = l2 == 0 ? 0.0 : ((o.x - x0) * dx + (o.y - y0) * dy) / l2;
      t = t.clamp(0.0, 1.0).toDouble();
      final px = x0 + dx * t, py = y0 + dy * t;
      final ex = o.x - px, ey = o.y - py;
      if (ex * ex + ey * ey < clear * clear) return true;
    }
    return false;
  }
}
