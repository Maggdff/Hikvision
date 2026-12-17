import 'package:app/ui/domino_board.dart';
import 'package:app/ui/room_reports.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('domino player selects an end and sends one legal move', (tester) async {
    final moves = <Map<String, dynamic>>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DominoBoard(
      board: {
        'players': [{'uid': 'me', 'count': 2}, {'uid': 'peer', 'count': 4}],
        'turnUid': 'me', 'stockCount': 10, 'chain': ['13', '32'],
        'hand': [{'tile': '12', 'sides': ['left', 'right']}, {'tile': '44', 'sides': <String>[]}],
      },
      me: 'me', winner: null, busy: false, seconds: 18, name: (s) => s,
      onAction: moves.add,
    ))));
    await tester.tap(find.byKey(const ValueKey('domino-hand-44')));
    expect(moves, isEmpty);
    await tester.tap(find.byKey(const ValueKey('domino-hand-12')));
    await tester.pumpAndSettle();
    expect(find.text('أين تضع الحجر؟'), findsOneWidget);
    await tester.tap(find.text('الطرف الأيسر'));
    await tester.pumpAndSettle();
    expect(moves, [{'type': 'play', 'tile': '12', 'side': 'left'}]);
  });

  testWidgets('room report requires a reason and can be cancelled before submission', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () => showDialog<void>(context: context,
        builder: (_) => const RoomReportDialog(roomId: 'room-test')), child: const Text('report')),
    ))));
    await tester.tap(find.text('report'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إساءة أو مضايقة').last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(find.byType(RoomReportDialog), findsNothing);
  });
}
