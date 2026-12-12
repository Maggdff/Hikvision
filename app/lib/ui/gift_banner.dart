import 'package:flutter/material.dart';
import '../core/catalog.dart';
import '../core/icons.dart';
import '../core/models.dart';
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
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final colors = d.grand
        ? const [Color(0xFF7A2BD6), Color(0xFFE0457B), Color(0xFFFFB02E)]
        : const [Color(0xFF2B5BD6), Color(0xFF2FB7C9)];
    final icon = Catalog.iconUrl(d.giftId);
    return AnimatedBuilder(
      animation: c,
      builder: (_, child) {
        final t = c.value;
        final inT = Curves.easeOutBack.transform((t / .12).clamp(0.0, 1.0));
        final outT = Curves.easeIn.transform(((t - .88) / .12).clamp(0.0, 1.0));
        final dy = -90 * (1 - inT) - 90 * outT;
        return Transform.translate(offset: Offset(0, dy), child: Opacity(opacity: (1 - outT).clamp(0.0, 1.0), child: child));
      },
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(colors: colors),
          border: Border.all(color: Colors.white.withValues(alpha: .7), width: 1.2),
          boxShadow: [BoxShadow(color: colors.last.withValues(alpha: .5), blurRadius: 16, spreadRadius: 1)],
        ),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .2), borderRadius: BorderRadius.circular(14)),
            child: icon != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(icon, width: 46, height: 46, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icn(Ic.forGift(d.giftId), size: 26, color: Colors.white, sw: 1.6)),
                  )
                : Icn(Ic.forGift(d.giftId), size: 26, color: Colors.white, sw: 1.6),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('${d.sender} أهدى ${d.recipient}', maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(13, w: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 2),
              Text(d.count > 1 ? '${d.giftName} ×${d.count}' : d.giftName, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(11.5, color: Colors.white.withValues(alpha: .9))),
            ]),
          ),
          const SizedBox(width: 8),
          const CoinIcon(14),
          const SizedBox(width: 4),
          Text(groupedNumber(d.price), style: plex(14, w: FontWeight.w800, color: Colors.white)),
        ]),
      ),
    );
  }
}
