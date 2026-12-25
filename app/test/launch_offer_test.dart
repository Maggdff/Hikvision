import 'package:app/ui/launch_offer.dart';
import 'package:app/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final linked in [false, true]) {
    testWidgets(
        'launch offer opens the intended action on small screens: $linked',
        (tester) async {
      tester.view.physicalSize = const Size(320, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      bool? result;
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () async {
                        result = await showDialog<bool>(
                            context: context,
                            builder: (_) => LaunchOffer(
                                data: linked ? {} : {'title': 'باقة الشحن'},
                                banner: linked
                                    ? PromoBanner.fromJson(
                                        {'id': 1, 'title': 'فعاليات'})
                                    : null));
                      },
                      child: const Text('open'))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(linked ? 'فعاليات' : 'باقة الشحن'), findsOneWidget);
      await tester.tap(find.text(linked ? 'عرض التفاصيل' : 'اشحن رصيدك الآن'));
      await tester.pumpAndSettle();
      expect(result, true);
      expect(tester.takeException(), isNull);
    });
  }
}
