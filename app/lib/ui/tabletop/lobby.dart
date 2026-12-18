import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../widgets.dart';
import 'models.dart';
import 'view.dart';

/// The lobby renders the game mesh itself. No idle ticker while waiting for a player.
class LobbyPreview extends StatefulWidget {
  final String kind;
  const LobbyPreview(this.kind, {super.key});
  @override
  State<LobbyPreview> createState() => _LobbyPreviewState();
}

class _LobbyPreviewState extends State<LobbyPreview>
    with SingleTickerProviderStateMixin {
  late final angle = AnimationController.unbounded(vsync: this);
  static const tips = {
    'orbit': 'صِل أربع جواهر. يمكنك سحب جوهرة سفلية مرة واحدة.',
    'chess': 'اختر قطعة لرؤية النقلات القانونية، ثم اختر المربع.',
    'carrom': 'حدّد مكان الضارب ثم اضبط اتجاه الضربة وقوّتها.',
    'domino': 'طابق عدد النقاط مع أحد طرفي السلسلة.',
    'ludo': 'ارمِ النرد ثم اختر إحدى القطع المتاحة.',
    'uno': 'طابق اللون أو الرمز، وتخلّص من أوراقك أولًا.',
    'wheel': 'أدر العجلة في دورك لتجميع النقاط.',
  };
  @override
  void dispose() {
    angle.dispose();
    super.dispose();
  }

  void _turn(double delta) {
    angle.value = (angle.value + delta) % (2 * math.pi);
  }

  Widget _model(double spin) {
    // Restrict the viewing arc for single sided faces.
    final arc = math.sin(spin - .33);
    return switch (widget.kind) {
      'chess' => TableObject(TableModels.chess('n', true),
          pitch: .27, yaw: spin - .38, dynamicView: spin != 0),
      'domino' => TableObject(TableModels.slab,
          details: TableModels.domino('64'),
          pitch: .43,
          yaw: arc * .92,
          roll: .51,
          dynamicView: spin != 0),
      'orbit' => TableObject(TableModels.jewel(0),
          pitch: 1.12 + arc * .48, roll: spin - .2, dynamicView: spin != 0),
      'carrom' => TableObject(TableModels.puck('q'),
          pitch: 1.01 + arc * .72, roll: spin, dynamicView: spin != 0),
      'uno' => TableObject(TableModels.deck,
          pitch: -.34, yaw: spin - .48, roll: .12, dynamicView: spin != 0),
      'ludo' => TableObject(TableModels.die,
          details: TableModels.dots,
          pitch: .47 + arc * .39,
          yaw: spin - .52,
          roll: .18,
          dynamicView: spin != 0),
      _ => TableObject(TableModels.puck('coin'),
          pitch: 1 + arc * .63, roll: spin, dynamicView: spin != 0),
    };
  }

  @override
  Widget build(BuildContext context) {
    if (!tips.containsKey(widget.kind)) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
        valueListenable: TableGraphics.enabled,
        builder: (context, on, child) {
          return Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xff414964)),
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                      colors: [Color(0xff181e35), Color(0xff223856)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft)),
              child: Row(children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(tips[widget.kind]!, style: plex(14, height: 1.48)),
                      if (on) ...[
                        const SizedBox(height: 8),
                        Text('اسحب لتدوير المجسّم',
                            style: plex(12, color: const Color(0xfff5cd85)))
                      ],
                    ])),
                if (on)
                  Semantics(
                      label: 'تدوير المجسّم',
                      onIncrease: () => _turn(.5),
                      onDecrease: () => _turn(-.5),
                      child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragStart: (_) => angle.stop(),
                          onHorizontalDragUpdate: (d) =>
                              _turn(d.delta.dx * .029),
                          onHorizontalDragEnd: (d) {
                            final velocity =
                                (d.velocity.pixelsPerSecond.dx * .011)
                                    .clamp(-7.0, 7.0);
                            if (velocity.abs() > .25 &&
                                !MediaQuery.disableAnimationsOf(context)) {
                              angle.animateWith(FrictionSimulation(
                                  .013, angle.value, velocity,
                                  tolerance: const Tolerance(velocity: .025)));
                            }
                          },
                          child: SizedBox.square(
                              dimension: 106,
                              child: AnimatedBuilder(
                                  animation: angle,
                                  builder: (_, child) =>
                                      _model(angle.value))))),
              ]));
        });
  }
}
