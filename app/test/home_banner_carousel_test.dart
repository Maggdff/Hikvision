import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/ui/home_banner_carousel.dart';

void main() {
  testWidgets('rotates after two seconds, loops, and opens the visible page',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: HomeBannerCarousel(
              slides: [
                for (final (title, image) in [
                  ('الألعاب', 'games'),
                  ('المتصدرون', 'leaders'),
                  ('الفعاليات', 'events'),
                ])
                  HomeBannerSlide(
                    title: title,
                    image: 'assets/home_banners/$image.webp',
                    background: Colors.black,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(body: Text('صفحة $title')),
                        )),
                  ),
              ],
            ),
          ),
        );
      }),
    ));
    Finder visible(String title) => find.text(title).hitTestable();

    expect(visible('الألعاب'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1999));
    expect(visible('الألعاب'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(visible('المتصدرون'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(visible('الفعاليات'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(visible('الألعاب'), findsOneWidget);

    await tester.tap(visible('الألعاب'));
    await tester.pumpAndSettle();
    expect(find.text('صفحة الألعاب'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    Navigator.of(tester.element(find.text('صفحة الألعاب'))).pop();
    await tester.pumpAndSettle();
    expect(visible('الألعاب'), findsOneWidget);

    await tester.tap(find.byTooltip('إيقاف التبديل التلقائي'));
    await tester.pump(const Duration(seconds: 4));
    expect(visible('الألعاب'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(650, 0));
    await tester.pumpAndSettle();
    expect(visible('المتصدرون'), findsOneWidget);
    await tester.tap(visible('المتصدرون'));
    await tester.pumpAndSettle();
    expect(find.text('صفحة المتصدرون'), findsOneWidget);
  });
}
