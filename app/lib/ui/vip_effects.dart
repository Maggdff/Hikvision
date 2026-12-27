import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/assets.dart';
import '../core/vip_styles.dart';
import 'svga.dart';
import 'vip_badge.dart';

/// تفضيل المشاهد: إخفاء مؤثرات دخول الآخرين (لا يُخفي دخول من لديه «لا يمكن إخفاء مؤثرات الدخول»).
class VipPrefs {
  static final ValueNotifier<bool> hideEntries = ValueNotifier(false);
  static bool _loaded = false;

  /// يحمّل التفضيل المحفوظ مرة واحدة ويحفظ كل تغيير بعدها.
  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final sp = await SharedPreferences.getInstance();
      hideEntries.value = sp.getBool('hide_entries') ?? false;
    } catch (_) {}
    hideEntries.addListener(() async {
      try {
        (await SharedPreferences.getInstance()).setBool('hide_entries', hideEntries.value);
      } catch (_) {}
    });
  }
}

/// وابل: موجات لونية تتمدد حول الصورة أثناء تحدّث صاحب الامتياز.
class MicWave extends StatefulWidget {
  final bool active;
  final Color color;
  final double size;
  final Widget child;
  const MicWave({super.key, required this.active, required this.color, required this.size, required this.child});
  @override
  State<MicWave> createState() => _MicWaveState();
}

class _MicWaveState extends State<MicWave> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  @override
  void initState() {
    super.initState();
    if (widget.active) c.repeat();
  }

  @override
  void didUpdateWidget(MicWave old) {
    super.didUpdateWidget(old);
    if (widget.active && !c.isAnimating) c.repeat();
    if (!widget.active && c.isAnimating) c.stop();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // بنية ثابتة سواء تحدّث صاحب الصوت أم لا: لو أرجعنا `widget.child` وحده عند السكوت لتغيّر موضعه في الشجرة
    // عند بدء الكلام فيُعاد إنشاء الأفاتار وإطار SVGA (يختفي الإطار لحظة ثم يعود). لذلك نبدّل الرسّام فقط.
    return AnimatedBuilder(
      animation: c,
      builder: (_, child) => CustomPaint(
        painter: widget.active ? _WavePainter(c.value, widget.color, widget.size) : null,
        child: child,
      ),
      child: widget.child,
    );
  }
}

class _WavePainter extends CustomPainter {
  final double t;
  final Color color;
  final double base;
  _WavePainter(this.t, this.color, this.base);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      canvas.drawCircle(
        c,
        base / 2 + p * base * .45,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * (1 - p) + .6
          ..color = color.withValues(alpha: (1 - p) * .75),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.t != t || o.color != color;
}

/// تأثير الكتابة الملون: نص يتدرج لونه بحركة مستمرة.
class ColorTypingText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final int level;
  const ColorTypingText(this.text, {super.key, required this.style, required this.level});
  @override
  State<ColorTypingText> createState() => _ColorTypingTextState();
}

class _ColorTypingTextState extends State<ColorTypingText> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = kVipPalettes[(widget.level - 1).clamp(0, 11)];
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
          colors: [p.light, p.glow, p.gemLight, p.light],
          stops: const [0, .35, .7, 1],
          transform: GradientRotation(c.value * 6.2832),
        ).createShader(r),
        child: Text(widget.text, style: widget.style.copyWith(color: Colors.white)),
      ),
    );
  }
}

/// إعلان دخول VIP: شريط ذهبي، وتعبر السيارة عبره إن رُفعت لمستواه.
class EntryBanner extends StatelessWidget {
  final bool mystery;
  final String name;
  final VipStyle? style;
  final String? carUrl;
  const EntryBanner({super.key, required this.mystery, required this.name, this.style, this.carUrl});

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFF6DD9C);
    return Center(
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Container(
          margin: EdgeInsets.only(top: carUrl != null ? 30 : 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: const LinearGradient(colors: [Color(0x66C79A3E), Color(0x33F6DD9C)])),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(mystery ? Icons.masks : Icons.workspace_premium_rounded, size: 16, color: gold),
            const SizedBox(width: 6),
            if (!mystery && style != null) ...[VipTag(style!.level), const SizedBox(width: 6)],
            Flexible(child: Text(mystery ? 'دخل رجل غامض الغرفة للتو' : '$name دخل الغرفة', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: gold))),
          ]),
        ),
        if (carUrl != null)
          Positioned(
            top: -14,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 1, end: 0),
              duration: const Duration(milliseconds: 2400),
              curve: Curves.easeOutCubic,
              builder: (_, v, child) => Transform.translate(offset: Offset(v * 160, 0), child: Opacity(opacity: (1 - v * .6).clamp(0, 1), child: child)),
              child: isSvgaUrl(carUrl!)
                  ? SizedBox(width: 110, height: 56, child: SvgaView(url: carUrl!))
                  : Image.network(carUrl!, height: 40, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          ),
      ]),
    );
  }
}


class VipRidePreview extends StatelessWidget {
  final String url;
  const VipRidePreview({super.key, required this.url});

  Widget _art() {
    if (vipRideDuration(url) != null) return _CachedRidePreview(url: vipRemoteRideUrl(url));
    if (isSvgaUrl(url)) return SvgaView(url: url, showLoadStatus: true);
    return Image.network(url, fit: BoxFit.contain, errorBuilder: (_, __, ___) =>
        const Icon(Icons.broken_image_outlined));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      _art(),
      PositionedDirectional(
        end: 0,
        bottom: 0,
        child: IconButton(
          tooltip: 'تكبير المركبة',
          icon: const Icon(Icons.fullscreen_rounded),
          style: IconButton.styleFrom(backgroundColor: Colors.black45, foregroundColor: Colors.white),
          onPressed: () => showDialog<void>(
            context: context,
            barrierColor: Colors.black87,
            builder: (dialogContext) => SafeArea(
              child: Stack(fit: StackFit.expand, children: [
                _art(),
                PositionedDirectional(
                  top: 8,
                  end: 8,
                  child: IconButton(
                    tooltip: 'إغلاق',
                    color: Colors.white,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(dialogContext),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _CachedRidePreview extends StatefulWidget {
  const _CachedRidePreview({required this.url});
  final String url;

  @override
  State<_CachedRidePreview> createState() => _CachedRidePreviewState();
}

class _CachedRidePreviewState extends State<_CachedRidePreview> {
  late Future<Uint8List> _bytes = RemoteAssets.bytes(widget.url);

  @override
  void didUpdateWidget(covariant _CachedRidePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.url != oldWidget.url) _bytes = RemoteAssets.bytes(widget.url);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _bytes,
    builder: (_, state) {
      final bytes = state.data;
      if (bytes == null) {
        return Center(child: state.hasError
            ? const Icon(Icons.broken_image_outlined)
            : const CircularProgressIndicator());
      }
      return Image.memory(bytes, fit: BoxFit.contain);
    },
  );
}

/// سيارة الدخول بملء الشاشة مثل تأثير الهدية: SVGA يُنهي نفسه، أو صورة تعبر الشاشة ثم تتلاشى.
class CarEntryEffect extends StatefulWidget {
  final String url;
  final VoidCallback onDone;
  const CarEntryEffect({super.key, required this.url, required this.onDone});
  @override
  State<CarEntryEffect> createState() => _CarEntryEffectState();
}

class _CarEntryEffectState extends State<CarEntryEffect> with SingleTickerProviderStateMixin {
  AnimationController? c;
  bool loadingStarted = false;
  ImageProvider? _rideImage;

  @override
  void initState() {
    super.initState();
    if (isSvgaUrl(widget.url)) return;
    c = AnimationController(vsync: this,
        duration: vipRideDuration(widget.url) ?? const Duration(milliseconds: 3200))
      ..addStatusListener((st) {
        if (st == AnimationStatus.completed) widget.onDone();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (c == null || loadingStarted) return;
    loadingStarted = true;
    _startWhenReady();
  }

  Future<void> _startWhenReady() async {
    var failed = false;
    final ImageProvider image;
    final isFlowRide = vipRideDuration(widget.url) != null;
    if (isFlowRide) {
      try {
        final bytes = await RemoteAssets.bytes(vipRemoteRideUrl(widget.url))
            .timeout(const Duration(seconds: 12));
        if (!mounted) return;
        image = MemoryImage(bytes);
      } catch (_) {
        if (mounted) widget.onDone();
        return;
      }
    } else {
      image = NetworkImage(widget.url);
    }
    await precacheImage(image, context, onError: (_, __) => failed = true)
        .timeout(const Duration(seconds: 5), onTimeout: () { failed = true; });
    if (!mounted) return;
    if (failed) {
      widget.onDone();
    } else {
      if (isFlowRide) setState(() => _rideImage = image);
      c!.forward();
    }
  }

  @override
  void dispose() {
    c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (isSvgaUrl(widget.url)) {
      return IgnorePointer(child: SvgaView(url: widget.url, loop: false, fit: BoxFit.contain, onFinished: widget.onDone));
    }
    if (vipRideDuration(widget.url) != null) {
      final image = _rideImage;
      if (image == null) return const SizedBox.shrink();
      return IgnorePointer(child:FadeTransition(
        opacity:TweenSequence<double>([
          TweenSequenceItem(tween:Tween(begin:0.0,end:1.0),weight:3),
          TweenSequenceItem(tween:ConstantTween(1.0),weight:91),
          TweenSequenceItem(tween:Tween(begin:1.0,end:0.0),weight:6),
        ]).animate(c!),
        child:ColoredBox(color:Colors.black87,child:Image(image:image,fit:BoxFit.contain))));
    }
    final w = MediaQuery.sizeOf(context).width;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: c!,
        child: Center(child: Image.network(widget.url, width: w * .9, fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const SizedBox.shrink())),
        builder: (_, vehicle) {
          final t = c!.value;
          final x = w * .6 - (w * 1.2) * Curves.easeInOut.transform(t);
          final fade = t < .12 ? t / .12 : (t < .8 ? 1.0 : 1 - (t - .8) / .2);
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(x, 0),
              child: vehicle,
            ),
          );
        },
      ),
    );
  }
}
