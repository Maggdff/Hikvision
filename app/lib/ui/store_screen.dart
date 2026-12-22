import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/icons.dart';
import '../core/models.dart';
import 'svga.dart';
import 'widgets.dart';

const _ink = Color(0xFF100D16);
const _surface = Color(0xFF201829);
const _line = Color(0xFF493748);
const _gold = Color(0xFFF1CF8C);
const _cream = Color(0xFFFFF2DF);
const _muted = Color(0xFFCEBBC9);

class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key});

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  List<FrameItem>? _frames;
  int? _balance;
  String? _error;
  int _section = 1;

  static const _sections = [
    ('الرئيسية', Icons.storefront_outlined),
    ('الإطارات', Icons.diamond_outlined),
    ('إطار المايك', Icons.mic_none_rounded),
    ('موجات الكلام', Icons.graphic_eq_rounded),
    ('تأثيرات الدخول', Icons.auto_awesome_outlined),
    ('خلفية بطاقة', Icons.badge_outlined),
    ('خواتم CP', Icons.favorite_border_rounded),
    ('لقب ملوّن', Icons.workspace_premium_outlined),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final catalog = await Api.i.get('/store/frames') as Map;
      final wallet = await Api.i.get('/wallet') as Map;
      if (!mounted) return;
      setState(() {
        _frames = (catalog['frames'] as List)
            .map((item) => FrameItem.fromJson(item as Map))
            .toList();
        _balance = (wallet['balance'] as num).toInt();
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _buy(FrameItem frame, String purchaseKey) async {
    await Api.i.post('/store/frames/${frame.id}/buy', idemKey: purchaseKey);
    await _load();
  }

  Future<void> _preview(FrameItem frame) {
    final purchaseKey = Api.newKey();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: _FrameDetails(
          frame: frame,
          onPurchase: () => _buy(frame, purchaseKey),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
        data: ThemeData.dark(useMaterial3: true),
        child: Scaffold(
          backgroundColor: _ink,
          body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0.85, -1.1),
                radius: 1.2,
                colors: [Color(0xFF38223C), _ink],
              ),
            ),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                        child: Row(
                          children: [
                            IconButton.filledTonal(
                              tooltip: 'رجوع',
                              onPressed: () => Navigator.maybePop(context),
                              style: IconButton.styleFrom(
                                backgroundColor: _surface,
                                foregroundColor: _cream,
                              ),
                              icon: const BackButtonIcon(),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'المتجر',
                                style: kufi(19, color: _cream),
                              ),
                            ),
                            if (_balance case final balance?)
                              Semantics(
                                label: 'الرصيد',
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: _surface,
                                    border: Border.all(color: _line),
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    child: _Price(balance, size: 14),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      _sectionBar(),
                      const Divider(
                          color: _line, height: 1, indent: 16, endIndent: 16),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            _sections[_section == 0 ? 1 : _section].$1,
                            style: kufi(15, color: _cream),
                          ),
                        ),
                      ),
                      Expanded(child: _catalog()),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionBar() {
    return SizedBox(
      height: 98,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        itemCount: _sections.length,
        separatorBuilder: (_, index) => const SizedBox(width: 8),
        itemBuilder: (_, index) {
          final (label, icon) = _sections[index];
          final selected = index == _section;
          return Semantics(
            selected: selected,
            button: true,
            child: Material(
              color: selected ? const Color(0xFF4B362C) : _surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(19),
                side: BorderSide(color: selected ? _gold : _line),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() => _section = index),
                child: SizedBox(
                  width: 84,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, color: _gold, size: 24),
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label,
                              style:
                                  kufi(10, color: selected ? _cream : _muted)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _catalog() {
    if (_section > 1) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_sections[_section].$2, color: _gold, size: 40),
            const SizedBox(height: 12),
            Text('لا توجد منتجات في هذا القسم حالياً',
                style: kufi(13, color: _muted)),
          ],
        ),
      );
    }
    if (_error case final error?) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error,
                  textAlign: TextAlign.center, style: plex(14, color: _cream)),
              TextButton(
                onPressed: _load,
                child: Text('إعادة المحاولة', style: kufi(12, color: _gold)),
              ),
            ],
          ),
        ),
      );
    }
    final frames = _frames;
    if (frames == null) {
      return const Center(child: CircularProgressIndicator(color: _gold));
    }
    if (frames.isEmpty) {
      return Center(
        child: Text('لا توجد إطارات متاحة', style: kufi(14, color: _muted)),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
        final columns = constraints.maxWidth >= 390 && textScale <= 1.3 ? 3 : 2;
        final tileWidth =
            (constraints.maxWidth - 32 - (columns - 1) * 10) / columns;
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: tileWidth + 56 * textScale,
          ),
          itemCount: frames.length,
          itemBuilder: (_, index) {
            final frame = frames[index];
            return _FrameCard(
              key: ValueKey(frame.id),
              frame: frame,
              onTap: () => _preview(frame),
            );
          },
        );
      },
    );
  }
}

class _FrameCard extends StatelessWidget {
  const _FrameCard({super.key, required this.frame, required this.onTap});

  final FrameItem frame;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(18)),
      side: BorderSide(color: _line),
    );
    return Material(
      shape: shape,
      clipBehavior: Clip.antiAlias,
      color: _surface,
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: _FrameArt(asset: frame.assetUrl),
                  ),
                  if (frame.equipped)
                    const PositionedDirectional(
                      start: 7,
                      top: 7,
                      child: Tooltip(
                        message: 'مفعّل',
                        child: CircleAvatar(
                          radius: 11,
                          backgroundColor: _gold,
                          child: Icon(Icons.check, size: 14, color: _ink),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Color(0xFF241C2D),
                border: Border(top: BorderSide(color: _line)),
              ),
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 10),
              child: Column(
                children: [
                  Text(
                    frame.nameAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: plex(13, w: FontWeight.w700, color: _cream),
                  ),
                  const SizedBox(height: 4),
                  if (frame.owned)
                    Text(
                      frame.equipped ? 'مفعّل' : 'في مجموعتك',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: plex(12, color: _gold),
                    )
                  else
                    _Price(frame.priceCoins, size: 12),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FrameArt extends StatelessWidget {
  const _FrameArt({required this.asset, this.preview = false});

  final String? asset;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          colors: [Color(0xFF4D3056), Color(0x00201829)],
          radius: 0.72,
        ),
      ),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final diameter = constraints.biggest.shortestSide;
          return Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              Center(
                child: Icon(
                  preview
                      ? Icons.account_circle_outlined
                      : Icons.diamond_outlined,
                  size: diameter * (preview ? 0.34 : 0.26),
                  color: preview
                      ? _muted
                      : asset == null
                          ? _gold
                          : const Color(0xFF745A78),
                ),
              ),
              if (asset case final url?)
                ExcludeSemantics(
                  child: SvgaView(
                    url: url,
                    showLoadStatus: preview,
                    loop: !MediaQuery.disableAnimationsOf(context),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Price extends StatelessWidget {
  const _Price(this.amount, {required this.size});

  final int amount;
  final double size;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CoinIcon(size + 2),
          const SizedBox(width: 5),
          Text(
            groupedNumber(amount),
            textDirection: TextDirection.ltr,
            style: plex(size, w: FontWeight.w700, color: _gold),
          ),
        ],
      ),
    );
  }
}

class _FrameDetails extends StatefulWidget {
  const _FrameDetails({required this.frame, required this.onPurchase});

  final FrameItem frame;
  final Future<void> Function() onPurchase;

  @override
  State<_FrameDetails> createState() => _FrameDetailsState();
}

class _FrameDetailsState extends State<_FrameDetails> {
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onPurchase();
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.code == 'insufficient_funds'
            ? 'رصيدك لا يكفي لشراء هذا الإطار'
            : e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.frame;
    return PopScope(
      canPop: !_busy,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 540),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF372541), _ink],
          ),
          border: Border(top: BorderSide(color: _gold)),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child:
                          Text('معاينة الإطار', style: kufi(14, color: _gold)),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: _cream),
                    ),
                  ],
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: ColoredBox(
                    color: _ink,
                    child: SizedBox(
                      height: (MediaQuery.sizeOf(context).height * 0.3)
                          .clamp(110.0, 240.0)
                          .toDouble(),
                      child: _FrameArt(asset: frame.assetUrl, preview: true),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(frame.nameAr, style: kufi(20, color: _cream)),
                const Divider(color: _line, height: 26),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        frame.owned ? 'الحالة' : 'السعر',
                        style: plex(14, color: _muted),
                      ),
                    ),
                    if (frame.owned)
                      Text(frame.equipped ? 'مفعّل' : 'في مجموعتك',
                          style: plex(14, color: _gold))
                    else
                      _Price(frame.priceCoins, size: 16),
                  ],
                ),
                if (_error case final error?)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(error,
                          style: plex(14, color: const Color(0xFFFFB4AD))),
                    ),
                  ),
                const SizedBox(height: 18),
                if (frame.owned)
                  Text(
                    'يمكنك إدارة هذا الإطار من «مظهري»',
                    style: plex(14, color: _muted),
                  )
                else
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: _ink,
                      minimumSize: const Size.fromHeight(50),
                      textStyle: kufi(14),
                    ),
                    child: _busy
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: _gold),
                          )
                        : const Text('شراء الإطار'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
