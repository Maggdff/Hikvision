import 'package:app/ui/orbit_board.dart';
import 'package:app/ui/tabletop/view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'only valid moves and pulls are sent, spectator and result are read only',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(() => TableGraphics.enabled.value = true);
    final sent = <Map>[];
    Future<void> frame(
        {int n = 0,
        String me = 'a',
        bool end = false,
        bool busy = false}) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: OrbitBoard(
                  board: {
            'players': ['a', 'b'],
            'turnUid': end ? null : 'a',
            'moves': n,
            'pull': [true, true],
            'columns': [
              [0, 1, 0, 1, 0, 1],
              [1],
              [0],
              [],
              [],
              [],
              if (n > 0) [0] else []
            ],
            'lines': <int>[],
            'last': n == 0 ? null : {'type': 'drop', 'side': 0, 'column': 6},
            'result': end ? 'timeout' : null,
            'winnerUid': end ? 'b' : null,
          },
                  name: (id) => id,
                  seconds: 22,
                  me: me,
                  busy: busy,
                  onAction: sent.add))));
    }

    Future<void> touch(int col) => t.tap(find.byKey(ValueKey('orbit-$col')));
    await frame();
    await touch(0);
    await touch(6);
    expect(sent, [
      {'type': 'drop', 'column': 6}
    ]);
    await frame(n: 1);
    await t.pump(const Duration(milliseconds: 180));
    await touch(2);
    expect(sent, hasLength(1));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('سحب جوهرة'));
    await t.tap(find.text('سحب جوهرة'));
    await t.pumpAndSettle();
    await touch(1);
    await touch(2);
    expect(sent.last, {'type': 'pull', 'column': 2});
    expect(sent, hasLength(2));
    await frame(n: 1, busy: true);
    await touch(0);
    await frame(n: 1, me: 'spectator');
    await touch(6);
    expect(find.text('انسحاب'), findsNothing);
    TableGraphics.enabled.value = false;
    await frame(n: 1, end: true);
    await t.pumpAndSettle();
    expect(
        find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is TableObjectPainter),
        findsNothing);
    expect(find.byIcon(Icons.add_circle_rounded), findsWidgets);
    await touch(4);
    expect(find.text('فاز b'), findsOneWidget);
    expect(sent, hasLength(2));
    expect(t.takeException(), isNull);
  });
}
