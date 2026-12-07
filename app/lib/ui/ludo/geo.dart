import 'dart:ui';

/// هندسة لوحة لودو (شبكة 15×15 فوق صورة اللوحة). كل الإحداثيات بوحدات الخلية؛ مركز الخلية (c+.5, r+.5).
/// تطابق قواعد الخادم (backend/src/games/ludo.ts): 52 خانة مسار، بدايات 0/13/26/39، ثم 5 خانات بيت، ثم الوصول.
const kLudoStart = <int>[0, 13, 26, 39];
const kLudoSafe = <int>{0, 8, 13, 21, 26, 34, 39, 47};
const kLudoHome = 56;

/// [صف، عمود] لكل خانة من الـ 52 مع عقارب الساعة بدءًا من بداية الأحمر.
final List<List<int>> kLudoRing = (() {
  final r = <List<int>>[];
  for (var i = 1; i <= 5; i++) { r.add([i, 8]); }
  for (var c = 9; c <= 14; c++) { r.add([6, c]); }
  r.add([7, 14]);
  r.add([8, 14]);
  for (var c = 13; c >= 9; c--) { r.add([8, c]); }
  for (var i = 9; i <= 14; i++) { r.add([i, 8]); }
  r.add([14, 7]);
  r.add([14, 6]);
  for (var i = 13; i >= 9; i--) { r.add([i, 6]); }
  for (var c = 5; c >= 0; c--) { r.add([8, c]); }
  r.add([7, 0]);
  r.add([6, 0]);
  for (var c = 1; c <= 5; c++) { r.add([6, c]); }
  for (var i = 5; i >= 0; i--) { r.add([i, 6]); }
  r.add([0, 7]);
  r.add([0, 8]);
  return r;
})();

/// مواضع القطع في القاعدة (قياسها من صورة اللوحة): [x1,x2] و[y1,y2] لكل لون.
const _baseX = <List<double>>[[10.84, 13.30], [10.85, 13.28], [1.77, 4.34], [1.74, 4.33]];
const _baseY = <List<double>>[[1.85, 4.36], [10.84, 13.28], [10.80, 13.24], [1.80, 4.36]];

Offset _cell(int r, int c) => Offset(c + .5, r + .5);

/// موضع قطعة [piece] للّون [color] عند الموضع النسبي [p] (-1 قاعدة، 0..50 مسار، 51..55 طريق البيت، 56 وصلت).
Offset ludoPos(int color, int piece, int p) {
  if (p < 0) return Offset(_baseX[color][piece % 2], _baseY[color][piece ~/ 2]);
  if (p <= 50) {
    final c = kLudoRing[(kLudoStart[color] + p) % 52];
    return _cell(c[0], c[1]);
  }
  if (p <= 55) {
    final k = p - 51;
    switch (color) {
      case 0: return _cell(1 + k, 7);
      case 1: return _cell(7, 13 - k);
      case 2: return _cell(13 - k, 7);
      default: return _cell(7, 1 + k);
    }
  }
  // وصلت: تُرصّ داخل مثلث لونها في وسط اللوحة
  final f = (piece - 1.5) * .2;
  switch (color) {
    case 0: return Offset(7.5 + f, 6.62);
    case 1: return Offset(8.38, 7.5 + f);
    case 2: return Offset(7.5 + f, 8.38);
    default: return Offset(6.62, 7.5 + f);
  }
}
