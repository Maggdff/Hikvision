import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import '../core/vip_styles.dart';
import '../core/catalog.dart';
import 'svga.dart';
import 'gift_fade.dart';
import 'widgets.dart';
import 'recharge_screen.dart';

/// ورقة الهدايا: اختيار المستلم من أصحاب المقاعد ثم الهدية ثم إرسال (الخصم من الخادم/الدفتر).
class GiftSheet extends StatefulWidget {
  final String roomId;
  final String myUid;
  final List<Seat> seats;
  final void Function(Gift gift) onSent;
  const GiftSheet({super.key, required this.roomId, required this.myUid, required this.seats, required this.onSent});

  @override
  State<GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends State<GiftSheet> {
  List<Gift>? gifts;
  int? balance;
  String? error;
  Gift? picked;
  String? recipient;
  bool sending = false;
  List<StoreSection> sections = [];
  String? sectionId;

  @override
  void initState() {
    super.initState();
    RechargeScreen.creditedBalance.addListener(_afterRecharge);
    final others = widget.seats.where((s) => s.uid != widget.myUid).toList();
    if (others.isNotEmpty) recipient = others.first.uid;
    for (final s in widget.seats) {
      Profiles.get(s.uid).then((_) => mounted ? setState(() {}) : null);
    }
    _load();
  }

  void _afterRecharge() {
    if (mounted) setState(() => balance = RechargeScreen.creditedBalance.value);
  }

  @override
  void dispose() {
    RechargeScreen.creditedBalance.removeListener(_afterRecharge);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final g = await Api.i.get('/gifts') as Map;
      final w = await Api.i.get('/wallet') as Map;
      if (!mounted) return;
      setState(() {
        error = null;
        final items = (g['gifts'] as List).cast<Map>().map(Gift.fromJson).toList();
        final rows = g['sections'] as List? ?? [
          for (final tier in items.map((gift) => gift.tier).toSet())
            {'id': tier, 'nameAr': const {'small': 'خفيفة', 'medium': 'متوسطة', 'large': 'كبيرة'}[tier] ?? tier},
        ];
        sections = rows.cast<Map>().map(StoreSection.fromJson).toList();
        gifts = items;
        if (!sections.any((section) => section.id == sectionId)) sectionId = null;
        if (picked != null) {
          picked = items.where((gift) => gift.id == picked!.id &&
              (sectionId == null || gift.sectionId == sectionId)).firstOrNull;
        }
        balance = (w['balance'] as num).toInt();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _send() async {
    final g = picked, r = recipient;
    if (g == null || r == null || sending) return;
    setState(() => sending = true);
    try {
      final res = await Api.i.post('/rooms/${widget.roomId}/gifts',
          body: {'giftId': g.id, 'recipientUid': r}, idemKey: Api.newKey()) as Map;
      balance = (res['balance'] as num?)?.toInt() ?? balance;
      widget.onSent(g);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => sending = false);
        if (e.code != 'insufficient_funds') toast(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final others = widget.seats.where((s) => s.uid != widget.myUid).toList();
    return Container(
      height: 520,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      decoration: const BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 40, offset: Offset(0, -12))],
      ),
      child: Column(children: [
        Container(width: 36, height: 4, margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: C.cream.withValues(alpha: .18), borderRadius: BorderRadius.circular(2))),
        if (others.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('لا يوجد أحد على المقاعد لاستلام الهدية', style: plex(12, color: C.muted)),
          )
        else
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            for (final s in others)
              GestureDetector(
                onTap: () => setState(() => recipient = s.uid),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Avatar(name: Profiles.peek(s.uid)?.name ?? '', key2: s.uid, size: 40, ring: recipient == s.uid),
                ),
              ),
          ])),
        Container(
          margin: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.line))),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.only(bottom: 10),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.amber, width: 2))),
              child: Text('الهدايا', style: plex(14, w: FontWeight.w600)),
            ),
            Expanded(child: Align(alignment: AlignmentDirectional.centerEnd, child: TextButton(
              onPressed: picked == null || sending ? null : () => showGiftPreview(context, picked!),
              child: const FittedBox(fit: BoxFit.scaleDown, child: Text('معاينة التأثير')),
            ))),
          ]),
        ),
        if (sections.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _sectionChip(null),
              for (final section in sections) _sectionChip(section),
            ]),
          ),
        Expanded(child: _grid()),
        Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 12 + MediaQuery.of(context).padding.bottom),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,children: [
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(children: [
                Text(balance == null ? '—' : groupedNumber(balance!), style: plex(15, w: FontWeight.w600)),
                const SizedBox(width: 8),
                const CoinIcon(18),
              ]),
            ))),
            IconButton(
              tooltip: 'شحن',
              icon: const Icon(Icons.add_circle_rounded, color: C.amber),
              onPressed: () => RechargeScreen.showQuick(context),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: (picked == null || recipient == null) ? null : _send,
              child: Opacity(
                opacity: (picked == null || recipient == null) ? .5 : 1,
                child: Container(
                  height: 46,
                  width: 120,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(23)),
                  child: sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: C.onAmber))
                      : Text('إرسال', style: plex(15, w: FontWeight.w600, color: C.onAmber)),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _sectionChip(StoreSection? section) {
    final value = section?.id;
    final icon = section?.iconUrl;
    const fallback = Icon(Icons.card_giftcard_rounded, size: 15, color: C.amber);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: ChoiceChip(
        label: Text(section?.name ?? 'الكل', style: plex(12)),
        avatar: section == null ? null : icon == null ? fallback : SizedBox.square(
          dimension: 18,
          child: Image.network(icon, fit: BoxFit.contain,
              errorBuilder: (_, error, stack) => fallback),
        ),
        showCheckmark: false,
        selected: sectionId == value,
        onSelected: sending ? null : (_) => setState(() {
          sectionId = value;
          if (value != null && picked?.sectionId != value) picked = null;
        }),
      ),
    );
  }

  Widget _grid() {
    if (error != null) return ErrorBox(message: error!, onRetry: _load);
    if (gifts == null) return const Loading();
    final visible = gifts!.where((g) => sectionId == null || g.sectionId == sectionId).toList();
    if (visible.isEmpty) {
      return Center(child: Text('لا توجد هدايا في هذا القسم', style: plex(13, color: C.muted)));
    }
    return GridView.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
        mainAxisExtent: 100 + MediaQuery.textScalerOf(context).scale(35),
      ),
      itemCount: visible.length,
      itemBuilder: (_, i) {
        final g = visible[i];
        final on = picked?.id == g.id;
        return GestureDetector(
          onTap: sending ? null : () => setState(() => picked = g),
          child: Container(
            padding: const EdgeInsets.fromLTRB(2, 12, 2, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? C.amber : Colors.transparent, width: 1.5),
              color: on ? C.amber.withValues(alpha: .08) : Colors.transparent,
            ),
            child: Column(children: [
              Container(
                width: 56, height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16)),
                child: g.iconUrl != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.network(g.iconUrl!, width: 56, height: 56, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icn(Ic.forGift(g.id), size: 30, color: C.amber, sw: 1.5)),
                      )
                    : Icn(Ic.forGift(g.id), size: 30, color: C.amber, sw: 1.5),
              ),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: Text(g.nameAr, style: plex(12), maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (g.minVip != null) ...[const SizedBox(width: 4), VipTag(g.minVip!)],
              ]),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const CoinIcon(12),
                const SizedBox(width: 3),
                Text(groupedNumber(g.priceCoins), style: plex(11.5, w: FontWeight.w500, color: C.amber)),
              ]),
            ]),
          ),
        );
      },
    );
  }
}

Future<void> showGiftPreview(BuildContext context, Gift gift) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(gift.nameAr),
      content: SizedBox(
        width: 280,
        height: 220,
        child: GiftEffect(
          gift: gift,
          onDone: () {
            if (dialogContext.mounted && ModalRoute.of(dialogContext)?.isCurrent == true) {
              Navigator.of(dialogContext).pop();
            }
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق')),
      ],
    ),
  );
}

/// تأثير هدية خفيف: أيقونة تتكبّر وتتلاشى مع جسيمات. الشدة حسب فئة الهدية.
class GiftEffect extends StatefulWidget {
  final Gift gift;
  final VoidCallback onDone;
  const GiftEffect({super.key, required this.gift, required this.onDone});
  @override
  State<GiftEffect> createState() => _GiftEffectState();
}

class _GiftEffectState extends State<GiftEffect> with SingleTickerProviderStateMixin {
  AnimationController? c;

  static const originalEffects = {'heart', 'crown', 'rocket', 'winged_horse'};
  late final String? _svga = widget.gift.effectUrl ?? Catalog.effectUrl(widget.gift.id) ??
      (originalEffects.contains(widget.gift.id) ? '$voiceUpMedia/gifts/${widget.gift.id}.svga' : null);

  @override
  void initState() {
    super.initState();
    if (_svga != null) return;
    final ms = widget.gift.tier == 'large' ? 4400 : widget.gift.tier == 'medium' ? 3000 : 2200;
    c = AnimationController(vsync: this, duration: Duration(milliseconds: ms))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onDone();
      })
      ..forward();
  }

  @override
  void dispose() {
    c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final svga = _svga;
    if (svga != null) {
      return IgnorePointer(child: ValueListenableBuilder<double>(
        valueListenable: giftEdgeFade,
        builder: (_, fade, __) => SvgaView(url: svga, loop: false,
          playAudio: true, fit: BoxFit.contain, edgeFade: fade, onFinished: widget.onDone),
      ));
    }
    final big = widget.gift.tier == 'large' ? 150.0 : widget.gift.tier == 'medium' ? 110.0 : 76.0;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: c!,
        builder: (_, __) {
          final t = c!.value;
          final scale = Curves.easeOutBack.transform((t * 4).clamp(0.0, 1.0));
          final fade = t < .75 ? 1.0 : (1 - (t - .75) / .25);
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Stack(alignment: Alignment.center, children: [
              CustomPaint(size: Size.infinite, painter: _Sparks(t, widget.gift.tier == 'large' ? 28 : 14)),
              Transform.scale(scale: scale, child: Icn(Ic.forGift(widget.gift.id), size: big, color: C.amber, sw: 1.3)),
            ]),
          );
        },
      ),
    );
  }
}

class _Sparks extends CustomPainter {
  final double t;
  final int n;
  _Sparks(this.t, this.n);
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final p = Paint()..color = C.amber.withValues(alpha: (1 - t).clamp(0.0, 1.0));
    for (var i = 0; i < n; i++) {
      final a = i * 6.2831853 / n;
      final r = 40 + t * (size.shortestSide * .45) * (0.6 + (i % 3) * .2);
      canvas.drawCircle(c + Offset.fromDirection(a, r), 3 + (i % 3).toDouble(), p);
    }
  }

  @override
  bool shouldRepaint(_Sparks o) => o.t != t;
}
