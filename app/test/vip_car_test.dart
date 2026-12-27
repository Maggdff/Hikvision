import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/core/vip_styles.dart';
import 'package:app/ui/svga.dart';
import 'package:app/ui/vip_effects.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('custom entry vehicles take precedence and invalid presets are ignored', () {
    expect(vipCarUrl({'carUrl': 'https://example.test/custom.svga', 'carPreset': 2}),
        'https://example.test/custom.svga');
    expect(vipCarUrl({'carPreset': 13}), isNull);
    expect(vipCarUrl(null), isNull);
  });

  test('each ride has a media URL and a lightweight poster', () {
    for(var level=1;level<=12;level++){
      final id=level.toString().padLeft(2,'0');
      final preset={'carPreset':level};
      if (level >= 9) {
        final name = ['dragon','pegasus','panther','eclipse'][level-9];
        expect(vipCarUrl(preset),'$vipFlowRideMedia/$name.webp');
        expect(vipCarUrl(preset,thumbnail:true),'assets/vip/$name.webp');
        expect(vipRideDuration(vipCarUrl(preset)!), Duration(seconds: level==12 ? 8 : 4));
        continue;
      }
      expect(vipCarUrl(preset), '$voiceUpMedia/rides/vip$id.svga');
      expect(vipCarUrl(preset,thumbnail:true), '$voiceUpMedia/rides/vip$id.webp');
    }
  });
  test('all twelve 3D entrances have 80 independent frames and valid posters', skip: !Directory('../backend/assets/vip-rides-3d-v1').existsSync(), () async {
    for (var level = 1; level <= 12; level++) {
      final id = level.toString().padLeft(2, '0');
      final path = '/assets/vip-rides-3d-v1/vip$id';
      final movie = SvgaMovie.parse(File('../backend$path.svga').readAsBytesSync());
      expect(movie.duration, const Duration(seconds: 4));
      expect(movie.fps, 20);
      expect(movie.perFrame, hasLength(80));
      expect(movie.png, hasLength(80));
      final seen = <String>{};
      for (final frame in movie.perFrame) {
        final draw = frame.single;
        expect(seen.add(draw.key), isTrue);
        expect(draw.tx, greaterThanOrEqualTo(0));
        expect(draw.ty, greaterThanOrEqualTo(0));
        expect(draw.tx + draw.lw, lessThanOrEqualTo(movie.viewW));
        expect(draw.ty + draw.lh, lessThanOrEqualTo(movie.viewH));
        final codec = await ui.instantiateImageCodec(movie.png[draw.key]!);
        final image = (await codec.getNextFrame()).image;
        expect(image.width, draw.lw);
        expect(image.height, draw.lh);
        image.dispose();
        codec.dispose();
      }
      final poster = await ui.instantiateImageCodec(File('../backend$path.webp').readAsBytesSync());
      final image = (await poster.getNextFrame()).image;
      expect(image.width, lessThanOrEqualTo(200));
      image.dispose();
      poster.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('an unavailable vehicle releases the entrance queue', (tester) async {
    var finished = 0;
    await tester.pumpWidget(MaterialApp(home: CarEntryEffect(
      url: 'https://example.test/missing.webp', onDone: () => finished++,
    )));
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    expect(finished, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a cached vehicle finishes its entrance exactly once', (tester) async {
    const url = 'https://example.test/vip02.webp';
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xffcccc00), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await tester.runAsync(() => picture.toImage(2, 2));
    picture.dispose();
    const provider = NetworkImage(url);
    PaintingBinding.instance.imageCache.putIfAbsent(provider,
        () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image!))));
    var finished = 0;
    await tester.pumpWidget(MaterialApp(home: CarEntryEffect(url: url, onDone: () => finished++)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(finished, 0);
    await tester.pump(const Duration(seconds: 3));
    expect(finished, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: VipRidePreview(url: url))));
    await tester.tap(find.byTooltip('تكبير المركبة'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('إغلاق'), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('إغلاق'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await provider.evict();
  });
}
