import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/vip_styles.dart';
import 'vip_stage.dart';
import 'svga.dart';
import 'widgets.dart';

/// The same compositions are used for previews and live room/profile content.
Widget _skin(VipStyle vip, String key, Widget fallback,
    {BoxFit fit = BoxFit.fill}) {
  final url = vip.skin(key);
  if (url == null) return fallback;
  if (Uri.tryParse(url)?.path.toLowerCase().endsWith('.svga') == true) {
    return SvgaView(url: url, fit: fit, placeholder: fallback);
  }
  return Image.network(url,
      fit: fit,
      cacheWidth: 960,
      errorBuilder: (_, __, ___) => fallback,
      frameBuilder: (_, image, frame, sync) =>
          sync || frame != null ? image : fallback);
}

class NameOverlay extends StatelessWidget {
  final VipStyle? vip;
  final Widget child;
  const NameOverlay(this.vip, this.child, {super.key});

  @override
  Widget build(BuildContext context) {
    final url = vip?.skin('colored_name') ?? vip?.skin('colored_nick');
    if (url == null || MediaQuery.disableAnimationsOf(context)) return child;
    return Stack(alignment: Alignment.center, children: [
      child,
      Positioned.fill(child: IgnorePointer(child: ExcludeSemantics(
        child: RepaintBoundary(child: SvgaView(url: url, fit: BoxFit.fill)),
      ))),
    ]);
  }
}

class VipName extends StatelessWidget {
  final String name;
  final VipStyle? vip;
  final TextStyle style;
  final bool decorated;
  const VipName(this.name, this.vip, this.style,
      {super.key, this.decorated = true});
  @override
  Widget build(BuildContext context) {
    final v = vip;
    final color = v?.nameColor ?? style.color;
    final label = NameOverlay(v, Text(name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style.copyWith(
            color: color,
            fontWeight:
                v?.nameColor == null ? style.fontWeight : FontWeight.w800)));
    if (v?.skin('colored_name') != null || v?.skin('colored_nick') != null) return label;
    if (v == null || !v.has('colored_nick') || name.isEmpty) return label;
    final dark = (style.color?.computeLuminance() ?? 1) < .25;
    final base = dark ? Color.lerp(color, Colors.black, .4)! : color!;
    final shine = dark ? const Color(0xffdf7917) : const Color(0xfffff9d9);
    return RepaintBoundary(
        child: Stack(alignment: Alignment.center, children: [
      Padding(
          padding: EdgeInsets.only(bottom: decorated ? 9 : 0),
          child: TweenAnimationBuilder<double>(
              duration: const Duration(milliseconds: 2300),
              tween: Tween(begin: -.6, end: 1.6),
              child: label,
              builder: (_, t, child) => ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (r) => LinearGradient(
                          colors: [base, shine, base],
                          begin: Alignment(2 * t - 1.7, -.4),
                          end: Alignment(2 * t - .3, .4))
                      .createShader(r),
                  child: child))),
      if (decorated)
        Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 10,
            child: Image.asset('assets/vip/flourish.webp', fit: BoxFit.fill))
    ]));
  }
}

class VipBubble extends StatelessWidget {
  final VipStyle vip;
  final Widget child;
  const VipBubble(this.vip, {super.key, required this.child});
  @override
  Widget build(BuildContext context) =>
      Stack(alignment: Alignment.center, children: [
        Positioned.fill(
            child: _skin(
                vip,
                'exclusive_bubble',
                Image.asset('assets/vip/bubble.webp',
                    fit: BoxFit.fill,
                    centerSlice: const Rect.fromLTRB(25, 17, 171, 27)))),
        ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46, minWidth: 78),
            child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                child: child)),
      ]);
}

class VipArrival extends StatelessWidget {
  final VipStyle vip;
  final String uid, name;
  const VipArrival(this.vip, this.uid, this.name, {super.key});
  @override
  Widget build(BuildContext context) => Center(
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 410),
          child: AspectRatio(
              aspectRatio: 4.15,
              child: LayoutBuilder(builder: (_, box) {
                final h = box.maxHeight;
                return Stack(
                    alignment: Alignment.center,
                    fit: StackFit.expand,
                    children: [
                      _skin(
                          vip,
                          'entry_effects',
                          Image.asset('assets/vip/arrival.webp',
                              fit: BoxFit.fill)),
                      Positioned(
                          left: 0,
                          top: 0,
                          width: h,
                          height: h,
                          child: Image.asset(vipCrest(vip.level))),
                      Positioned(
                          right: h * .13,
                          top: h * .185,
                          child: Container(
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: imperialGold,
                                  border:
                                      Border.all(color: goldInk, width: 1.4)),
                              padding: const EdgeInsets.all(2),
                              child: Avatar(
                                  name: name, key2: uid, size: h * .63 - 7))),
                      Padding(
                          padding: EdgeInsets.fromLTRB(
                              h * .89, h * .26, h * .85, h * .22),
                          child: Center(
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                      '${name.isEmpty ? 'عضو' : name} دخل الغرفة',
                                      style: kufi(h * .205,
                                          color: goldInk, w: FontWeight.w800),
                                      maxLines: 1)))),
                    ]);
              }))));
}

class VipPortrait extends StatelessWidget {
  final VipStyle vip;
  final String uid, name;
  const VipPortrait(this.vip, this.uid, this.name, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
      width: 290,
      height: 118,
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(
            child: _skin(vip, 'profile_effect',
                Image.asset('assets/vip/wings.webp', fit: BoxFit.contain),
                fit: BoxFit.contain)),
        Padding(
            padding: const EdgeInsets.only(top: 22),
            child: Container(
                decoration: const BoxDecoration(
                    shape: BoxShape.circle, gradient: imperialGold),
                padding: const EdgeInsets.all(2),
                child: Avatar(name: name, key2: uid, size: 60))),
      ]));
}

class VipDecoration extends StatelessWidget {
  final VipStyle vip;
  const VipDecoration(this.vip, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
      height: 24,
      width: 175,
      child: Stack(fit: StackFit.expand, children: [
        _skin(vip, 'profile_decor',
            Image.asset('assets/vip/flourish.webp', fit: BoxFit.contain)),
        if (vip.skin('profile_decor') == null)
          Center(child: Image.asset(vipCrest(vip.level))),
      ]));
}

class VipBackdrop extends StatefulWidget {
  final VipStyle vip;
  final bool card;
  const VipBackdrop(this.vip, {super.key, this.card = false});
  @override
  State<VipBackdrop> createState() => _VipBackdropState();
}

class _VipBackdropState extends State<VipBackdrop>
    with SingleTickerProviderStateMixin {
  late final _time =
      AnimationController(vsync: this, duration: const Duration(seconds: 5));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.stop();
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vip;
    final scene = Transform.flip(
        flipX: true,
        child: Image.asset(vipScene(v.level),
            fit: BoxFit.cover, alignment: Alignment.centerRight));
    return Stack(fit: StackFit.expand, children: [
      if (widget.card)
        scene
      else
        _skin(v, 'animated_cover', scene, fit: BoxFit.cover),
      DecoratedBox(
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: widget.card
                      ? const [Color(0x55211208), Color(0xff1d1714)]
                      : const [Color(0x00100502), Color(0x99201005)]))),
      RepaintBoundary(
          child: CustomPaint(painter: _Sparks(_time, vipAccent(v.level)))),
    ]);
  }
}

class _Sparks extends CustomPainter {
  final Animation<double> time;
  final Color color;
  _Sparks(this.time, this.color) : super(repaint: time);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    for (int i = 0; i < 23; i++) {
      final t = (time.value * (i % 2 + 1) + i * .618) % 1;
      final x = size.width * (.045 + .91 * ((i * .38197) % 1)) +
          5 * math.sin(t * math.pi * 2 + i);
      final y = size.height * (1 - t);
      final r = (1 + i % 3) * math.sin(math.pi * t);
      p.color = Color.lerp(color, Colors.white, .55)!
          .withValues(alpha: .82 * math.sin(math.pi * t));
      canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: r * .65, height: r * 2),
          p);
      if (i % 3 == 0) {
        canvas.drawOval(
            Rect.fromCenter(
                center: Offset(x, y), width: r * 2, height: r * .65),
            p);
      }
    }
  }

  @override
  bool shouldRepaint(_Sparks old) => old.time != time || old.color != color;
}
