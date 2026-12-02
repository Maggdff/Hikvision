import 'package:flutter_test/flutter_test.dart';

import 'package:app/carrom/carrom_game.dart';
import 'package:app/carrom/carrom_physics.dart';
import 'package:app/carrom/carrom_projection.dart';

void main() {
  test('الأقراص: ملكة + 9 أبيض + 9 أسود + ضارب، بلا تداخل', () {
    final w = CarromWorld();
    expect(w.discs.where((d) => d.kind == DiscKind.white).length, 9);
    expect(w.discs.where((d) => d.kind == DiscKind.black).length, 9);
    expect(w.discs.where((d) => d.kind == DiscKind.queen).length, 1);
    final coins = w.coins.toList();
    for (var i = 0; i < coins.length; i++) {
      for (var j = i + 1; j < coins.length; j++) {
        final dx = coins[i].x - coins[j].x, dy = coins[i].y - coins[j].y;
        expect(dx * dx + dy * dy >= (kCoinR * 2) * (kCoinR * 2), isTrue);
      }
    }
  });

  test('إعادة اللعبة مرتين لا ترمي استثناء', () {
    final g = CarromGame(humanName: 'أنا');
    g.restart();
    g.restart();
    expect(g.phase, CarromPhase.aiming);
    expect(g.turn, 0);
  });

  test('الإسقاط يعود لنفس النقطة', () {
    final p = BoardProjection.fit(380, 520);
    final q = p.project(500, 300);
    final u = p.unproject(q.$1, q.$2)!;
    expect((u.$1 - 500).abs() < 1e-6 && (u.$2 - 300).abs() < 1e-6, isTrue);
  });
}
