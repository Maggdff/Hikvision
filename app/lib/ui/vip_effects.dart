import 'package:flutter/material.dart';

import '../core/vip_styles.dart';
import 'svga.dart';
import 'vip_badge.dart';

/// تفضيل المشاهد: إخفاء مؤثرات دخول الآخرين (لا يُخفي دخول من لديه «لا يمكن إخفاء مؤثرات الدخول»).
class VipPrefs {
  static final ValueNotifier<bool> hideEntries = ValueNotifier(false);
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
    if (!widget.active) return widget.child;
    return AnimatedBuilder(
      animation: c,
      builder: (_, child) => CustomPaint(
        painter: _WavePainter(c.value, widget.color, widget.size),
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
    final gold = const Color(0xFFF6DD9C);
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
