import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import '../core/catalog.dart';
import 'svga.dart';
import 'widgets.dart';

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
  String tierFilter = 'all';
  bool sending = false;

  @override
  void initState() {
    super.initState();
    final others = widget.seats.where((s) => s.uid != widget.myUid).toList();
    if (others.isNotEmpty) recipient = others.first.uid;
    for (final s in widget.seats) {
      Profiles.get(s.uid).then((_) => mounted ? setState(() {}) : null);
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await Api.i.get('/gifts') as Map;
      final w = await Api.i.get('/wallet') as Map;
      if (!mounted) return;
      final loaded = (g['gifts'] as List).map((e) => Gift.fromJson(e as Map)).toList();
      setState(() {
        gifts = loaded;
        balance = (w['balance'] as num).toInt();
        if (picked != null && !loaded.any((x) => x.id == picked!.id)) picked = null;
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
        toast(context, e.message);
      }
    }
  }

  List<Gift> get visibleGifts {
    final all = gifts ?? const <Gift>[];
    if (tierFilter == 'all') return all;
    return all.where((g) => g.tier == tierFilter).toList();
  }

  @override
  Widget build(BuildContext context) {
    final others = widget.seats.where((s) => s.uid != widget.myUid).toList();
    final recipientName = recipient == null ? 'اختر مستلماً' : (Profiles.peek(recipient!)?.name ?? 'مستخدم');
    return Container(
      height: MediaQuery.of(context).size.height * .76,
      constraints: const BoxConstraints(maxHeight: 680, minHeight: 470),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      decoration: const BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 40, offset: Offset(0, -12))],
      ),
      child: Column(children: [
        Container(width: 38, height: 4, margin: const EdgeInsets.only(bottom: 15), decoration: BoxDecoration(color: C.cream.withOpacity(.2), borderRadius: BorderRadius.circular(3))),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('إرسال هدية', style: kufi(17)),
            const SizedBox(height: 3),
            Text('اختر شخصاً وهدية لإرسالها إلى الغرفة', style: plex(11.5, color: C.muted)),
          ])),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
            child: Row(children: [
              const CoinIcon(16),
              const SizedBox(width: 6),
              Text(balance == null ? '—' : groupedNumber(balance!), style: plex(13, w: FontWeight.w700, color: C.amber)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: C.surface2.withOpacity(.72),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: C.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('المستلم', style: plex(11.5, color: C.muted)),
              const Spacer(),
              Text(recipientName, style: plex(11.5, w: FontWeight.w600, color: C.amber)),
            ]),
            const SizedBox(height: 9),
            if (others.isEmpty)
              Text('لا يوجد مستخدم آخر على المقاعد حالياً', style: plex(11.5, color: C.muted))
            else
              SizedBox(
                height: 57,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: others.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) {
                    final seat = others[i];
                    final selected = recipient == seat.uid;
                    final name = Profiles.peek(seat.uid)?.name ?? 'مستخدم';
                    return InkWell(
                      onTap: () => setState(() => recipient = seat.uid),
                      borderRadius: BorderRadius.circular(13),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: selected ? C.amber.withOpacity(.12) : Colors.transparent,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: selected ? C.amber : Colors.transparent),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Avatar(name: name, key2: seat.uid, size: 38, ring: selected, frame: seat.frame),
                          const SizedBox(width: 6),
                          Text(name, style: plex(10.5, color: selected ? C.amber : C.cream)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
          ]),
        ),
        const SizedBox(height: 15),
        Row(children: [
          Text('اختر الهدية', style: plex(13.5, w: FontWeight.w700)),
          const Spacer(),
          Text('${visibleGifts.length} هدية', style: plex(10.5, color: C.muted)),
        ]),
        const SizedBox(height: 9),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _filterChip('all', 'الكل'),
              const SizedBox(width: 7),
              _filterChip('small', 'عادية'),
              const SizedBox(width: 7),
              _filterChip('medium', 'مميزة'),
              const SizedBox(width: 7),
              _filterChip('large', 'فاخرة'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(child: _grid()),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 9, 0, 12),
            child: Row(children: [
              Expanded(child: picked == null
                  ? Text('لم يتم اختيار هدية', style: plex(11.5, color: C.muted))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(picked!.nameAr, style: plex(12.5, w: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Row(children: [const CoinIcon(11), const SizedBox(width: 4), Text(groupedNumber(picked!.priceCoins), style: plex(11, color: C.amber))]),
                    ])),
              const SizedBox(width: 10),
              SizedBox(
                height: 46,
                width: 132,
                child: ElevatedButton.icon(
                  onPressed: (picked == null || recipient == null || sending) ? null : _send,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: C.amber,
                    foregroundColor: C.onAmber,
                    disabledBackgroundColor: C.surface2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  icon: sending ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: C.onAmber)) : const Icon(Icons.card_giftcard_rounded, size: 18),
                  label: Text(sending ? 'جارٍ الإرسال' : 'إرسال الهدية', style: plex(12, w: FontWeight.w700, color: (picked == null || recipient == null) ? C.muted : C.onAmber)),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _filterChip(String value, String label) {
    final selected = tierFilter == value;
    return ChoiceChip(
      label: Text(label, style: plex(10.5, w: FontWeight.w600, color: selected ? C.onAmber : C.muted)),
      selected: selected,
      onSelected: (_) => setState(() => tierFilter = value),
      selectedColor: C.amber,
      backgroundColor: C.surface2,
      side: BorderSide(color: selected ? C.amber : C.line),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      visualDensity: VisualDensity.compact,
      showCheckmark: false,
    );
  }

  Widget _grid() {
    if (error != null) return ErrorBox(message: error!, onRetry: _load);
    if (gifts == null) return const Loading();
    final list = visibleGifts;
    if (list.isEmpty) return Center(child: Text('لا توجد هدايا في هذا التصنيف', style: plex(12, color: C.muted)));
    return GridView.builder(
      padding: const EdgeInsets.only(top: 3, bottom: 8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 7, mainAxisSpacing: 8, mainAxisExtent: 130),
      itemCount: list.length,
      itemBuilder: (_, i) {
        final g = list[i];
        final selected = picked?.id == g.id;
        final tierColor = g.tier == 'large' ? const Color(0xFFE5B85C) : g.tier == 'medium' ? const Color(0xFF9F8BDA) : C.amber;
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => picked = g),
            borderRadius: BorderRadius.circular(17),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.fromLTRB(4, 9, 4, 7),
              decoration: BoxDecoration(
                gradient: selected ? LinearGradient(colors: [tierColor.withOpacity(.2), C.surface2]) : null,
                color: selected ? null : C.surface2.withOpacity(.42),
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: selected ? tierColor : C.line, width: selected ? 1.5 : 1),
                boxShadow: selected ? [BoxShadow(color: tierColor.withOpacity(.13), blurRadius: 12)] : const [],
              ),
              child: Column(children: [
                Expanded(
                  child: Stack(alignment: Alignment.center, children: [
                    Container(
                      width: 61,
                      height: 61,
                      decoration: BoxDecoration(
                        gradient: RadialGradient(colors: [tierColor.withOpacity(.22), C.surface.withOpacity(.1)]),
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (g.iconUrl != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(g.iconUrl!, width: 58, height: 58, fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Icn(Ic.forGift(g.id), size: 34, color: tierColor, sw: 1.5)),
                      )
                    else
                      Icn(Ic.forGift(g.id), size: 34, color: tierColor, sw: 1.5),
                    if (selected)
                      const Positioned(top: 0, right: 0, child: Icon(Icons.check_circle_rounded, color: C.amber, size: 17)),
                  ]),
                ),
                const SizedBox(height: 5),
                Text(g.nameAr, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(10.5, w: FontWeight.w600)),
                const SizedBox(height: 4),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const CoinIcon(10),
                  const SizedBox(width: 3),
                  Flexible(child: Text(groupedNumber(g.priceCoins), style: plex(10, w: FontWeight.w700, color: tierColor))),
                ]),
              ]),
            ),
          ),
        );
      },
    );
  }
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

  String? get _svga => widget.gift.effectUrl ?? Catalog.effectUrl(widget.gift.id);

  @override
  void initState() {
    super.initState();
    if (_svga != null) return; // تأثير SVGA يُنهي نفسه عند اكتمال الحركة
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
      return IgnorePointer(child: SvgaView(url: svga, loop: false, fit: BoxFit.contain, onFinished: widget.onDone));
    }
    final big = widget.gift.tier == 'large' ? 142.0 : widget.gift.tier == 'medium' ? 112.0 : 82.0;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: c!,
        builder: (_, __) {
          final t = c!.value;
          final entrance = Curves.easeOutBack.transform((t * 3.2).clamp(0.0, 1.0));
          final fade = t < .78 ? 1.0 : (1 - (t - .78) / .22);
          final ringScale = .55 + (t * 1.2);
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Stack(alignment: Alignment.center, children: [
              Container(
                decoration: BoxDecoration(
                  gradient: RadialGradient(colors: [C.amber.withOpacity(.12), Colors.transparent], stops: const [0, 1]),
                ),
              ),
              Transform.scale(
                scale: ringScale,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.amber.withOpacity((1 - t) * .5), width: 1.4)),
                ),
              ),
              CustomPaint(size: Size.infinite, painter: _Sparks(t, widget.gift.tier == 'large' ? 42 : widget.gift.tier == 'medium' ? 28 : 18)),
              Transform.translate(
                offset: Offset(0, (1 - entrance) * 34),
                child: Transform.scale(
                  scale: entrance,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: big + 28,
                      height: big + 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [C.amber.withOpacity(.28), C.surface.withOpacity(.12)]),
                        border: Border.all(color: C.amber.withOpacity(.7), width: 1.5),
                        boxShadow: [BoxShadow(color: C.amber.withOpacity(.3), blurRadius: 32, spreadRadius: 4)],
                      ),
                      child: widget.gift.iconUrl == null
                          ? Icn(Ic.forGift(widget.gift.id), size: big, color: C.amber, sw: 1.3)
                          : Image.network(widget.gift.iconUrl!, width: big, height: big, fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icn(Ic.forGift(widget.gift.id), size: big, color: C.amber, sw: 1.3)),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                      decoration: BoxDecoration(color: C.surface.withOpacity(.92), borderRadius: BorderRadius.circular(22), border: Border.all(color: C.amber.withOpacity(.45))),
                      child: Text(widget.gift.nameAr, style: kufi(14, color: C.amber)),
                    ),
                  ]),
                ),
              ),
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
    final p = Paint()..color = C.amber.withOpacity((1 - t).clamp(0.0, 1.0));
    for (var i = 0; i < n; i++) {
      final a = i * 6.2831853 / n;
      final r = 40 + t * (size.shortestSide * .45) * (0.6 + (i % 3) * .2);
      canvas.drawCircle(c + Offset.fromDirection(a, r), 3 + (i % 3).toDouble(), p);
    }
  }

  @override
  bool shouldRepaint(_Sparks o) => o.t != t;
}
