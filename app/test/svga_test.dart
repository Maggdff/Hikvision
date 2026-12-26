import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/ui/svga.dart';
import 'package:app/core/vip_styles.dart';

void main() {
  test('uses the bundled royal lion and the eleven remote frame presets', () {
    for (var level=1;level<=12;level++){
      final id=level.toString().padLeft(2,'0');
      expect(vipFrameUrlForLevel({'framePreset':level}), level==12 ? 'assets/vip/regalia.svga' : '$voiceUpMedia/frames/vip$id.svga');
    }
  });
  test('all twelve server frames play a three-second loop through the production decoder', skip: !Directory('../backend/assets/vip-signature-v1').existsSync(), () {
    for (var level = 1; level <= 12; level++) {
      final id = level.toString().padLeft(2, '0');
      final path = '../backend/assets/vip-signature-v1/vip$id.svga';
      final movie = SvgaMovie.parse(File(path).readAsBytesSync());
      expect(movie.frameCount, 60);
      expect(movie.fps, 20);
      expect(movie.duration, const Duration(seconds: 3));
      for (var i = 0; i < movie.frameCount; i++) {
        final key = movie.perFrame[i].single.key;
        expect(movie.png.containsKey(key), isTrue);
        expect(key, endsWith('-${i.toString().padLeft(2, '0')}'));
      }
    }
  });
  test('rejects decompression bombs before parsing', () {
    final compressed = Uint8List.fromList(ZLibCodec().encode(Uint8List(65 * 1024 * 1024)));
    expect(() => SvgaMovie.parse(compressed), throwsFormatException);
  });
  test('rejects unterminated varints', () {
    final compressed = Uint8List.fromList(ZLibCodec().encode(List.filled(6, 128)));
    expect(() => SvgaMovie.parse(compressed), throwsFormatException);
  });
  test('winged horse includes six flight poses over 4.8 seconds', skip: !File('assets/gift_effects/winged_horse.svga').existsSync(), () {
    final movie = SvgaMovie.parse(File('assets/gift_effects/winged_horse.svga').readAsBytesSync());
    expect(movie.duration, const Duration(milliseconds: 4800));
    expect(movie.frameCount, 144);
    expect(movie.fps, 30);
    expect(movie.png.keys, containsAll(List.generate(6, (i) => 'pose$i')));
  });
  for (final entry in {'heart': 54, 'crown': 72, 'rocket': 84}.entries) {
    test('bundled ${entry.key} gift plays a complete scene', skip: !File('assets/gift_effects/${entry.key}.svga').existsSync(), () {
      final movie = SvgaMovie.parse(File('assets/gift_effects/${entry.key}.svga').readAsBytesSync());
      expect(movie.frameCount, entry.value);
      expect(movie.fps, 24);
      expect(movie.png.keys, containsAll(['hero', 'spark']));
      expect(movie.perFrame.skip(1).take(entry.value - 2).every((f) => f.isNotEmpty), isTrue);
    });
  }
  // ملفات SVGA لم تعد في المشروع (مستضافة خارجياً)؛ يُتخطى الاختبار إن لم تكن موجودة محلياً
  final hasVipFixture = File('test/fixtures/vip6_frame.svga').existsSync();
  final hasBugattiFixture = File('test/fixtures/bugatti_gift.svga').existsSync();

  test('vip6 frame parses: 119 frames @15fps, 400x400', skip: !hasVipFixture, () {
    final m = SvgaMovie.parse(File('test/fixtures/vip6_frame.svga').readAsBytesSync());
    expect(m.frameCount, 119);
    expect(m.fps, 15);
    expect(m.viewW, 400);
    expect(m.viewH, 400);
    expect(m.png.length, 119);
    expect(m.perFrame.every((f) => f.isNotEmpty), isTrue);
  });

  test('bugatti gift parses: 121 frames @15fps, 640x1138', skip: !hasBugattiFixture, () {
    final m = SvgaMovie.parse(File('test/fixtures/bugatti_gift.svga').readAsBytesSync());
    expect(m.frameCount, 121);
    expect(m.fps, 15);
    expect(m.viewW, 640);
    expect(m.viewH, 1138);
    expect(m.perFrame.where((f) => f.isNotEmpty).length, greaterThan(100));
  });
}
