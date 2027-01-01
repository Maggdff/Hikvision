import 'dart:ui' as ui;
import 'package:flutter/material.dart';

final giftEdgeFade = ValueNotifier<double>(.16);

void refreshGiftFade(Object? patch) {
  final value = patch is Map ? patch['giftFade'] : null;
  giftEdgeFade.value =
      value is int && value >= 0 && value <= 40 ? value / 100 : .16;
}

/// Composite only into the isolated, already scaled movie layer.
/// The two masks multiply the original alpha and soften the corners.
void paintGiftFade(Canvas canvas, Rect rect, double fraction) {
  if (fraction <= 0) return;
  final w = fraction.clamp(0.0, .4);
  const colors = [
    Color(0x00000000),
    Color(0x28000000),
    Color(0x80000000),
    Color(0xd7000000),
    Colors.black,
    Colors.black,
    Color(0xd7000000),
    Color(0x80000000),
    Color(0x28000000),
    Color(0x00000000)
  ];
  final stops = <double>[
    w * .25,
    w * .4375,
    w * .625,
    w * .8125,
    w,
    1 - w,
    1 - w * .8125,
    1 - w * .625,
    1 - w * .4375,
    1 - w * .25
  ];
  final mask = Paint()..blendMode = BlendMode.dstIn;
  for (final end in [rect.topRight, rect.bottomLeft]) {
    mask.shader = ui.Gradient.linear(rect.topLeft, end, colors, stops);
    canvas.drawRect(rect, mask);
  }
}
