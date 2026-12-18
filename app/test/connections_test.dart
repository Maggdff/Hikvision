import 'package:app/ui/connections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('incoming, outgoing and active requests on a narrow phone',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final actions = <bool>[];
    Future<void> render(String kind,
        {bool active = false, bool incoming = true, bool busy = false}) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Directionality(
        textDirection: TextDirection.rtl,
        child: ConnectionRow(row: {
          'peerUid': 'test',
          'kind': kind,
          'status': active ? 'active' : 'pending',
          'incoming': incoming,
        }, disabled: busy, onAction: actions.add),
      ))));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }

    await render('call');
    expect(find.text('اتصال وارد'), findsOneWidget);
    await t.tap(find.byTooltip('قبول'));
    await t.tap(find.byTooltip('رفض'));
    await render('guardian', incoming: false);
    expect(find.byTooltip('قبول'), findsNothing);
    await t.tap(find.byTooltip('إلغاء'));
    await render('guardian', active: true);
    expect(find.text('حارسك'), findsOneWidget);
    await t.tap(find.byTooltip('إنهاء'));
    await render('bond', busy: true);
    await t.tap(find.byTooltip('قبول'));
    await t.tap(find.byTooltip('رفض'));
    await render('call', active: true);
    await t.tap(find.byTooltip('فتح المكالمة'));
    await render('challenge');
    await t.tap(find.byTooltip('قبول'));
    await render('challenge', active: true);
    await t.tap(find.byTooltip('فتح التحدي'));
    await t.tap(find.byTooltip('إنهاء'));
    expect(actions, [true, false, false, false, true, true, true, false]);
  });
}
