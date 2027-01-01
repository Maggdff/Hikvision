import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/ui/app_patch.dart';

void main() {
  testWidgets('patch pages are scoped to a tab and can be removed', (tester) async {
    final patch = AppPatch.read({
      'accent': '#ff9900',
      'labels': ['Home', '', '', '', ''],
      'items': [
        {'title': 'News', 'tab': 1, 'text': 'Details', 'url': '', 'image': ''}
      ]
    });
    expect(patch.accent, const Color(0xffff9900));
    expect(patch.labels.first, 'Home');
    Widget view(AppPatch data, int tab) => MaterialApp(
      home: Scaffold(body: Builder(builder: (c) => data.links(c, tab))),
    );
    await tester.pumpWidget(view(patch, 0));
    expect(find.text('News'), findsNothing);
    await tester.pumpWidget(view(patch, 1));
    expect(find.text('News'), findsOneWidget);
    await tester.tap(find.text('News'));
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pumpWidget(view(AppPatch.read(null), 1));
    expect(find.text('News'), findsNothing);
  });
}
