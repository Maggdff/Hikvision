import 'package:flutter/material.dart';

import '../core/models.dart';
import 'svga.dart';
import 'widgets.dart';

class StoreEffectBadge extends StatelessWidget {
  const StoreEffectBadge({super.key, required this.effect});

  final StoreEffect effect;

  @override
  Widget build(BuildContext context) {
    final ring = effect.kind == 'ring';
    final url = effect.url;
    final color = ring ? const Color(0xFFFFB4C5) : const Color(0xFFFFD781);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xB823160E),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (url != null)
            SizedBox.square(dimension: 24, child: SvgaView(url: url))
          else
            Icon(ring ? Icons.favorite_rounded : Icons.workspace_premium,
                color: color, size: 14),
          const SizedBox(width: 5),
          Flexible(
              child: Text(
            effect.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: plex(12, color: color, w: FontWeight.w700),
          )),
        ]),
      ),
    );
  }
}

class StoreCardBackdrop extends StatelessWidget {
  const StoreCardBackdrop({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Stack(fit: StackFit.expand, children: [
          SvgaView(url: url, fit: BoxFit.cover),
          const ColoredBox(color: Color(0x55000000)),
        ]),
      );
}
