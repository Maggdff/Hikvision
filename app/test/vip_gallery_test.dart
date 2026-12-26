import 'package:app/ui/vip_gallery.dart';
import 'package:app/ui/vip_stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

List<Map> get levels => List.generate(
    12,
    (i) => <String, dynamic>{
          'level': i + 1,
          'durationDays': 30,
          'active': i != 2,
          'priceCoins': i == 2 ? null : 40000 * (i + 1),
          'perks': [
            {'title': 'شارة العضوية', 'icon': 'verified'},
            {'title': 'مؤثرات الدخول', 'icon': 'bolt'},
            {'title': 'مزيد من الأصدقاء', 'icon': 'group_add'},
            {'title': 'براويز مميزة', 'icon': 'workspace_premium'},
            {
              'title': 'إخفاء الدولة والمنطقة والوقت عبر الإنترنت',
              'icon': 'shield'
            },
            {'title': 'هدايا حصرية', 'icon': 'card_giftcard'},
          ],
        });

void main() {
  testWidgets('every level has unique bundled artwork', (t) async {
    final images = {
      for (int i = 1; i <= 12; i++) ...{vipCrest(i), vipScene(i)}
    };
    expect(images, hasLength(24));
    for (int i = 1; i <= 12; i++) {
      images.add('assets/vip/frame$i.webp');
      images.add('assets/vip/car$i.webp');
    }
    for (final id in ['crown', 'crimson', 'onyx', 'pedestal']) {
      images.add('assets/vip/$id.webp');
    }
    expect(images, hasLength(52));
    for (final path in images) {
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(1000));
    }
  });
  testWidgets(
      'VIP supports gifts, purchase, swiping and preview-only levels at 320px',
      (t) async {
    t.view.physicalSize = const Size(320, 560);
    t.view.devicePixelRatio = 1;
    int bought = 0, gifted = 0, charged = 0;
    await t.pumpWidget(MaterialApp(
        home: VipGallery(
            levels: levels,
            mine: null,
            uid: 'tester',
            name: 'سارة',
            busy: false,
            buy: (i) => bought = i,
            gift: (i) => gifted = i,
            charge: () => charged++)));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byTooltip('شحن'));
    expect(charged, 1);
    await t.tap(find.byTooltip('إهداء'));
    expect(gifted, 1);
    await t.drag(find.byType(VipStage).first, const Offset(255, 0));
    await t.pump();
    await t.pump(const Duration(milliseconds: 650));
    await t.tap(find.byKey(const ValueKey('vip-buy')));
    expect(bought, 2);
    await t.tap(find.byKey(const ValueKey('vip-tab-3')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('vip-buy')), findsNothing);
    expect(find.text('معاينة فقط'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('design-3-0')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('1  /  3'), findsOneWidget);
    await t.drag(find.text('1  /  3'), const Offset(246, 0));
    await t.pump();
    await t.pump(const Duration(milliseconds: 650));
    expect(find.text('2  /  3'), findsOneWidget);
    await t.tap(find.byTooltip('إغلاق المعاينة'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 450));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('current membership is visible on opening the gallery',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(MaterialApp(
        home: VipGallery(
            levels: levels,
            mine: const {'level': 12, 'expiresAt': '2028-01-01T00:00:00Z'},
            uid: 'tester',
            name: 'محمد',
            busy: false,
            buy: (_) {},
            gift: (_) {},
            charge: () {})));
    await t.pump(const Duration(milliseconds: 350));
    expect(find.text('تجديد'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('vip-tab-12')).hitTestable(), findsOneWidget);
    expect(find.text('مفعّل حتى 2028-01-01'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
