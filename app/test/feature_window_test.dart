import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/ui/feature_window.dart';

void main() {
  Map block(String kind, String text, [String url = '']) =>
      {'kind': kind, 'text': text, 'url': url, 'size': 16};
  Map window(String title, String mode, List<Map> blocks,
          {String target = 'room'}) =>
      {
        'title': title,
        'target': target,
        'mode': mode,
        'color': '#2f8866',
        'blocks': blocks
      };
  test('invalid actions and insecure links are ignored', () {
    for (final b in [
      block('purchase', 'bad'),
      block('member', ''),
      block('link', 'bad', 'http://example.org'),
      block('svga', '', 'https://example.org/a.js')
    ]) {
      expect(
          FeatureWindow.read({
            'windows': [
              window('A', 'dialog', [b])
            ]
          }),
          isEmpty);
    }
  });
  testWidgets(
      'owner can add a linked workflow and remove it without restarting',
      (t) async {
    final windows = FeatureWindow.read({
      'windows': [
        window('Help', 'sheet', [block('next', 'Continue', 'Guide')]),
        window('Guide', 'dialog',
            [block('text', 'Text from patch'), block('close', 'Done')],
            target: 'nested')
      ]
    });
    Widget build(List<FeatureWindow> list) =>
        MaterialApp(home: Scaffold(body: FeatureButtons(list, 'room')));
    await t.pumpWidget(build([]));
    expect(find.text('Help'), findsNothing);
    await t.pumpWidget(build(windows));
    await t.tap(find.text('Help'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text('Text from patch'), findsOneWidget);
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('إغلاق'));
    await t.pumpAndSettle();
    await t.pumpWidget(build([]));
    expect(find.text('Help'), findsNothing);
  });
  testWidgets('member action preserves access to original profile', (t) async {
    final w = FeatureWindow.read({
      'windows': [
        window('Profile', 'page', [block('member', '')], target: 'message')
      ]
    }).single;
    bool? opened;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (ctx) => TextButton(
                    onPressed: () async {
                      opened = await w.open(ctx, uid: 'test');
                    },
                    child: const Text('tap'))))));
    await t.tap(find.text('tap'));
    await t.pumpAndSettle();
    await t.tap(find.text('فتح بطاقة العضو الأصلية'));
    await t.pumpAndSettle();
    expect(opened, isTrue);
  });
}
