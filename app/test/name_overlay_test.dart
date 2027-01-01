import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/vip_styles.dart';
import '../lib/ui/svga.dart';
import '../lib/ui/vip_skins.dart';

void main() {
  testWidgets('name overlay is silent and scoped to enabled perks', (t) async {
    const url = 'https://example.org/name.svga';
    Future<void> show(Set<String> perks) async {
      final vip = VipStyle(3, perks, null, null, null, {'colored_name': url});
      await t.pumpWidget(MaterialApp(home: Center(child:
          VipName('VoiceUp', vip, const TextStyle(fontSize: 20)))));
    }
    await show({'colored_name'});
    expect(find.text('VoiceUp'), findsOneWidget);
    final view = t.widget<SvgaView>(find.byType(SvgaView));
    expect(view.url,url);
    expect(view.playAudio,isFalse);
    await show({});
    expect(find.byType(SvgaView), findsNothing);
    expect(find.text('VoiceUp'), findsOneWidget);
  });
}
