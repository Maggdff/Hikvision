import 'dart:io';
import 'package:app/ui/arena_screen.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app/ui/chess_board.dart';
import 'package:app/ui/tabletop/models.dart';
import 'package:app/ui/tabletop/lobby.dart';
import 'package:app/ui/tabletop/view.dart';

void main() {
  testWidgets('competition history and goals work on a narrow phone',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: Directionality(
                textDirection: TextDirection.rtl,
                child: ArenaResults({
                  'totals': {
                    'played': 12,
                    'wins': 7,
                    'variety': 3,
                    'weekly': 4
                  },
                  'leaders': <Map>[],
                  'recent': [
                    {
                      'kind': 'chess',
                      'result': 'win',
                      'finishedAt': '2026-12-15T00:00:00Z'
                    }
                  ]
                })))));
    expect(find.byType(LinearProgressIndicator), findsWidgets);
    expect(find.text('7 انتصار'), findsOneWidget);
    await t.drag(find.byType(ListView), const Offset(0, -420));
    await t.pumpAndSettle();
    expect(find.text('الشطرنج'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('lobby drag turns the model, stops, and respects light mode',
      (t) async {
    addTearDown(() => TableGraphics.enabled.value = true);
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SizedBox(width: 280, child: LobbyPreview('chess')))));
    final model = find.byType(TableObject);
    final start = t.widget<TableObject>(model).yaw;
    await t.fling(model, const Offset(-68, 0), 740);
    await t.pumpAndSettle();
    expect(t.widget<TableObject>(model).yaw, isNot(start));
    TableGraphics.enabled.value = false;
    await t.pumpAndSettle();
    expect(model, findsNothing);
    expect(t.takeException(), isNull);
  });
  test('chessmen are independent reusable meshes', () {
    final models = [
      for (final c in 'kqrbnp'.split('')) TableModels.chess(c, true)
    ];
    expect(models.toSet().length, 6);
    for (final m in models) {
      expect(m.triangles, greaterThan(500));
    }
    expect(identical(models.first, TableModels.chess('k', true)), isTrue);
    expect(TableModels.chess('k', false), isNot(same(models.first)));
  });
  testWidgets('faces, tilting and roll positions render in Flutter', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(720, 600);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final key = GlobalKey();
    final models = <Widget>[
      for (final side in [true, false])
        for (final type in 'kqrbnp'.split(''))
          PieceView(type: type, white: side),
      for (int i = 1; i <= 6; i++) RollingDie(value: i),
      for (final c in [0xffed273a, 0xff31c75a, 0xfff8b936, 0xff278fff])
        TableObject(TableModels.token(c)),
      TableObject(TableModels.slab, details: TableModels.domino('56')),
      TableObject(TableModels.slab,
          details: TableModels.domino('23'), roll: .49),
      for (final p in ['w', 'q', 'b'])
        TableObject(TableModels.puck(p), pitch: .86),
      for (final step in [.11, .21, .46])
        RollingDie(value: 4, rolling: true, progress: step),
    ];
    await t.pumpWidget(MaterialApp(
        home: RepaintBoundary(
            key: key,
            child: ColoredBox(
                color: const Color(0xff16433d),
                child: Wrap(children: [
                  for (final m in models)
                    SizedBox.square(
                        dimension: 120,
                        child: Center(
                            child: SizedBox.square(dimension: 108, child: m))),
                ])))));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage(pixelRatio: 1.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      expect(data, isNotNull);
      for (int face = 1; face <= 6; face++) {
        int count = 0;
        for (int y = -1; y < 2; y++) {
          for (int x = -1; x < 2; x++) {
            final px = ((face - 1) * 180 + 90 + x * 27);
            final py = 450 + y * 27;
            final start = (py * image.width + px) * 4;
            if (data!.getUint8(start + 1) < 125) count++;
          }
        }
        expect(count, face, reason: 'Die must land on face $face');
      }
      final out = Platform.environment['VOICEUP_RENDER'];
      if (out != null) {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(png!.buffer.asUint8List());
      }
      image.dispose();
    });
    expect(t.takeException(), isNull);
  });
  testWidgets('quality setting switches and persists', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t
        .pumpWidget(const MaterialApp(home: Scaffold(body: GraphicsButton())));
    await t.tap(find.byType(IconButton));
    await t.pumpAndSettle();
    expect(TableGraphics.enabled.value, isFalse);
    TableGraphics.enabled.value = true;
    await TableGraphics.restore();
    expect(TableGraphics.enabled.value, isFalse);
    TableGraphics.enabled.value = true;
  });
  testWidgets('a confirmed move animates once and settles on the destination',
      (t) async {
    Future<void> render(bool moved) => t.pumpWidget(MaterialApp(
        home: Center(
            child: SizedBox.square(
                dimension: 360,
                child: ChessBoard(
                    fen: moved
                        ? '4k3/8/8/8/4P3/8/8/4K3'
                        : '4k3/8/8/8/8/8/4P3/4K3',
                    flipped: false,
                    lastMove: moved ? {'from': 'e2', 'to': 'e4'} : null,
                    legal: const {},
                    inCheck: false,
                    turn: moved ? 'b' : 'w',
                    enabled: false,
                    onMove: (_, __, ___) {})))));
    final pawn = find.byWidgetPredicate((w) => w is PieceView && w.type == 'p');
    await render(false);
    final start = t.getCenter(pawn);
    await render(true);
    await t.pump(const Duration(milliseconds: 165));
    expect(pawn, findsOneWidget);
    final midway = t.getCenter(pawn);
    expect(midway.dy, lessThan(start.dy));
    await render(true);
    await t.pumpAndSettle();
    expect(pawn, findsOneWidget);
    final end = t.getCenter(pawn);
    expect(end.dy, lessThan(midway.dy));
    await render(true);
    await t.pump(const Duration(milliseconds: 100));
    expect(t.getCenter(pawn), end);
    expect(t.takeException(), isNull);
  });
  testWidgets('only legal destinations are submitted on a flipped board',
      (t) async {
    final sent = <String>[];
    await t.pumpWidget(MaterialApp(
        home: Center(
            child: SizedBox.square(
                dimension: 360,
                child: ChessBoard(
                    lastMove: null,
                    fen: '4k3/4p3/8/8/8/8/8/4K3',
                    flipped: true,
                    legal: const {
                      'e7': ['e6', 'e5']
                    },
                    inCheck: false,
                    turn: 'b',
                    enabled: true,
                    onMove: (from, to, promotion) => sent.add('$from-$to'))))));
    final pawn = find.byWidgetPredicate((w) => w is PieceView && w.type == 'p');
    final center = t.getCenter(pawn);
    await t.tap(pawn);
    await t.pumpAndSettle();
    await t.tapAt(center + const Offset(0, -39));
    await t.pumpAndSettle();
    expect(sent, ['e7-e6']);
  });
}
