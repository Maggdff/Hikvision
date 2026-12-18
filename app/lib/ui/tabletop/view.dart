import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'geometry.dart';
import 'models.dart';

class TableGraphics {
  static final enabled = ValueNotifier<bool>(true);
  static const _key = 'table_mesh_v1';
  static Future<void> restore() async {
    try {
      enabled.value =
          (await SharedPreferences.getInstance()).getBool(_key) ?? true;
    } catch (_) {
      // Preferences can be unavailable during an offline startup.
    }
  }

  static Future<void> toggle() async {
    enabled.value = !enabled.value;
    try {
      await (await SharedPreferences.getInstance())
          .setBool(_key, enabled.value);
    } catch (_) {
      // The active session still uses the chosen mode.
    }
  }
}

class GraphicsButton extends StatelessWidget {
  const GraphicsButton({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: TableGraphics.enabled,
        builder: (_, on, child) => IconButton(
          tooltip:
              on ? 'استخدام الرسوم الخفيفة' : 'تشغيل المجسّمات ثلاثية الأبعاد',
          onPressed: TableGraphics.toggle,
          icon: Icon(on ? Icons.view_in_ar_rounded : Icons.grid_view_rounded),
        ),
      );
}

class TableObject extends StatelessWidget {
  final Mesh model;
  final Mesh? details;
  final double yaw, pitch, roll, zoom;
  final bool dynamicView;
  final Widget? flat;
  const TableObject(this.model,
      {super.key,
      this.details,
      this.flat,
      this.yaw = 0,
      this.pitch = .32,
      this.roll = 0,
      this.zoom = 1,
      this.dynamicView = false});

  @override
  Widget build(BuildContext context) {
    final art = RepaintBoundary(
        child: CustomPaint(
            painter: TableObjectPainter(
                model, details, yaw, pitch, roll, zoom, dynamicView),
            size: Size.infinite));
    if (flat == null) return art;
    return ValueListenableBuilder<bool>(
      valueListenable: TableGraphics.enabled,
      child: art,
      builder: (_, on, child) => on ? child! : flat!,
    );
  }
}

class TableObjectPainter extends CustomPainter {
  final Mesh model;
  final Mesh? details;
  final double yaw, pitch, roll, zoom;
  final bool dynamicView;
  const TableObjectPainter(this.model, this.details, this.yaw, this.pitch,
      this.roll, this.zoom, this.dynamicView);
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final center = size.center(Offset.zero);
    final scale = size.width * zoom;
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(center.dx + size.width * .022, size.height * .868),
            width: size.width * .64,
            height: size.height * .103),
        Paint()
          ..color = const Color(0x8504070d)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.height * .039));
    for (final layer in [model, if (details != null) details!]) {
      TableRenderer.draw(canvas, layer, center, scale,
          yaw: yaw, pitch: pitch, roll: roll, cache: !dynamicView);
    }
  }

  @override
  bool shouldRepaint(TableObjectPainter oldDelegate) =>
      oldDelegate.model != model ||
      oldDelegate.details != details ||
      oldDelegate.yaw != yaw ||
      oldDelegate.pitch != pitch ||
      oldDelegate.roll != roll ||
      oldDelegate.zoom != zoom;
}

class RollingDie extends StatelessWidget {
  final int? value;
  final double progress;
  final bool waiting, rolling;
  const RollingDie(
      {super.key,
      required this.value,
      this.progress = 1,
      this.waiting = false,
      this.rolling = false});

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final moving = rolling && !reduce;
    final t = progress.clamp(0.0, 1.0);
    final (yaw, pitch) = dieAngles(value ?? 1);
    final remaining = moving ? (waiting ? 1 - t : (1 - t) * (1 - t)) : 0.0;
    final jump = moving ? (waiting ? 0.42 : math.sin(math.pi * t).abs()) : 0.0;
    final idle = value == null && !moving;
    return Semantics(
        label: rolling
            ? 'النرد يدور'
            : idle
                ? 'ارم النرد'
                : 'نتيجة النرد $value',
        child: SizedBox.square(
          dimension: 96,
          child: Transform.translate(
              offset: Offset(0, -jump * 12),
              child: TableObject(
                TableModels.die,
                details: TableModels.dots,
                pitch: idle ? 0.44 : pitch + remaining * math.pi * 4,
                yaw: idle ? -.55 : yaw + remaining * math.pi * 6,
                roll: idle ? -.12 : jump * .41,
                zoom: 1.06 - .25 * jump,
                dynamicView: moving,
              )),
        ));
  }
}
