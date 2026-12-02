// إسقاط المنظور للوحة المائلة (تأثير ثلاثي الأبعاد) — رياضيات نقية بلا Flutter.
//
// اللوحة مربع مسطّح [0,S]² يُدار حول محور أفقي عند المركز ثم يُطبَّق منظور بسيط، فيصير
// شبه منحرف: الحافة البعيدة (العلوية) أضيق من القريبة (السفلية) كما في الصورة المرجعية.
import 'dart:math' as math;

class BoardProjection {
  /// ضلع اللوحة المسطّحة بالبكسل (اللوحة + الإطار).
  final double s;

  /// الأبعاد المرئية بعد الإسقاط (بكسل).
  final double width, height;

  /// مصفوفة التجانس 3×3 (صفّية): من إحداثيات اللوحة إلى إحداثيات المنطقة المرئية.
  final List<double> h;
  final List<double> _inv;

  BoardProjection._(this.s, this.width, this.height, this.h, this._inv);

  /// زاوية الميل (راديان) وشدّة المنظور k = نسبة تضيّق الحافة (قرب/بعد).
  static const double tilt = 0.85;
  static const double k = 0.167;

  /// يبني الإسقاط الأكبر الذي يتّسع داخل [maxW]×[maxH].
  factory BoardProjection.fit(double maxW, double maxH) {
    final c = math.cos(tilt);
    final sByW = maxW * (1 - k);
    final sByH = maxH * (1 - k * k) / c;
    return BoardProjection.forSize(math.min(sByW, sByH));
  }

  factory BoardProjection.forSize(double s) {
    final c = math.cos(tilt), sn = math.sin(tilt);
    final p = 2 * k / (sn * s); // يجعل k ثابتاً مهما كان الحجم
    List<double> build(double ox, double oy) {
      final hs = s / 2;
      return [
        1, p * sn * 0 + ox * -p * sn, -hs + ox * (1 + p * sn * hs),
        0, c + oy * -p * sn, -c * hs + oy * (1 + p * sn * hs),
        0, -p * sn, 1 + p * sn * hs,
      ];
    }

    // حدود المنحرف عند الإزاحة صفر ثم نزيحه ليبدأ من (0,0).
    final h0 = build(0, 0);
    var minX = double.infinity, minY = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
    for (final pt in const [
      [0.0, 0.0],
      [1.0, 0.0],
      [0.0, 1.0],
      [1.0, 1.0],
    ]) {
      final q = _apply(h0, pt[0] * s, pt[1] * s);
      minX = math.min(minX, q[0]);
      maxX = math.max(maxX, q[0]);
      minY = math.min(minY, q[1]);
      maxY = math.max(maxY, q[1]);
    }
    final hh = build(-minX, -minY);
    return BoardProjection._(s, maxX - minX, maxY - minY, hh, _invert(hh));
  }

  static List<double> _apply(List<double> m, double x, double y) {
    final w = m[6] * x + m[7] * y + m[8];
    return [(m[0] * x + m[1] * y + m[2]) / w, (m[3] * x + m[4] * y + m[5]) / w];
  }

  /// من إحداثيات اللوحة المسطّحة إلى الشاشة (داخل المنطقة المرئية).
  (double, double) project(double x, double y) {
    final r = _apply(h, x, y);
    return (r[0], r[1]);
  }

  /// من الشاشة إلى اللوحة المسطّحة (null إن كانت النقطة غير قابلة للإسقاط).
  (double, double)? unproject(double sx, double sy) {
    final w = _inv[6] * sx + _inv[7] * sy + _inv[8];
    if (w.abs() < 1e-9) return null;
    return ((_inv[0] * sx + _inv[1] * sy + _inv[2]) / w, (_inv[3] * sx + _inv[4] * sy + _inv[5]) / w);
  }

  /// مصفوفة 4×4 بترتيب الأعمدة (لـ Matrix4.fromList) تُطبّق نفس التجانس على المستوى z=0.
  List<double> toMatrix4() {
    final m = List<double>.filled(16, 0);
    void set(int row, int col, double v) => m[col * 4 + row] = v;
    set(0, 0, h[0]);
    set(0, 1, h[1]);
    set(0, 3, h[2]);
    set(1, 0, h[3]);
    set(1, 1, h[4]);
    set(1, 3, h[5]);
    set(2, 2, 1);
    set(3, 0, h[6]);
    set(3, 1, h[7]);
    set(3, 3, h[8]);
    return m;
  }

  static List<double> _invert(List<double> m) {
    final a = m[0], b = m[1], c = m[2], d = m[3], e = m[4], f = m[5], g = m[6], hh = m[7], i = m[8];
    final det = a * (e * i - f * hh) - b * (d * i - f * g) + c * (d * hh - e * g);
    final id = 1 / det;
    return [
      (e * i - f * hh) * id, (c * hh - b * i) * id, (b * f - c * e) * id,
      (f * g - d * i) * id, (a * i - c * g) * id, (c * d - a * f) * id,
      (d * hh - e * g) * id, (b * g - a * hh) * id, (a * e - b * d) * id,
    ];
  }
}
