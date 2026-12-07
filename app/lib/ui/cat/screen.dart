// ignore_for_file: avoid_renaming_method_parameters
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'art.dart';
import 'wheel.dart';

/// واجهة القط الجشع الكاملة. المنطق كله على الخادم؛ هذه الواجهة تعرض الحالة وترسل الرهانات فقط.
class CatBoard extends StatefulWidget {
  final List<int> mults;
  final List<int> chips;
  final Map? last; // {seq, item, deltas}
  final List<Map> log; // [{item, delta, round}] بالأقدم أولاً
  final List<int> history; // آخر النتائج العامة (أطباق)
  final bool instant; // طاولة عالمية: الرهان فوري بلا زر تأكيد
  final List<int> myBets;
  final int chip, score, spent, round, rounds, secondsLeft, myDelta;
  final bool canBet, ready, over, isHost;
  final String? winnerText;
  final void Function(int) onChip, onBet;
  final VoidCallback onReady, onClear, onBack, onEnd, onNewGame;
  final Widget? extra;
  final String phase; // betting | result (الطاولة العالمية)
  final int resultLeft; // ثواني مرحلة النتيجة المتبقية
  final int hot; // الطبق الأكثر رهانًا (-1 لا شيء)
  final List<Map> winners; // أكبر الفائزين [{name, payout}]
  final void Function(String)? onGroup; // veg | meat — يُخفي السلطة/البيتزا إن كان null
  const CatBoard({
    super.key,
    required this.mults,
    required this.chips,
    required this.last,
    required this.log,
    required this.history,
    this.instant = false,
    required this.myBets,
    required this.chip,
    required this.score,
    required this.spent,
    required this.round,
    required this.rounds,
    required this.secondsLeft,
    required this.myDelta,
    required this.canBet,
    required this.ready,
    required this.over,
    required this.isHost,
    required this.winnerText,
    required this.onChip,
    required this.onBet,
    required this.onReady,
    required this.onClear,
    required this.onBack,
    required this.onEnd,
    required this.onNewGame,
    this.extra,
    this.phase = 'betting',
    this.resultLeft = 0,
    this.hot = -1,
    this.winners = const [],
    this.onGroup,
  });
  @override
  State<CatBoard> createState() => _CatBoardState();
}

class _CatBoardState extends State<CatBoard> with TickerProviderStateMixin {
  late final AnimationController spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 4600));
  late final AnimationController idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);
  late final AnimationController bulbs = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  late final AnimationController pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400));
  late final AnimationController shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  int? seenSeq;
  int landed = -1;

  @override
  void initState() {
    super.initState();
    final l = widget.last;
    if (l != null) {
      seenSeq = (l['seq'] as num).toInt();
      landed = (l['item'] as num).toInt();
      spin.value = 1;
    }
    spin.addStatusListener((s) {
      if (s == AnimationStatus.completed && seenSeq != null && mounted) pop.forward(from: 0);
    });
  }

  @override
  void didUpdateWidget(CatBoard old) {
    super.didUpdateWidget(old);
    if (!old.ready && widget.ready) shake.forward(from: 0);
    final l = widget.last;
    if (l == null) return;
    final seq = (l['seq'] as num).toInt();
    if (seq != seenSeq) {
      seenSeq = seq;
      landed = (l['item'] as num).toInt();
      pop.value = 0;
      spin.forward(from: 0);
    }
  }

  @override
  void dispose() {
    spin.dispose();
    idle.dispose();
    bulbs.dispose();
    pop.dispose();
    shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr, // هندسة اللوحة كما في التصميم؛ النصوص عربية
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: FarmBackdropPainter())),
        SafeArea(
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth, h = c.maxHeight;
            // الرأس + لوحة الرهان + الرصيد + النتائج بالارتفاع التقريبي؛ والباقي للعجلة
            const fixed = 56.0 + 172 + 58 + 96;
            final ws = ((h - fixed) / 1.02).clamp(w * .62, w * .92).toDouble();
            return SingleChildScrollView(
              child: Column(children: [
                // اللوحة الأساسية كلها تظهر في شاشة واحدة بلا تمرير (تُصغَّر تلقائيًا إن لزم)
                SizedBox(
                  width: w, height: h,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: w,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        _header(w),
                        _wheelArea(ws),
                        _betPanel(w),
                        _infoRow(w),
                        _results(w),
                        if (widget.over) _overBar(w),
                      ]),
                    ),
                  ),
                ),
                if (widget.extra != null) Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 0), child: Directionality(textDirection: TextDirection.rtl, child: widget.extra!)),
                const SizedBox(height: 24),
              ]),
            );
          }),
        ),
      ]),
    );
  }

  // ───────── الرأس ─────────
  Widget _header(double w) {
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          _roundBtn(Icons.arrow_back_rounded, CC.gold, CC.goldDark, widget.onBack),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 40,
              child: CustomPaint(
                painter: _BannerPainter(),
                child: Center(child: OutText('القط الجشع', 22, sw: 5)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            transitionBuilder: (ch, a) => SlideTransition(position: Tween(begin: const Offset(0, -.8), end: Offset.zero).animate(a), child: FadeTransition(opacity: a, child: ch)),
            child: Container(
              key: ValueKey(widget.round),
              width: 52, height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [CC.cream, CC.creamDark]),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: CC.woodDark, width: 2),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Text('جولة', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: CC.wood, height: 1)),
                Text(widget.rounds == 0 ? '#${widget.round}' : '${widget.round}/${widget.rounds}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: CC.ink, height: 1.1)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _roundBtn(IconData i, Color a, Color b, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 42, height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [a, b]),
            border: Border.all(color: CC.woodDark, width: 2.4),
            boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 3))],
          ),
          child: Icon(i, color: Colors.white, size: 26),
        ),
      );

  // ───────── العجلة ─────────
  Widget _wheelArea(double w) {
    final n = widget.mults.length;
    return AnimatedBuilder(
      animation: Listenable.merge([spin, idle, bulbs, pop, shake]),
      builder: (_, __) {
        final running = spin.isAnimating;
        final e = Curves.easeOutCubic.transform(spin.value);
        final total = 3 * n + (landed < 0 ? 0 : landed);
        final hop = landed < 0 ? -1 : (e * total).floor() % n;
        final lit = running ? hop : (landed >= 0 && pop.value > 0 && pop.value < 1 ? landed : -1);
        final shakeX = math.sin(shake.value * math.pi * 7) * (1 - shake.value) * 6;
        final side = w;
        // العجلة ثابتة؛ الإضاءة تجري بين الأطباق وتتباطأ حتى تقف على الفائز
        final String label;
        final int secs;
        if (running) {
          label = 'النتيجة قادمة';
          secs = widget.resultLeft;
        } else if (widget.phase == 'result') {
          label = 'Show Time';
          secs = 0;
        } else {
          label = 'حدد الرهان';
          secs = widget.secondsLeft;
        }
        return SizedBox(
          width: w, height: side * 1.02,
          child: Stack(clipBehavior: Clip.none, children: [
            Transform.translate(
              offset: Offset(shakeX, 0),
              child: CatWheel(
                side: side,
                mults: widget.mults,
                lit: lit,
                rot: 0,
                hot: widget.phase == 'betting' ? widget.hot : -1,
                bets: widget.myBets,
                pulse: idle.value,
                bulbPhase: bulbs.value,
                excited: running,
                blink: idle.value > .95,
                seconds: secs,
                label: label,
                onTap: (i) {
                  if (widget.canBet && !running) widget.onBet(i);
                },
              ),
            ),
            if (widget.onGroup != null) ...[
              // السلطة: رهان على كل الخضار دفعة واحدة
              Positioned(left: w * .02, bottom: w * .03, width: w * .24, child: _groupBtn('veg', CustomPaint(size: Size(w * .2, w * .17), painter: BasketPainter()), 'السلطة', running, w)),
              // البيتزا: رهان على كل اللحوم دفعة واحدة
              Positioned(right: w * .02, bottom: w * .03, width: w * .24, child: _groupBtn('meat', CustomPaint(size: Size(w * .2, w * .17), painter: _PizzaPainter()), 'البيتزا', running, w)),
            ] else ...[
              // السلة: إجمالي رهاني
              Positioned(left: w * .02, bottom: w * .03, width: w * .24, child: _prop(CustomPaint(size: Size(w * .2, w * .17), painter: BasketPainter()), 'رهاني', fmt(widget.spent), w)),
              // القدر: ربح الجولة
              Positioned(right: w * .02, bottom: w * .03, width: w * .24, child: _prop(CustomPaint(size: Size(w * .2, w * .18), painter: PotPainter()), 'آخر جولة', widget.last == null ? '—' : (widget.myDelta > 0 ? '+${fmt(widget.myDelta)}' : fmt(widget.myDelta)), w)),
            ],
            // نتيجة الجولة
            if (pop.value > 0 && pop.value < 1) _popup(w),
          ]),
        );
      },
    );
  }

  Widget _groupBtn(String group, Widget art, String label, bool running, double w) {
    final on = widget.canBet && !running;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: on ? () => widget.onGroup!(group) : null,
      child: Opacity(opacity: on ? 1 : .6, child: _prop(art, label, '×4  ${fmt(widget.chip * 4)}', w)),
    );
  }

  Widget _prop(Widget art, String label, String value, double w) => Column(mainAxisSize: MainAxisSize.min, children: [
        art,
        const SizedBox(height: 2),
        SizedBox(
          height: w * .105,
          child: CustomPaint(
            painter: _PlankLabelPainter(),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(label, style: TextStyle(fontSize: w * .028, fontWeight: FontWeight.w800, color: CC.goldLight, height: 1)),
                Text(value, style: TextStyle(fontSize: w * .036, fontWeight: FontWeight.w900, color: Colors.white, height: 1.1)),
              ]),
            ),
          ),
        ),
      ]);

  Widget _popup(double w) {
    final t = pop.value;
    final scale = Curves.elasticOut.transform((t / .35).clamp(0.0, 1.0));
    final fade = t > .78 ? (1 - (t - .78) / .22) : 1.0;
    final d = widget.myDelta;
    final item = landed >= 0 ? foodNames[landed] : '';
    final win = d > 0;
    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: fade.clamp(0.0, 1.0),
          child: Stack(alignment: Alignment.center, children: [
            if (win) Positioned.fill(child: CustomPaint(painter: CoinBurstPainter(t))),
            Transform.scale(
              scale: scale.clamp(0.0, 1.3),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: win ? const [Color(0xFFFFF1B0), CC.gold] : const [CC.cream, CC.creamDark]),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: CC.woodDark, width: 3),
                  boxShadow: [BoxShadow(color: win ? CC.gold.withValues(alpha: .8) : Colors.black38, blurRadius: 26)],
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('وقف القط عند $item', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: CC.ink)),
                  const SizedBox(height: 4),
                  if (d == 0 && widget.spent == 0)
                    const SizedBox.shrink() // لم تراهن في هذه الجولة
                  else if (d == 0)
                    const Text('لا ربح ولا خسارة', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: CC.wood))
                  else
                    OutText(d > 0 ? 'ربحت +${fmt(d)}' : 'خسرت ${fmt(-d)}', 26, fill: d > 0 ? Colors.white : const Color(0xFFFFB3B3), sw: 6),
                  if (widget.winners.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text('أكبر الفائزين', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: CC.wood)),
                    for (var k = 0; k < widget.winners.length && k < 3; k++)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(const ['🥇', '🥈', '🥉'][k], style: const TextStyle(fontSize: 15)),
                          const SizedBox(width: 6),
                          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 110), child: Text('${widget.winners[k]['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: CC.ink))),
                          const SizedBox(width: 8),
                          Text('+${fmt((widget.winners[k]['payout'] as num).toInt())}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: CC.greenDark)),
                        ]),
                      ),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ───────── لوحة الرهان ─────────
  Widget _betPanel(double w) {
    final chips = widget.chips;
    final sel = chips.indexOf(widget.chip);
    void step(int d) => widget.onChip(chips[((sel < 0 ? 0 : sel) + d + chips.length) % chips.length]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Stack(clipBehavior: Clip.none, children: [
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: CustomPaint(
            painter: _PanelPainter(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 22, 10, 8),
              child: Column(children: [
                Row(children: [
                  _arrow(Icons.chevron_left_rounded, () => step(-1)),
                  Expanded(
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      for (var i = 0; i < chips.length; i++)
                        GestureDetector(
                          onTap: () => widget.onChip(chips[i]),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            transform: Matrix4.translationValues(0, chips[i] == widget.chip ? -5 : 0, 0),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              SizedBox(width: 46, height: 48, child: CustomPaint(painter: ChipPainter(chipColors[i % chipColors.length], chips[i] == widget.chip))),
                              const SizedBox(height: 2),
                              OutText(fmt(chips[i]), 13, fill: Colors.white, sw: 4),
                            ]),
                          ),
                        ),
                    ]),
                  ),
                  _arrow(Icons.chevron_right_rounded, () => step(1)),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  SizedBox(width: 92, child: _btn('مسح', Icons.refresh_rounded, CC.gold, CC.goldDark, widget.canBet && widget.spent > 0 ? widget.onClear : null)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: widget.instant
                        ? Container(
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: CC.woodDark.withValues(alpha: .4), borderRadius: BorderRadius.circular(16), border: Border.all(color: CC.goldLight.withValues(alpha: .7), width: 1.6)),
                            child: Text('اضغط على الطبق لتراهن — رهانك ${fmt(widget.spent)}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: CC.goldLight)),
                          )
                        : _btn(widget.ready ? 'تم — بانتظار الباقين' : 'BET  ${fmt(widget.spent)}', null, CC.green, CC.greenDark, widget.canBet && !widget.ready && widget.spent > 0 ? widget.onReady : null),
                  ),
                ]),
              ]),
            ),
          ),
        ),
        Positioned(
          top: 0, left: w * .2, right: w * .2,
          child: SizedBox(
            height: 36,
            child: CustomPaint(painter: _BannerPainter(small: true), child: const Center(child: Text('اختر مبلغ المراهنة', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: CC.goldLight)))),
          ),
        ),
      ]),
    );
  }

  Widget _arrow(IconData i, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 30, height: 40,
          decoration: BoxDecoration(color: CC.woodDark.withValues(alpha: .35), borderRadius: BorderRadius.circular(10), border: Border.all(color: CC.goldLight.withValues(alpha: .8), width: 1.6)),
          child: Icon(i, color: CC.goldLight, size: 28),
        ),
      );

  Widget _btn(String t, IconData? icon, Color a, Color b, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .55 : 1,
          child: Container(
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [a, b]),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Color.lerp(b, Colors.black, .35)!, width: 2.4),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 5, offset: Offset(0, 3))],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null) ...[Icon(icon, color: Colors.white, size: 22), const SizedBox(width: 4)],
              Flexible(child: OutText(t, 17, fill: Colors.white, stroke: Color.lerp(b, Colors.black, .45)!, sw: 4)),
            ]),
          ),
        ),
      );

  // ───────── الرصيد والسجل ─────────
  Widget _infoRow(double w) {
    Widget pill(Widget lead, String label, String value) => Expanded(
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [CC.cream, CC.creamDark]),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CC.woodDark, width: 2.4),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))],
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: CC.wood, height: 1)),
              const SizedBox(height: 3),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [lead, const SizedBox(width: 5), Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: CC.ink, height: 1))]),
            ]),
          ),
        );
    final d = widget.myDelta;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Row(children: [
        pill(const Icon(Icons.emoji_events_rounded, color: CC.goldDark, size: 22), 'آخر جولة', widget.last == null ? '—' : (d > 0 ? '+${fmt(d)}' : fmt(d))),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _openLog,
          child: Container(
            width: 104, height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF55B2FF), CC.blueDark]),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF0E3D80), width: 2.4),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 5, offset: Offset(0, 3))],
            ),
            child: OutText('سجلي', 19, fill: Colors.white, stroke: const Color(0xFF0E3D80), sw: 4),
          ),
        ),
        const SizedBox(width: 8),
        pill(const Coin(22), 'الرصيد', fmt(widget.score)),
      ]),
    );
  }

  void _openLog() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          decoration: const BoxDecoration(color: CC.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(24)), border: Border(top: BorderSide(color: CC.woodDark, width: 3))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('سجل الجولات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: CC.ink)),
            const SizedBox(height: 10),
            if (widget.log.isEmpty)
              const Padding(padding: EdgeInsets.all(20), child: Text('لم تُلعب أي جولة بعد', style: TextStyle(color: CC.wood, fontWeight: FontWeight.w700)))
            else
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final e in widget.log.reversed)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        FoodIcon((e['item'] as num).toInt(), 38),
                        const SizedBox(width: 10),
                        Expanded(child: Text('الجولة ${e['round']} — ${foodNames[(e['item'] as num).toInt()]}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: CC.ink))),
                        Text(((e['delta'] as num).toInt()) > 0 ? '+${fmt((e['delta'] as num).toInt())}' : fmt((e['delta'] as num).toInt()),
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: (e['delta'] as num) > 0 ? CC.greenDark : (e['delta'] as num) < 0 ? CC.red : CC.wood)),
                      ]),
                    ),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  // ───────── النتائج الأخيرة ─────────
  Widget _results(double w) {
    final recent = widget.history.length > 8 ? widget.history.sublist(widget.history.length - 8) : widget.history;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      child: Stack(clipBehavior: Clip.none, children: [
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CustomPaint(
            painter: _PanelPainter(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 20, 10, 8),
              child: Row(children: [
                GestureDetector(
                  onTap: _openLog,
                  child: Container(
                    width: 38, height: 38,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: CC.woodDark.withValues(alpha: .35), border: Border.all(color: CC.goldLight, width: 2)),
                    child: const Icon(Icons.history_rounded, color: CC.goldLight, size: 26),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: recent.isEmpty
                        ? const Center(child: Text('ستظهر النتائج هنا', style: TextStyle(color: CC.cream, fontWeight: FontWeight.w700)))
                        : Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            for (var i = 0; i < recent.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(left: 5),
                                child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                                  Container(
                                    width: 36, height: 36,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: const RadialGradient(colors: [Color(0xFFFFF8DD), CC.creamDark]),
                                      border: Border.all(color: i == recent.length - 1 ? CC.goldLight : CC.woodDark, width: i == recent.length - 1 ? 3 : 2),
                                    ),
                                    padding: const EdgeInsets.all(3),
                                    child: FoodIcon(recent[i], 30),
                                  ),
                                  if (i == recent.length - 1)
                                    Positioned(
                                      bottom: -9,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5),
                                        decoration: BoxDecoration(color: CC.wood, borderRadius: BorderRadius.circular(6), border: Border.all(color: CC.goldLight, width: 1)),
                                        child: const Text('جديد', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white, height: 1.3)),
                                      ),
                                    ),
                                ]),
                              ),
                          ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
        Positioned(
          top: 0, left: w * .24, right: w * .24,
          child: SizedBox(height: 32, child: CustomPaint(painter: _BannerPainter(small: true), child: const Center(child: Text('النتيجة الأخيرة', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: CC.goldLight))))),
        ),
      ]),
    );
  }

  Widget _overBar(double w) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 0),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF1B0), CC.gold]),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: CC.woodDark, width: 3),
          ),
          child: Column(children: [
            Text(widget.winnerText ?? 'انتهت اللعبة', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: CC.ink)),
            if (widget.isHost) ...[
              const SizedBox(height: 10),
              _btn('لعبة جديدة', null, CC.green, CC.greenDark, widget.onNewGame),
            ],
          ]),
        ),
      );
}

class _BannerPainter extends CustomPainter {
  final bool small;
  _BannerPainter({this.small = false});
  @override
  void paint(Canvas canvas, Size s) {
    final rr = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height * .35));
    drawWood(canvas, rr, grain: small ? 3 : 4);
    canvas.drawRRect(rr.deflate(3), strokeP(CC.goldLight.withValues(alpha: .55), 1.6));
    if (!small) {
      for (final x in [s.width * .08, s.width * .92 - 22]) {
        canvas.save();
        canvas.translate(x, s.height * .22);
        PawPainter(CC.woodDark.withValues(alpha: .55)).paint(canvas, const Size(22, 22));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_BannerPainter o) => false;
}

class _PlankLabelPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    drawWood(canvas, RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height * .28)), grain: 3);
  }

  @override
  bool shouldRepaint(_PlankLabelPainter o) => false;
}

class _PanelPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final rr = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(24));
    drawWood(canvas, rr, grain: 7);
    canvas.drawRRect(rr.deflate(5), strokeP(CC.goldLight, 2.4));
    canvas.drawRRect(rr.deflate(9), strokeP(CC.woodDark.withValues(alpha: .5), 1.4));
  }

  @override
  bool shouldRepaint(_PanelPainter o) => false;
}


/// أيقونة البيتزا لزر رهان اللحوم.
class _PizzaPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    canvas.drawCircle(c + const Offset(0, 3), r, fillP(Colors.black.withValues(alpha: .25)));
    canvas.drawCircle(c, r, fillP(const Color(0xFFD98E3A)));
    canvas.drawCircle(c, r, strokeP(CC.woodDark, 2));
    canvas.drawCircle(c, r * .84, fillP(const Color(0xFFFFC94D)));
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3 + .3;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * r * .5, r * .16, fillP(const Color(0xFFD7392B)));
    }
    canvas.drawCircle(c, r * .14, fillP(const Color(0xFFD7392B)));
  }

  @override
  bool shouldRepaint(_PizzaPainter o) => false;
}
