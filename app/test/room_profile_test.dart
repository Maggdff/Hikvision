import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/vip_styles.dart';
import 'package:app/ui/user_sheet.dart';
import 'package:app/ui/vip_skins.dart';

void main() {
  testWidgets('Room sheet expands, remains scrollable and can be dismissed',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => const Directionality(
                            textDirection: TextDirection.rtl,
                            child: UserSheet(
                                uid: 'guest',
                                owner: false,
                                seat: null,
                                me: 'self',
                                myRole: 'member',
                                roomId: 'room'))),
                    child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('اللحظات'), findsOneWidget);
    expect(find.text('مراسلة'), findsOneWidget);
    expect(find.text('طرد من الغرفة'), findsNothing);
    final cover = find.byType(RoomProfileCover);
    final top = t.getTopLeft(cover).dy;
    expect(top, greaterThan(100));
    await t.drag(cover, const Offset(0, -220));
    await t.pumpAndSettle();
    expect(t.getTopLeft(cover).dy, lessThan(top));
    await t.tap(find.byTooltip('إغلاق'));
    await t.pumpAndSettle();
    expect(cover, findsNothing);
  });
  testWidgets('Room card uses VIP cover plus portrait and real counts',
      (t) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Directionality(
                textDirection: TextDirection.rtl,
                child: SizedBox(
                    width: 320,
                    child: RoomProfileCover(
                        uid: 'sample',
                        name: 'مجد العصيمي',
                        role: 'owner',
                        followers: 237,
                        following: 8,
                        publicId: '12345',
                        vip: const VipStyle(
                            12,
                            {
                              'animated_cover',
                              'profile_effect',
                              'vip_icon',
                              'colored_name'
                            },
                            null),
                        onOpen: () {}))))));
    await t.pump(const Duration(milliseconds: 350));
    expect(find.byType(VipPortrait), findsOneWidget);
    expect(find.byType(VipBackdrop), findsOneWidget);
    expect(find.text('237'), findsOneWidget);
    expect(find.text('ID 12345'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
