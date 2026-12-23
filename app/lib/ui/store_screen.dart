import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'svga.dart';
import 'widgets.dart';

const _ink = Color(0xFF100D07);
const _surface = Color(0xFF2A200F);
const _line = Color(0xFF816437);
const _gold = Color(0xFFF6D88E);
const _cream = Color(0xFFFFF2DF);
const _muted = Color(0xFFD8C39C);

class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key});

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  List<FrameItem>? _frames;
  int? _balance;
  String? _error;
  String? _sectionId;
  List<StoreSection> _sections = [];

  StoreSection? get _selected =>
      _sections.where((section) => section.id == _sectionId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final catalog = await Api.i.get('/store/catalog') as Map;
      final wallet = await Api.i.get('/wallet') as Map;
      if (!mounted) return;
      setState(() {
        _frames = (catalog['items'] as List)
            .map((item) => FrameItem.fromJson(item as Map))
            .toList();
        _sections = (catalog['sections'] as List)
            .cast<Map>()
            .map(StoreSection.fromJson)
            .toList();
        if (_selected == null) {
          _sectionId =
              _sections.where((s) => s.id == 'frames').firstOrNull?.id ??
                  _sections.firstOrNull?.id;
        }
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
    final uid = ['avatar', 'mic', 'wave'].contains(frame.kind)
        ? FirebaseAuth.instance.currentUser?.uid
        : null;
    final profile = uid == null ? null : Profiles.get(uid);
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
          profile: profile,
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
          body: CustomPaint(
            foregroundPainter: const _GoldDecoration(),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: _ink,
                image: DecorationImage(
                  image: AssetImage('assets/store/hall.webp'),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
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
                                  style: kufi(23,
                                      w: FontWeight.w700, color: _gold),
                                ),
                              ),
                              if (_balance case final balance?)
                                Semantics(
                                  label: 'الرصيد',
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(colors: [
                                        Color(0xFF4B3615),
                                        Color(0xFF2C200C)
                                      ]),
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
                        if (_selected case final section?) ...[
                          _sectionBar(),
                          const _GoldRule(curved: true),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(section.name,
                                  style: kufi(15, color: _cream)),
                            ),
                          ),
                        ],
                        Expanded(child: _catalog()),
                      ],
                    ),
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
      height: 107,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _sections.length,
        separatorBuilder: (_, index) => const SizedBox(width: 8),
        itemBuilder: (_, index) {
          final section = _sections[index];
          final selected = section.id == _sectionId;
          return Semantics(
            selected: selected,
            button: true,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(42)),
                onTap: () => setState(() => _sectionId = section.id),
                child: Ink(
                  width: 80,
                  decoration: selected
                      ? const BoxDecoration(
                          borderRadius:
                              BorderRadius.vertical(top: Radius.circular(42)),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFFC3954B),
                              Color(0xFF7C5727),
                              Color(0x002A200F)
                            ],
                          ),
                        )
                      : null,
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _SectionArt(section: section, size: selected ? 52 : 45),
                      const SizedBox(height: 7),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(section.name,
                            style: kufi(10, color: selected ? _cream : _gold)),
                      ),
                    ],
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
    final section = _selected;
    final items = frames
        .where((item) =>
            item.listed &&
            (section?.kind == 'home' || item.sectionId == section?.id))
        .toList();
    if (items.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (section != null) _SectionArt(section: section, size: 68),
          const SizedBox(height: 12),
          Text('لا توجد منتجات في هذا القسم حالياً',
              style: kufi(13, color: _muted)),
        ]),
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
          itemCount: items.length,
          itemBuilder: (_, index) {
            final frame = items[index];
            return _FrameCard(
              key: ValueKey(frame.id),
              frame: frame,
              glow: _frameLights[index % _frameLights.length],
              onTap: () => _preview(frame),
            );
          },
        );
      },
    );
  }
}

class _SectionArt extends StatelessWidget {
  const _SectionArt({required this.section, required this.size});

  final StoreSection section;
  final double size;

  @override
  Widget build(BuildContext context) {
    final index =
        storeEffectNames.keys.toList().indexOf(section.kind).clamp(0, 7);
    final fallback = Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned(
          left: -(index % 4) * size,
          top: -(index ~/ 4) * size,
          width: size * 4,
          height: size * 2,
          child: Image.asset(
            'assets/store/sections.webp',
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ],
    );
    final url = section.iconUrl;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: url == null
            ? fallback
            : Image.network(
                url,
                fit: BoxFit.contain,
                cacheWidth:
                    (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
                errorBuilder: (_, error, trace) => fallback,
              ),
      ),
    );
  }
}

const _frameLights = [
  Color(0xFF70477A),
  Color(0xFFBA8035),
  Color(0xFF326451),
  Color(0xFF794633),
  Color(0xFF3A527A),
];

class _FrameCard extends StatelessWidget {
  const _FrameCard(
      {super.key,
      required this.frame,
      required this.glow,
      required this.onTap});

  final FrameItem frame;
  final Color glow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      side: BorderSide(color: _line),
    );
    return Material(
      shape: shape,
      clipBehavior: Clip.antiAlias,
      color: _surface,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.38),
              radius: 0.82,
              colors: [glow, const Color(0xFF342614), _surface],
              stops: const [0, 0.65, 1],
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(3),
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
                  color: Color(0xB336250F),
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
      ),
    );
  }
}

class _FrameArt extends StatelessWidget {
  const _FrameArt(
      {required this.asset,
      this.preview = false,
      this.withPortrait = false,
      this.profile});

  final String? asset;
  final bool preview, withPortrait;
  final UserLite? profile;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: preview
          ? const BoxDecoration(
              gradient: RadialGradient(
                colors: [Color(0xFF74511F), Color(0x002A200F)],
                radius: 0.72,
              ),
            )
          : const BoxDecoration(),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final diameter = constraints.biggest.shortestSide;
          return Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              if (withPortrait)
                Center(
                  child:
                      _PreviewPortrait(profile: profile, size: diameter * 0.39),
                )
              else if (asset == null)
                Center(
                    child: Icon(Icons.diamond_rounded,
                        size: diameter * 0.26, color: _gold)),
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

class _PreviewPortrait extends StatelessWidget {
  const _PreviewPortrait({required this.profile, required this.size});

  final UserLite? profile;
  final double size;

  @override
  Widget build(BuildContext context) {
    final photo = profile?.photo;
    final fallback =
        Icon(Icons.person_rounded, size: size * 0.55, color: _gold);
    return Container(
      height: size,
      width: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _surface,
        border: Border.all(color: _line),
      ),
      child: photo == null
          ? fallback
          : Image.network(
              photo,
              fit: BoxFit.cover,
              cacheWidth:
                  (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
              errorBuilder: (_, error, trace) => fallback,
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
  const _FrameDetails(
      {required this.frame, required this.onPurchase, this.profile});

  final FrameItem frame;
  final Future<void> Function() onPurchase;
  final Future<UserLite>? profile;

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
            ? 'رصيدك لا يكفي لشراء هذا المنتج'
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
            colors: [Color(0xFF8B5A24), Color(0xFF4C2F12), Color(0xFF2A190C)],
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
                      child: Row(
                        children: [
                          const Expanded(child: _GoldRule()),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              gradient: _metal,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: _gold),
                            ),
                            child: Text('معاينة المنتج',
                                style: kufi(12, color: _ink)),
                          ),
                          const Expanded(child: _GoldRule()),
                        ],
                      ),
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
                      child: CustomPaint(
                        foregroundPainter:
                            const _GoldDecoration(ornament: true),
                        child: FutureBuilder<UserLite>(
                          future: widget.profile,
                          builder: (_, snapshot) => _FrameArt(
                            asset: frame.assetUrl,
                            preview: true,
                            withPortrait:
                                ['avatar', 'mic', 'wave'].contains(frame.kind),
                            profile: snapshot.data,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(frame.nameAr, style: kufi(20, color: _cream)),
                const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: _GoldRule()),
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
                if (frame.kind == 'ring')
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('يتطلب التفعيل ارتباط CP مقبولاً',
                        style: plex(13, color: _muted)),
                  ),
                const SizedBox(height: 18),
                if (frame.owned)
                  Text(
                    'يمكنك إدارة هذا المنتج من «مظهري»',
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
                        : Text(frame.kind == 'avatar'
                            ? 'شراء الإطار'
                            : 'شراء المنتج'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _metal = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFFFFEDB8), Color(0xFFC3863A), Color(0xFFF7D789)],
  stops: [0, 0.55, 1],
);

class _GoldRule extends StatelessWidget {
  const _GoldRule({this.curved = false});

  final bool curved;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: curved ? 18 : 4),
        child: SizedBox(
          width: double.infinity,
          height: curved ? 24 : 12,
          child:
              CustomPaint(painter: _GoldDecoration(rule: true, curved: curved)),
        ),
      );
}

class _GoldDecoration extends CustomPainter {
  const _GoldDecoration(
      {this.rule = false, this.curved = false, this.ornament = false});

  final bool rule;
  final bool curved;
  final bool ornament;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    if (ornament) {
      final bounds = (Offset.zero & size).deflate(5);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = _metal.createShader(bounds);
      canvas.drawRRect(
          RRect.fromRectAndRadius(bounds, const Radius.circular(16)), stroke);
      for (final x in [18.0, w - 18]) {
        for (final y in [18.0, h - 18]) {
          final star = Path()
            ..moveTo(x, y - 6)
            ..quadraticBezierTo(x, y, x + 6, y)
            ..quadraticBezierTo(x, y, x, y + 6)
            ..quadraticBezierTo(x, y, x - 6, y)
            ..quadraticBezierTo(x, y, x, y - 6);
          canvas.drawPath(star, Paint()..color = _gold);
        }
      }
      return;
    }
    if (rule) {
      final y = curved ? 3.0 : h / 2;
      final middle = curved ? h - 6 : y;
      final path = Path()..moveTo(0, y);
      path.quadraticBezierTo(w / 2, middle * 2 - y, w, y);
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..shader = const LinearGradient(
              colors: [Colors.transparent, _gold, Colors.transparent],
            ).createShader(Offset.zero & size));
      final x = w / 2;
      canvas.drawPath(
          Path()
            ..moveTo(x, middle - 5)
            ..lineTo(x + 3, middle)
            ..lineTo(x, middle + 5)
            ..lineTo(x - 3, middle)
            ..close(),
          Paint()..color = _gold);
      return;
    }
    // Sparse highlights stay behind the product artwork and text.
    for (var i = 1; i <= 78; i++) {
      final x = ((i * 163) % 787) / 787 * w;
      final y = ((i * 137) % 347) / 347 * h * 0.76;
      final opacity = (1 - y / h) * (i % 5 == 0 ? 0.3 : 0.12);
      final paint = Paint()..color = _gold.withValues(alpha: opacity);
      canvas.drawCircle(Offset(x, y), i % 5 == 0 ? 1 : 0.55, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GoldDecoration oldDelegate) =>
      oldDelegate.rule != rule ||
      oldDelegate.curved != curved ||
      oldDelegate.ornament != ornament;
}
