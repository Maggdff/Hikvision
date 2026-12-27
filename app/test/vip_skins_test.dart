import 'package:app/core/vip_styles.dart';
import 'package:app/ui/vip_skins.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('VIP entrances resolve to CDN assets and preserve their duration', () {
    for (final level in [9, 10, 11, 12]) {
      final flow = vipFlowRides[level]!;
      final path = vipCarUrl({'carPreset': level})!;
      expect(path, '$vipFlowRideMedia/${flow.asset}.webp');
      expect(vipRemoteRideUrl('assets/vip/${flow.asset}_ride.webp'), path);
      expect(vipRideDuration(path), Duration(seconds: level == 12 ? 8 : 4));
    }
    expect(
      vipFrameUrlForLevel({'framePreset': 12}),
      vipRoyalFrame,
    );
  });
  test('levels require active entitlement for each skin and color separately',
      () {
    final data = {
      'level': 12,
      'framePreset': 12,
      'perks': ['color_id'],
      'nameColor': '#ffaa11',
      'media': {'exclusive_bubble': 'https://example.org/c.webp'}
    };
    final plain = VipStyle.fromJson(data);
    expect(plain.nameColor, isNull);
    expect(plain.idColor, const Color(0xffffaa11));
    expect(plain.skin('exclusive_bubble'), isNull);
    expect(plain.frameUrl, isNull);
    final active = VipStyle.fromJson({
      ...data,
      'perks': ['colored_nick', 'premium_profile', 'exclusive_bubble']
    });
    expect(active.idColor, isNull);
    expect(active.nameColor, const Color(0xffffaa11));
    expect(active.frameUrl, vipRoyalFrame);
    expect(active.skin('exclusive_bubble'), 'https://example.org/c.webp');
    expect(
        vipFrameUrlForLevel(
            {...data, 'frameUrl': 'https://example.org/f.svga'}),
        'https://example.org/f.svga');
  });
  testWidgets('RTL live skins fit narrow screens and multiline messages',
      (t) async {
    const vip = VipStyle(
        12,
        {
          'entry_effects',
          'colored_nick',
          'exclusive_bubble',
          'profile_effect',
          'animated_cover'
        },
        null);
    const name = 'ضيف الغرفة';
    await t.pumpWidget(const MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: Center(
                child: SizedBox(
                    width: 242,
                    child: SingleChildScrollView(
                        child: Column(children: [
                      SizedBox(height: 130, child: VipBackdrop(vip)),
                      VipPortrait(vip, 'test', name),
                      VipName(name, vip, TextStyle(color: Colors.white)),
                      VipArrival(vip, 'test', name),
                      VipBubble(vip, child: Text('م')),
                      VipBubble(vip,
                          child: Text(
                              'رسالة طويلة لأصدقائي من داخل الغرفة لاختبار التفاف النص عند طرف الشاشة')),
                    ])))))));
    await t.pump(const Duration(milliseconds: 650));
    expect(find.textContaining('دخل الغرفة'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
