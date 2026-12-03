import 'dart:math' as math;

/// نموذج الكاروم على العميل: بيانات نقية + حساب مسار التصويب. لا فيزياء هنا؛
/// الخادم هو من يحاكي الضربة ويرسل لقطاتها، والواجهة تعيد تشغيلها فقط.
const double kBoard = 1000;
const double kRCoin = 22;
const double kRStriker = 29;
const double kRPocket = 46;
const double kBaseY = 835;
const double kBaseX0 = 150;
const double kBaseX1 = 850;
const double kMaxPull = 240; // أقصى سحب (وحدات اللوحة) = قوة 100%
const double kMinPull = 26;
const double kMaxAngle = 1.45;

const List<List<double>> kPockets = [
  [24, 24],
  [976, 24],
  [24, 976],
  [976, 976],
];

class Pt {
  final double x, y;
  const Pt(this.x, this.y);
}

class CCoin {
  final int id;
  final String k; // q w b
  final double x, y;
  const CCoin(this.id, this.k, this.x, this.y);
  factory CCoin.fromJson(Map j) => CCoin(j['id'] as int, j['k'] as String, (j['x'] as num).toDouble(), (j['y'] as num).toDouble());
}

String kindOfId(int id) => id == 0 ? 'q' : (id <= 9 ? 'w' : 'b');

/// تدوير ربع دورة باتجاه عقارب الساعة حول مركز اللوحة، q مرات (مطابق للخادم).
Pt rot(double x, double y, int q) {
  var px = x, py = y;
  final n = ((q % 4) + 4) % 4;
  for (var i = 0; i < n; i++) {
    final nx = kBoard - py, ny = px;
    px = nx;
    py = ny;
  }
  return Pt(px, py);
}

/// نقطة اللوحة ← نقطة المنظور (جهتي في الأسفل).
Pt toView(double x, double y, int mySide) => rot(x, y, (4 - mySide) % 4);

class ShotPocket {
  final int id, pocket, f, scored;
  final String k;
  const ShotPocket(this.id, this.k, this.pocket, this.f, this.scored);
}

class CShot {
  final int seq, by, side;
  final List<int> ids;
  final List<List<int>> frames; // مضروبة في 10؛ -1 = خارج
  final List<List<num>> events; // [لقطة، شدة]
  final List<ShotPocket> pocketed;
  final bool foul;
  const CShot(this.seq, this.by, this.side, this.ids, this.frames, this.events, this.pocketed, this.foul);

  bool get hasFrames => frames.length > 1;

  factory CShot.fromJson(Map j) => CShot(
        j['seq'] as int,
        j['by'] as int,
        j['side'] as int,
        ((j['ids'] ?? const []) as List).map((e) => (e as num).toInt()).toList(),
        ((j['frames'] ?? const []) as List).map((r) => (r as List).map((e) => (e as num).toInt()).toList()).toList(),
        ((j['events'] ?? const []) as List).map((e) => [(e['f'] as num), (e['p'] as num)]).toList(),
        ((j['pocketed'] ?? const []) as List)
            .map((e) => ShotPocket((e['id'] as num).toInt(), e['k'] as String, (e['pocket'] as num).toInt(), (e['f'] as num).toInt(), (e['scored'] as num).toInt()))
            .toList(),
        (j['foul'] ?? false) as bool,
      );
}

class AimPreview {
  final Pt end; // مركز الضارب عند أول اصطدام أو الجدار
  final int? hitId;
  final Pt? coinDir; // اتجاه القرص المصطدَم به (وحدة)
  final Pt? bounceDir; // اتجاه الضارب بعد التماس (وحدة)
  const AimPreview(this.end, this.hitId, this.coinDir, this.bounceDir);
}

/// أول ما يصطدم به الضارب على خط مستقيم (إحداثيات المنظور). معاينة فقط.
AimPreview aimPreview(List<CCoin> coins, Pt start, double angle) {
  final dx = math.sin(angle), dy = -math.cos(angle);
  var best = double.infinity;
  CCoin? hit;
  for (final c in coins) {
    final rx = c.x - start.x, ry = c.y - start.y;
    final proj = rx * dx + ry * dy;
    if (proj <= 0) continue;
    final perp2 = rx * rx + ry * ry - proj * proj;
    const rr = kRCoin + kRStriker;
    if (perp2 >= rr * rr) continue;
    final t = proj - math.sqrt(rr * rr - perp2);
    if (t < best) {
      best = t;
      hit = c;
    }
  }
  // الجدران
  double wall = double.infinity;
  if (dx > 1e-9) wall = math.min(wall, (kBoard - kRStriker - start.x) / dx);
  if (dx < -1e-9) wall = math.min(wall, (kRStriker - start.x) / dx);
  if (dy > 1e-9) wall = math.min(wall, (kBoard - kRStriker - start.y) / dy);
  if (dy < -1e-9) wall = math.min(wall, (kRStriker - start.y) / dy);
  if (hit == null || wall < best) {
    final t = wall.isFinite ? wall : 0.0;
    return AimPreview(Pt(start.x + dx * t, start.y + dy * t), null, null, null);
  }
  final ex = start.x + dx * best, ey = start.y + dy * best;
  var nx = hit.x - ex, ny = hit.y - ey;
  final l = math.sqrt(nx * nx + ny * ny);
  if (l > 0) {
    nx /= l;
    ny /= l;
  }
  // اتجاه الضارب بعد الاصطدام = مركّبته العمودية على الخط الواصل (تقريب للمعاينة)
  final dot = dx * nx + dy * ny;
  var bx = dx - dot * nx, by = dy - dot * ny;
  final bl = math.sqrt(bx * bx + by * by);
  if (bl > 1e-6) {
    bx /= bl;
    by /= bl;
  } else {
    bx = 0;
    by = 0;
  }
  return AimPreview(Pt(ex, ey), hit.id, Pt(nx, ny), bl > 1e-6 ? Pt(bx, by) : null);
}

bool strikerBlocked(List<CCoin> coins, double x, double y) =>
    coins.any((c) => math.sqrt((c.x - x) * (c.x - x) + (c.y - y) * (c.y - y)) < kRCoin + kRStriker);

/// سحب الإصبع (إحداثيات المنظور) ← زاوية وقوة، مثل المقلاع: الضربة عكس اتجاه السحب.
({double angle, double power}) pullToShot(Pt striker, Pt finger) {
  final vx = striker.x - finger.x, vy = striker.y - finger.y;
  final len = math.sqrt(vx * vx + vy * vy);
  var a = math.atan2(vx, -vy);
  if (a > kMaxAngle) a = kMaxAngle;
  if (a < -kMaxAngle) a = -kMaxAngle;
  final p = ((len - kMinPull) / (kMaxPull - kMinPull));
  return (angle: a, power: p < 0 ? 0.0 : (p > 1 ? 1.0 : p));
}
