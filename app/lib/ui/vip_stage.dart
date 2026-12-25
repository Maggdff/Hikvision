import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'widgets.dart';

const goldInk = Color(0xffffe3a6);
const imperialGold = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color(0xfffffae0),
    Color(0xffffdf8c),
    Color(0xffd89744),
    Color(0xffffdd8d)
  ],
  stops: [0, .38, .8, 1],
);

const _names = [
  'صقر الصحراء',
  'ثعلب القمر',
  'أيل الزمرّد',
  'نمر الجليد',
  'بومة الليل',
  'بجعة الورد',
  'طائر العنقاء',
  'جواد الياقوت',
  'تنين اليشم',
  'الحصان المجنّح',
  'الفهد الأسود',
  'الأسد الملكي'
];
const _colors = [
  0xffef9c43,
  0xffbb8ff8,
  0xff42ce9b,
  0xff65c1ff,
  0xffba78fe,
  0xffff92b2,
  0xffff7727,
  0xffed4848,
  0xff20d9cc,
  0xffbddfff,
  0xffebb65f,
  0xffffbf48
];
int _index(int level) => (level - 1).clamp(0, 11);
String vipTitle(int level) => _names[_index(level)];
Color vipAccent(int level) => Color(_colors[_index(level)]);
String vipScene(int level) => 'assets/vip/scene${_index(level) + 1}.webp';
String vipCrest(int level) => 'assets/vip/crest${_index(level) + 1}.webp';

Widget ornament(String id, {double? width}) =>
    Image.asset('assets/vip/$id.webp',
        width: width,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        filterQuality: FilterQuality.medium);

class VipPlaque extends StatelessWidget {
  final String title;
  final bool red;
  const VipPlaque(this.title, {super.key, this.red = false});
  @override
  Widget build(BuildContext context) => AspectRatio(
      aspectRatio: red ? 4.15 : 5,
      child:
          Stack(fit: StackFit.expand, alignment: Alignment.center, children: [
        ornament(red ? 'crimson' : 'onyx'),
        FractionallySizedBox(
            widthFactor: .68,
            heightFactor: .51,
            child: FittedBox(
                child: Text(title,
                    maxLines: 1,
                    style: plex(19,
                        w: FontWeight.w800, color: goldInk, height: 1.15)))),
      ]));
}

/// A tier-specific backdrop with an independently lit jewel, orbit and floating dust.
class VipStage extends StatefulWidget {
  final int level;
  final VoidCallback onPreview;
  final String name;
  const VipStage(
      {super.key,
      required this.level,
      required this.name,
      required this.onPreview});
  @override
  State<VipStage> createState() => _VipStageState();
}

class _VipStageState extends State<VipStage>
    with SingleTickerProviderStateMixin {
  late final clock =
      AnimationController(vsync: this, duration: const Duration(seconds: 7));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) || !TickerMode.of(context)) {
      clock.stop();
    } else if (!clock.isAnimating) {
      clock.repeat();
    }
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final level = widget.level;
    final accent = vipAccent(level);
    return LayoutBuilder(builder: (context, b) {
      final w = b.maxWidth;
      return Semantics(
          button: true,
          label: 'معاينة ${vipTitle(level)}',
          child: GestureDetector(
            onTap: widget.onPreview,
            child: SizedBox(
                height: w * .77,
                child: Stack(fit: StackFit.expand, children: [
                  Image.asset(vipScene(level),
                      fit: BoxFit.cover,
                      alignment: const Alignment(.55, 0),
                      excludeFromSemantics: true),
                  const DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                        Color(0x99100705),
                        Colors.transparent,
                        Colors.transparent,
                        Color(0xff100c09)
                      ],
                              stops: [
                        0,
                        .13,
                        .66,
                        1
                      ]))),
                  const DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                              colors: [Color(0x88140803), Colors.transparent],
                              stops: [0, .57]))),
                  Positioned(
                      left: .012 * w,
                      top: w * .024,
                      width: w * .425,
                      child: Column(children: [
                        FittedBox(
                            child: ShaderMask(
                                blendMode: BlendMode.srcIn,
                                shaderCallback: imperialGold.createShader,
                                child: Text('VIP $level',
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                        fontFamily: 'serif',
                                        fontSize: w * .072,
                                        height: 1.06,
                                        letterSpacing: 1.4,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white)))),
                        SizedBox(height: w * .009),
                        FittedBox(
                            child: Text(vipTitle(level),
                                style: plex(w * .038,
                                    color: goldInk,
                                    w: FontWeight.w700,
                                    height: 1.3))),
                      ])),
                  Positioned(
                      left: w * .025,
                      top: w * .565,
                      width: w * .4,
                      child: ornament('pedestal')),
                  Positioned(
                      left: w * .013,
                      top: w * .165,
                      width: w * .422,
                      height: w * .422,
                      child: DecoratedBox(
                          decoration: BoxDecoration(
                              gradient: RadialGradient(colors: [
                        accent.withValues(alpha: .5),
                        Colors.transparent
                      ])))),
                  Positioned.fill(
                      child: RepaintBoundary(
                          child: CustomPaint(painter: _Orbit(clock, accent)))),
                  Positioned(
                      left: w * .051,
                      top: w * .194,
                      width: w * .348,
                      height: w * .366,
                      child: RepaintBoundary(
                          child: AnimatedBuilder(
                              animation: clock,
                              child: Image.asset(vipCrest(level),
                                  fit: BoxFit.contain,
                                  filterQuality: FilterQuality.medium,
                                  excludeFromSemantics: true),
                              builder: (_, child) {
                                final t = clock.value * math.pi * 2;
                                final x = (clock.value * 2 % 1) * 4 - 1.5;
                                return Transform.translate(
                                    offset:
                                        Offset(0, w * .011 * math.sin(t * 2)),
                                    child: ShaderMask(
                                        blendMode: BlendMode.srcATop,
                                        shaderCallback: (rect) =>
                                            LinearGradient(
                                                begin: Alignment(x - .32, -.16),
                                                end: Alignment(x + .32, .16),
                                                colors: const [
                                                  Colors.transparent,
                                                  Color(0x66fff6d2),
                                                  Colors.transparent
                                                ]).createShader(rect),
                                        child: child));
                              }))),
                  Positioned(
                      left: w * .015,
                      top: w * .649,
                      width: w * .42,
                      child: VipPlaque(widget.name)),
                  Positioned(
                      bottom: 10,
                      right: 16,
                      child: Icon(Icons.fullscreen_rounded,
                          color: goldInk.withValues(alpha: .87), size: 23)),
                ])),
          ));
    });
  }
}

class _Orbit extends CustomPainter {
  final Animation<double> clock;
  final Color accent;
  _Orbit(this.clock, this.accent) : super(repaint: clock);
  @override
  void paint(Canvas c, Size s) {
    final t = clock.value, w = s.width;
    final center = Offset(.225 * w, .378 * w);
    final gold = Paint()..color = goldInk;
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    final radius = .19 * w;
    final ring = Rect.fromCircle(center: center, radius: radius);
    halo.shader = SweepGradient(colors: [
      Colors.transparent,
      goldInk.withValues(alpha: .78),
      Colors.transparent,
      accent,
      Colors.transparent
    ], stops: const [
      0,
      .2,
      .31,
      .78,
      1
    ], transform: GradientRotation(t * 2 * math.pi))
        .createShader(ring);
    c.drawCircle(center, radius, halo);
    for (var i = 0; i < 3; i++) {
      final a = math.pi * 2 * (t + i / 3);
      final p = center + Offset(math.cos(a), math.sin(a)) * radius;
      final r = w * (.009 + .009 * math.pow(math.cos(3 * a + 2 * i), 2));
      c.drawCircle(
          p,
          r * 2,
          Paint()
            ..shader =
                RadialGradient(colors: [goldInk, accent.withValues(alpha: 0)])
                    .createShader(Rect.fromCircle(center: p, radius: r * 2)));
      c.drawPath(
          Path()
            ..moveTo(p.dx, p.dy - r * 1.6)
            ..lineTo(p.dx + r * .26, p.dy)
            ..lineTo(p.dx, p.dy + r * 1.6)
            ..lineTo(p.dx - r * .26, p.dy)
            ..close(),
          gold);
    }
    final rng = math.Random(872);
    for (int i = 0; i < 42; i++) {
      final phase = rng.nextDouble() * math.pi * 2;
      final h = (rng.nextDouble() + t * (1 + i % 3)) % 1;
      final p = Offset(w * (rng.nextDouble() + .024 * math.sin(phase + h * 5)),
          s.height * (1 - h));
      gold.color = goldInk.withValues(
          alpha: (.44 + .41 * math.sin(phase + t * math.pi * 8)) *
              math.sin(h * math.pi));
      c.drawCircle(p, w * (.001 + .002 * rng.nextDouble()), gold);
    }
  }

  @override
  bool shouldRepaint(_Orbit old) => old.accent != accent || old.clock != clock;
}
