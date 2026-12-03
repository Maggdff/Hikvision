import 'dart:math' as math;
import 'package:flutter/material.dart';

/// إيموجي متحرك بالكود: نبض وتمايل مستمران بإيقاع يختلف قليلاً لكل رمز، بلا ملفات خارجية.
class AnimatedEmoji extends StatefulWidget {
  final String emoji;
  final double size;
  final bool burst; // true: يطفو لأعلى ويتلاشى مرة واحدة (فوق مقعد المرسل)
  final VoidCallback? onDone;
  const AnimatedEmoji({super.key, required this.emoji, this.size = 32, this.burst = false, this.onDone});
  @override
  State<AnimatedEmoji> createState() => _AnimatedEmojiState();
}

class _AnimatedEmojiState extends State<AnimatedEmoji> with SingleTickerProviderStateMixin {
  late final AnimationController c;

  @override
  void initState() {
    super.initState();
    final seed = widget.emoji.runes.fold<int>(0, (a, b) => a + b);
    c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.burst ? 2600 : 900 + (seed % 5) * 120));
    if (widget.burst) {
      c.addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onDone?.call();
      });
      c.forward();
    } else {
      c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) {
        final t = c.value;
        if (widget.burst) {
          // يكبر بقفزة ثم يطفو ويتلاشى
          final pop = Curves.elasticOut.transform((t / .25).clamp(0.0, 1.0));
          final fade = t < .7 ? 1.0 : (1 - (t - .7) / .3);
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(math.sin(t * 10) * 4, -46 * t),
              child: Transform.scale(scale: .4 + .9 * pop, child: Text(widget.emoji, style: TextStyle(fontSize: widget.size))),
            ),
          );
        }
        final e = Curves.easeInOut.transform(t);
        return Transform.rotate(
          angle: (e - .5) * .35,
          child: Transform.scale(scale: .9 + .22 * e, child: Text(widget.emoji, style: TextStyle(fontSize: widget.size))),
        );
      },
    );
  }
}

/// الرموز المتاحة (تُرسل كرسالة من رمز واحد، فتعرضها الغرفة متحركة).
const kRoomEmojis = ['😂', '😍', '👏', '🔥', '❤️', '👍', '😮', '😢', '🎉', '🙏', '😎', '🤣', '💯', '🌹', '🥰', '😅'];
