import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:app/core/prepare_photo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('large profile photos are resized without stretching', () async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xff109090), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final source = await picture.toImage(1600, 800);
    final png = await source.toByteData(format: ui.ImageByteFormat.png);
    final padded = Uint8List(1600000)..setAll(0, png!.buffer.asUint8List());
    final result = await preparePhoto(padded, allowGif: false);
    expect(result.length, lessThanOrEqualTo(1500000));
    final codec = await ui.instantiateImageCodec(result);
    final image = (await codec.getNextFrame()).image;
    expect(image.width, 560);
    expect(image.height, 280);
    image.dispose();
    codec.dispose();
    source.dispose();
    picture.dispose();
  });
  test('animated avatar preserves bytes and respects upload limit', () async {
    final b = Uint8List(2000)..setAll(0, 'GIF89a'.codeUnits);
    expect(await preparePhoto(b, allowGif: true), same(b));
    final large = Uint8List(1500001)..setAll(0, b);
    await expectLater(
        preparePhoto(large, allowGif: true), throwsFormatException);
  });
}
