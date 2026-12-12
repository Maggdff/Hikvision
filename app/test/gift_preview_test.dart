import 'package:app/core/models.dart';
import 'package:app/ui/gift_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('gift preview finishes and can also be dismissed early', (tester) async {
    final gift = Gift.fromJson({'id': 'test', 'nameAr': 'وردة', 'priceCoins': 1});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showGiftPreview(context, gift),
        child: const Text('Preview'),
      ),
    ))));
    for (final dismissEarly in [false, true]) {
      await tester.tap(find.text('Preview'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('وردة'), findsOneWidget);
      if (dismissEarly) {
        await tester.tap(find.text('إغلاق'));
      }
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Preview'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
