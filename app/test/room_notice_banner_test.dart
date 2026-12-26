import 'package:app/ui/room_notice_banner.dart';
import 'package:app/ui/svga.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Recognize renamed admin artwork by its stage and sprite keys', () {
    const base = {'body', 'star', 'beam'};
    const ruby = {...base, 'crest', 'tail', 'socket', 'right', 'left'};
    expect(RoomNoticeLayout.identify(1682, 448, ruby), RoomNoticeLayout.ruby);
    expect(RoomNoticeLayout.identify(1682, 448, base), RoomNoticeLayout.amber);
    expect(RoomNoticeLayout.identify(820, 140, ruby), RoomNoticeLayout.custom);
    expect(RoomNoticeLayout.identify(1682, 448, {'panel'}),
        RoomNoticeLayout.custom);
  });
  testWidgets(
      'Long RTL text stays inside the central slot during a remote load',
      (tester) async {
    final gift = RoomNotice.fromJson({
      'id': 'gift',
      'assetUrl': 'https://example.invalid/room-notices/17a8.svga?v=3',
      'roomId': 'r',
      'uid': 'g',
      'kind': 'gift',
      'amount': 100000000,
      'giftName': 'هدية التاج الملكي',
      'roomTitle': 'غرفة الأصدقاء في المساء',
      'privateRoom': true,
    });
    for (final width in [300.0, 390.0, 430.0]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SizedBox(
                  width: width,
                  child:
                      RoomNoticeBanner(key: ValueKey(width), notice: gift)))));
      final card = find.byType(SvgaView);
      expect(tester.widget<SvgaView>(card).url, gift.assetUrl);
      expect(tester.getCenter(card).dx, lessThan(0));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getCenter(card).dx, closeTo(width / 2, .1));
      final slot = tester.getRect(find.byType(Flow));
      expect(slot.left, greaterThan(0));
      expect(slot.right, lessThan(width));
      expect(find.textContaining('خاصة'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(tester.getCenter(card).dx, greaterThan(width));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Reduced motion keeps both named and renamed URLs remote and stationary',
      (tester) async {
    for (final legacy in [true, false]) {
      final url = legacy
          ? 'https://example.invalid/Royal-Ruby-Notice.svga?v=3'
          : 'https://example.invalid/other.svga?v=2';
      final notice = RoomNotice.fromJson({
        'id': 'a',
        'roomId': 'room',
        'roomTitle': 'قاعة',
        'uid': 'demo',
        'kind': 'win',
        'amount': 700,
        'assetUrl': url,
      });
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: MediaQuery(
                  data: const MediaQueryData(disableAnimations: true),
                  child: RoomNoticeBanner(notice: notice)))));
      final card = find.byType(SvgaView);
      expect(tester.widget<SvgaView>(card).url, url);
      expect(find.byType(Flow), findsNothing);
      final center = tester.getCenter(card);
      await tester.pump(const Duration(seconds: 6));
      expect(tester.getCenter(card), center);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Room notice asks before switching and returns the selected action',
      (tester) async {
    final notice = RoomNotice.fromJson({
      'id': '91',
      'roomId': 'source',
      'roomTitle': 'غرفة الأصدقاء',
      'kind': 'win',
      'uid': 'member',
      'amount': 12000,
    });
    var transitions = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) {
          return RoomNoticeBanner(
            notice: notice,
            onTap: () async {
              final confirmed = await confirmRoomNoticeJump(
                context,
                target: notice.roomTitle,
                isOwner: true,
              );
              if (confirmed) transitions++;
            },
          );
        }),
      ),
    ));

    expect(find.textContaining('12,000'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byType(RoomNoticeBanner));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('مغادرة الغرفة'), findsOneWidget);
    expect(find.textContaining('ستُغلق غرفتك الحالية'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(transitions, 0);
    await tester.tap(find.byType(RoomNoticeBanner));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('اذهب'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(transitions, 1);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Private room prompt submits a six-digit password',
      (tester) async {
    String? submitted;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (context) {
        return TextButton(
          onPressed: () async {
            submitted = await roomNoticePassword(context, title: 'غرفة خاصة');
          },
          child: const Text('فتح'),
        );
      })),
    ));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123');
    await tester.tap(find.text('اذهب'));
    await tester.pumpAndSettle();
    expect(submitted, isNull);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '260917');
    await tester.tap(find.text('اذهب'));
    await tester.pumpAndSettle();
    expect(submitted, '260917');
  });
}
