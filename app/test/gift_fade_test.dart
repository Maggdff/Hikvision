import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:app/ui/gift_fade.dart';

void main() {
  test('edges disappear, center retains alpha, room layer is untouched',
      () async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const rect = ui.Rect.fromLTWH(10, 20, 200, 100);
    canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 220, 140),
        ui.Paint()..color = const ui.Color(0xff0000ff));
    canvas.saveLayer(rect, ui.Paint());
    canvas.drawRect(rect, ui.Paint()..color = const ui.Color(0xffff0000));
    paintGiftFade(canvas, rect, .16);
    canvas.restore();
    final scene = recorder.endRecording();
    final img = await scene.toImage(220, 140);
    final bytes = await img.toByteData();
    int red(int x, int y) => bytes!.getUint8((220 * y + x) * 4);
    expect(red(12, 70), 0);
    expect(red(207, 70), 0);
    expect(red(110, 22), 0);
    expect(red(110, 118), 0);
    expect(red(110, 30), inInclusiveRange(120, 145));
    expect(red(110, 70), 255);
    expect(bytes!.getUint8((220 * 70 + 12) * 4 + 2), 255);
    img.dispose();
    scene.dispose();
  });
  test('patch adjusts or disables feathering and rollback restores defaults',
      () {
    refreshGiftFade({'giftFade': 30});
    expect(giftEdgeFade.value, .30);
    refreshGiftFade({'giftFade': 0});
    expect(giftEdgeFade.value, 0);
    refreshGiftFade(null);
    expect(giftEdgeFade.value, .16);
  });
}
