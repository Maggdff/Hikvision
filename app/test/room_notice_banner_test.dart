import 'package:app/ui/room_notice_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    await tester.tap(find.text('غرفة الأصدقاء'));
    await tester.pumpAndSettle();
    expect(find.text('مغادرة الغرفة'), findsOneWidget);
    expect(find.textContaining('ستُغلق غرفتك الحالية'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(transitions, 0);
    await tester.tap(find.text('غرفة الأصدقاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اذهب'));
    await tester.pumpAndSettle();
    expect(transitions, 1);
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
