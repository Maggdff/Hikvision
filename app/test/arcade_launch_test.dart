import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/arcade/web_game_route.dart';
import 'package:app/arcade/web_launch.dart';
import 'arcade_launch_cases.dart' as contracts;

void main() {
  test('Separate COIN hosts reject missing, duplicate and untrusted origins', () {
    final zone = ArcadeZone.parse(
        'vercel:wheel=vu-wheel.vercel.app,cat=vu-cat.vercel.app');
    expect(zone.originFor('cat'), 'https://vu-cat.vercel.app');
    expect(() => zone.originFor('chess'), throwsFormatException);
    for (final invalid in [
      'cat=vu-cat.vercel.app.example.org',
      'cat=vu-cat.vercel.app,wheel=vu-cat.vercel.app',
      'cat=vu-cat.vercel.app/path',
    ]) {
      expect(() => ArcadeZone.parse('vercel:$invalid'), throwsFormatException);
    }
  });
  test('Exact game origin, release scope and credential-free navigation',
      contracts.main);
  testWidgets('Opening a game preserves the room and native table until back',
      (tester) async {
    final trace = <String>[];
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: _RoomProbe(
            trace: trace,
            builder: (room) => Scaffold(
                body: TextButton(
                    child: const Text('native table'),
                    onPressed: () {
                      Navigator.of(room).push(MaterialPageRoute<void>(
                          builder: (table) =>
                              StatefulBuilder(builder: (table, set) {
                                update = set;
                                return Scaffold(
                                    body: TextButton(
                                        child: const Text('web game'),
                                        onPressed: () => pushArcadePresentation(
                                            table,
                                            (_) => const Scaffold(
                                                body: Text('web view')))));
                              })));
                    })))));
    await tester.tap(find.text('native table'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('web game'));
    await tester.pumpAndSettle();
    expect(find.text('web view'), findsOneWidget);
    expect(trace, ['mounted']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    update(() {});
    await tester.pumpAndSettle();
    expect(find.text('web game'), findsOneWidget);
    expect(trace, ['mounted']);
    await tester.pumpWidget(const SizedBox());
    expect(trace, ['mounted', 'disposed']);
  });
}

class _RoomProbe extends StatefulWidget {
  const _RoomProbe({required this.trace, required this.builder});
  final List<String> trace;
  final WidgetBuilder builder;
  @override
  State<_RoomProbe> createState() => _RoomProbeState();
}

class _RoomProbeState extends State<_RoomProbe> {
  @override
  void initState() {
    super.initState();
    widget.trace.add('mounted');
  }

  @override
  void dispose() {
    widget.trace.add('disposed');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
