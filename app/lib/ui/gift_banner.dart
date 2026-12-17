import 'package:flutter/material.dart';
import '../core/catalog.dart';
import '../core/icons.dart';

import 'widgets.dart';

/// بيانات لافتة هدية كبيرة.
class GiftBannerData {
  final String giftId, giftName, sender, recipient;
  final String senderId, recipientId;
  final int price, count;
  const GiftBannerData({required this.giftId, required this.giftName, required this.sender, required this.recipient, required this.senderId, required this.recipientId, required this.price, this.count = 1});
  bool canCombine(GiftBannerData next) =>
      recipientId.isNotEmpty && giftId == next.giftId && price == next.price &&
      senderId == next.senderId && recipientId == next.recipientId;
  GiftBannerData repeated() => GiftBannerData(
    giftId: giftId, giftName: giftName, sender: sender, recipient: recipient,
    senderId: senderId, recipientId: recipientId, price: price, count: count + 1,
  );
  bool get grand => price >= 1000;
}

/// لافتة هدية كبيرة تنزلق من أعلى الغرفة وتبقى ثواني ثم تخرج. للهدايا المتوسطة فما فوق.
class GiftBanner extends StatefulWidget {
  final GiftBannerData data;
  final VoidCallback onDone;
  const GiftBanner({super.key, required this.data, required this.onDone});
  @override
  State<GiftBanner> createState() => _GiftBannerState();
}

class _GiftBannerState extends State<GiftBanner> with SingleTickerProviderStateMixin {
  late final AnimationController c;

  @override
  void initState() {
    super.initState();
    c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.data.grand ? 5200 : 3800))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onDone();
      })
      ..forward();
  }

  @override
  void didUpdateWidget(GiftBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.count != widget.data.count) c.forward(from: .16);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final icon = Catalog.iconUrl(d.giftId);
    return AnimatedBuilder(
      animation: c,
      builder: (_, child) {
        final enter = Curves.easeOut.transform((c.value / .14).clamp(0.0, 1.0));
        final exit = Curves.easeIn.transform(((c.value - .88) / .12).clamp(0.0, 1.0));
        return FractionalTranslation(
          translation: Offset(1 - enter + exit, 0),
          child: Opacity(opacity: 1 - exit, child: child),
        );
      },
      child: Row(textDirection: TextDirection.rtl, children: [
        Expanded(child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: const Color(0xCC201B25),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(textDirection: TextDirection.rtl, children: [
            Avatar(name: d.sender, key2: d.senderId, size: 28),
            const SizedBox(width: 4),
            Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(d.sender, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(11, w: FontWeight.w700)),
              Text('${d.giftName} إلى ${d.recipient}', maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(9)),
            ])),
            if (icon != null)
              Image.network(icon, width: 23, height: 23, errorBuilder: (_, __, ___) => Icn(Ic.forGift(d.giftId), size: 23, color: const Color(0xFFFFDA75)))
            else
              Icn(Ic.forGift(d.giftId), size: 23, color: const Color(0xFFFFDA75)),
          ]),
        )),
        const SizedBox(width: 3),
        TweenAnimationBuilder<double>(
          key: ValueKey(d.count),
          tween: Tween(begin: 1.3, end: 1.0),
          duration: const Duration(milliseconds: 230),
          builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
          child: Text('×${d.count}', textDirection: TextDirection.ltr,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic, shadows: [Shadow(color: Colors.black87, blurRadius: 4)])),
        ),
      ]),
    );
  }
}
