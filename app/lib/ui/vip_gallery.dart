import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/vip_styles.dart';
import 'svga.dart';
import 'vip_effects.dart';
import 'vip_stage.dart';
import 'vip_skins.dart';
import 'widgets.dart';

const _bg = Color(0xff100c09);
const _muted = Color(0xffd6bb91);

IconData _icon(String k) => switch (k) {
      'masks' => Icons.masks,
      'verified' => Icons.verified,
      'workspace_premium' => Icons.workspace_premium,
      'bolt' => Icons.bolt,
      'directions_car' => Icons.directions_car,
      'group_add' => Icons.group_add,
      'person_add_alt' => Icons.person_add_alt,
      'chat_bubble_outline' => Icons.chat_bubble_outline,
      'graphic_eq' => Icons.graphic_eq,
      'shield' => Icons.shield_outlined,
      'card_giftcard' => Icons.card_giftcard,
      'gpp_good' => Icons.gpp_good_outlined,
      'block' => Icons.block,
      'visibility_off' => Icons.visibility_off_outlined,
      'history_toggle_off' => Icons.history_toggle_off,
      'badge' => Icons.badge_outlined,
      'tag' => Icons.tag,
      'account_circle' => Icons.account_circle_outlined,
      'logout' => Icons.logout,
      'emoji_emotions' => Icons.emoji_emotions_outlined,
      'person_off' => Icons.person_off_outlined,
      'keyboard' => Icons.keyboard_outlined,
      'drive_file_rename_outline' => Icons.drive_file_rename_outline,
      'auto_awesome' => Icons.auto_awesome,
      'no_photography' => Icons.no_photography_outlined,
      'stars' => Icons.stars_outlined,
      'movie_filter' => Icons.movie_filter_outlined,
      _ => Icons.star_border_rounded,
    };

class VipGallery extends StatefulWidget {
  final List<Map> levels;
  final Map? mine;
  final String uid, name;
  final bool busy;
  final ValueChanged<int> buy, gift;
  final VoidCallback charge;
  const VipGallery(
      {super.key,
      required this.levels,
      required this.mine,
      required this.uid,
      required this.name,
      required this.busy,
      required this.buy,
      required this.gift,
      required this.charge});
  @override
  State<VipGallery> createState() => _VipGalleryState();
}

class _VipGalleryState extends State<VipGallery> {
  late int index;
  late final PageController pages;
  final tabs = ScrollController();
  @override
  void initState() {
    super.initState();
    index = math.max(0,
        widget.levels.indexWhere((l) => l['level'] == widget.mine?['level']));
    pages = PageController(initialPage: index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus(false);
    });
  }

  @override
  void didUpdateWidget(VipGallery old) {
    super.didUpdateWidget(old);
    if (index >= widget.levels.length) {
      index = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && pages.hasClients) pages.jumpToPage(0);
      });
    }
  }

  void _focus(bool animate) {
    if (!tabs.hasClients) return;
    final position = tabs.position;
    final x = (index * 76 + 50 - position.viewportDimension / 2)
        .clamp(0.0, position.maxScrollExtent);
    if (animate) {
      tabs.animateTo(x,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic);
    } else {
      tabs.jumpTo(x);
    }
  }

  @override
  void dispose() {
    pages.dispose();
    tabs.dispose();
    super.dispose();
  }

  Widget _tab(int i) {
    final active = i == index;
    final tier = widget.levels[i]['level'];
    return Semantics(
        selected: active,
        button: true,
        child: GestureDetector(
            key: ValueKey('vip-tab-$tier'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if ((index - i).abs() > 1 ||
                  MediaQuery.disableAnimationsOf(context)) {
                pages.jumpToPage(i);
              } else {
                pages.animateToPage(i,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic);
              }
            },
            child: SizedBox(
                width: 76,
                child: Center(
                    child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 69,
                        height: 31,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            gradient: active ? imperialGold : null,
                            boxShadow: active
                                ? const [
                                    BoxShadow(
                                        color: Color(0x3ad98b32),
                                        blurRadius: 13)
                                  ]
                                : null),
                        child: FittedBox(
                            child: Text('VIP $tier',
                                textDirection: TextDirection.ltr,
                                style: plex(16,
                                    w: FontWeight.w800,
                                    color:
                                        active ? _bg : const Color(0xffc8b8a6),
                                    height: 1.15))))))));
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.levels[index], tier = current['level'] as int;
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: _bg,
            body: SafeArea(
                child: Column(children: [
              DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                        Color.alphaBlend(
                            vipAccent(tier).withValues(alpha: .12), _bg),
                        _bg
                      ])),
                  child: Column(children: [
                    Row(children: [
                      IconButton(
                          tooltip: 'رجوع',
                          onPressed: () => Navigator.maybePop(context),
                          icon: const BackButtonIcon(),
                          color: goldInk),
                      Expanded(
                          child: Center(
                              child: FittedBox(
                                  child: Text('عضوية VIP',
                                      style: kufi(19,
                                          w: FontWeight.w800,
                                          color: goldInk))))),
                      IconButton(
                          tooltip: 'شحن',
                          onPressed: widget.charge,
                          icon: const CoinIcon(25)),
                    ]),
                    SizedBox(
                        height: 48,
                        child: ListView(
                            scrollDirection: Axis.horizontal,
                            controller: tabs,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            children: [
                              for (int i = 0; i < widget.levels.length; i++)
                                _tab(i)
                            ])),
                  ])),
              Expanded(
                  child: PageView.builder(
                      controller: pages,
                      itemCount: widget.levels.length,
                      onPageChanged: (i) {
                        setState(() => index = i);
                        _focus(true);
                      },
                      itemBuilder: (_, i) => TickerMode(
                          enabled: i == index,
                          child: _Collection(
                              key: ValueKey(widget.levels[i]['level']),
                              level: widget.levels[i],
                              uid: widget.uid,
                              name: widget.name)))),
              _footer(current),
            ]))));
  }

  Widget _footer(Map row) {
    final level = row['level'] as int;
    final price = row['priceCoins'] as int?;
    final enabled = row['active'] == true && price != null;
    final active = widget.mine?['level'] == level;
    final expiry = widget.mine?['expiresAt']?.toString().split('T').first;
    final days = row['durationDays'];
    final status =
        active && expiry != null ? 'مفعّل حتى $expiry' : 'لمدة $days يومًا';
    return Container(
        decoration: const BoxDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            gradient:
                LinearGradient(colors: [Color(0xff302014), Color(0xff1e1710)]),
            border: Border(top: BorderSide(color: Color(0xff906737)))),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(children: [
          Expanded(
              flex: 5,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                        child: enabled
                            ? Row(mainAxisSize: MainAxisSize.min, children: [
                                const CoinIcon(19),
                                const SizedBox(width: 6),
                                Text(groupedNumber(price),
                                    style: plex(22,
                                        w: FontWeight.w800,
                                        color: goldInk,
                                        height: 1.15))
                              ])
                            : Text('غير متاح للشراء',
                                style: plex(15,
                                    w: FontWeight.w700, color: goldInk))),
                    const SizedBox(height: 4),
                    FittedBox(
                        child: Text(enabled || active ? status : 'معاينة فقط',
                            style: plex(12, color: _muted))),
                  ])),
          if (enabled) ...[
            IconButton(
                tooltip: 'إهداء',
                onPressed: widget.busy ? null : () => widget.gift(level),
                icon: const Icon(Icons.card_giftcard_rounded, color: goldInk),
                style: IconButton.styleFrom(
                    side: const BorderSide(color: Color(0xff956e44)),
                    minimumSize: const Size.square(44))),
            const SizedBox(width: 8),
            Expanded(
                flex: 4,
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: imperialGold,
                        borderRadius: BorderRadius.circular(27)),
                    child: TextButton(
                        key: const ValueKey('vip-buy'),
                        onPressed: widget.busy ? null : () => widget.buy(level),
                        style: TextButton.styleFrom(
                            foregroundColor: _bg,
                            minimumSize: const Size(0, 46)),
                        child: widget.busy
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                    color: _bg, strokeWidth: 2))
                            : FittedBox(
                                child: Text(active ? 'تجديد' : 'شراء',
                                    style: plex(17,
                                        color: _bg, w: FontWeight.w800)))))),
          ] else
            TextButton.icon(
                onPressed: widget.charge,
                icon: const CoinIcon(18),
                label: Text('شحن', style: kufi(15, color: goldInk))),
        ]));
  }
}

enum _Kind { crest, frame, ride, portrait, title, perk }

class _Item {
  final _Kind kind;
  final String title;
  final String? icon;
  const _Item(this.kind, this.title, [this.icon]);
}

class _Collection extends StatelessWidget {
  final Map level;
  final String name, uid;
  const _Collection(
      {super.key, required this.level, required this.name, required this.uid});
  int get tier => level['level'] as int;
  Color get accent => vipAccent(tier);
  Iterable<Map> get granted =>
      ((level['perks'] ?? []) as List).whereType<Map>();
  bool _has(String key) => granted.any((p) => p['key'] == key);
  String? get frame =>
      _has('premium_profile') ? vipFrameUrlForLevel(level) : null;
  String? get car => _has('car') ? vipCarUrl(level) : null;
  VipStyle get preview => VipStyle.fromJson({
        ...level,
        'perks': [for (final p in granted) p['key']],
        'media': {
          for (final p in granted)
            if (p['key'] is String && p['value'] is String) p['key']: p['value']
        }
      });
  List<_Item> get designs => [
        const _Item(_Kind.crest, 'شارة العضوية'),
        if (frame != null) const _Item(_Kind.frame, 'إطار الصورة'),
        if (car != null) const _Item(_Kind.ride, 'مركبة الدخول'),
        _Item(_Kind.portrait, vipTitle(tier)),
        const _Item(_Kind.title, 'لوحة الاسم'),
      ];
  List<_Item> get benefits => [
        for (final p in (level['perks'] ?? []) as List)
          _Item(_Kind.perk, p['title'] as String, p['icon'] as String?)
      ];

  Widget _visual(_Item item, {bool full = false}) {
    switch (item.kind) {
      case _Kind.crest:
        return Image.asset(vipCrest(tier), fit: BoxFit.contain);
      case _Kind.portrait:
        return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(vipScene(tier),
                fit: full ? BoxFit.contain : BoxFit.cover,
                alignment: full ? Alignment.center : Alignment.topRight));
      case _Kind.title:
        return Center(child: VipPlaque(full ? name : 'VIP $tier', red: true));
      case _Kind.frame:
        final preset = level['framePreset'];
        final posterAsset = level['frameUrl'] == null &&
                preset is int &&
                preset >= 1 &&
                preset <= 12
            ? Image.asset('assets/vip/frame$preset.webp', fit: BoxFit.contain)
            : null;
        if (!full && posterAsset != null) return posterAsset;
        return Stack(fit: StackFit.expand, children: [
          if (full)
            LayoutBuilder(
                builder: (_, b) => Center(
                    child: Avatar(
                        name: name,
                        key2: uid,
                        size: math.min(b.maxHeight, b.maxWidth) * .55))),
          if (isSvgaUrl(frame!))
            SvgaView(
                url: frame!, placeholder: posterAsset, showLoadStatus: true)
          else
            Image.network(frame!,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.broken_image_outlined, color: goldInk)),
        ]);
      case _Kind.ride:
        if (full) return VipRidePreview(url: car!);
        final preset = level['carPreset'];
        if (level['carUrl'] == null &&
            preset is int &&
            preset >= 1 &&
            preset <= 12) {
          return Image.asset(
              vipFlowRides.containsKey(preset)
                  ? vipCarUrl(level, thumbnail: true)!
                  : 'assets/vip/car$preset.webp',
              fit: BoxFit.contain);
        }
        final poster = vipCarUrl(level, thumbnail: true)!;
        if (isSvgaUrl(poster)) return SvgaView(url: poster);
        return Image.network(poster,
            fit: BoxFit.contain,
            cacheWidth: 340,
            errorBuilder: (_, __, ___) => const Icon(
                Icons.directions_car_rounded,
                size: 38,
                color: goldInk));
      case _Kind.perk:
        return Center(child: _medal(item.icon, full ? 105 : 54));
    }
  }

  Widget _medal(String? icon, double size) => Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(1.15),
      decoration:
          const BoxDecoration(shape: BoxShape.circle, gradient: imperialGold),
      child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                  center: const Alignment(0, -.72),
                  radius: .95,
                  colors: [
                    Color.alphaBlend(
                        accent.withValues(alpha: .29), const Color(0xff37291c)),
                    const Color(0xff160f09)
                  ]),
              border: Border.all(color: _bg, width: 2)),
          child: ShaderMask(
              shaderCallback: imperialGold.createShader,
              blendMode: BlendMode.srcIn,
              child: Icon(_icon(icon ?? ''),
                  size: size * .52, color: Colors.white))));

  Widget _heading(String title) => Padding(
      padding: const EdgeInsets.only(bottom: 14, top: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (int i = 0; i < 2; i++) ...[
          if (i == 1)
            Flexible(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        child: Text(title,
                            style: kufi(18,
                                w: FontWeight.w800, color: goldInk))))),
          Transform.flip(
              flipX: i == 0,
              child: Row(
                  textDirection: TextDirection.ltr,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const DecoratedBox(
                        decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [
                          Colors.transparent,
                          Color(0xffc3924f)
                        ])),
                        child: SizedBox(width: 37, height: 1)),
                    Transform.rotate(
                        angle: .785,
                        child: const ColoredBox(
                            color: goldInk,
                            child: SizedBox.square(dimension: 5))),
                  ])),
        ]
      ]));

  Widget _tile(BuildContext context, List<_Item> items, int i) {
    final item = items[i];
    return Semantics(
        button: true,
        child: GestureDetector(
            key: ValueKey('design-$tier-$i'),
            onTap: () => _open(context, items, i),
            child: Container(
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          const Color(0xffaa8049),
                          accent.withValues(alpha: .2),
                          const Color(0xff74502e)
                        ])),
                padding: const EdgeInsets.all(1),
                child: Container(
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        gradient: RadialGradient(
                            center: const Alignment(-.3, -.65),
                            radius: 1.24,
                            colors: [
                              Color.alphaBlend(accent.withValues(alpha: .19),
                                  const Color(0xff372217)),
                              const Color(0xff20150f)
                            ])),
                    padding: const EdgeInsets.fromLTRB(7, 10, 7, 8),
                    child: Column(children: [
                      Expanded(child: SizedBox.expand(child: _visual(item))),
                      const SizedBox(height: 8),
                      FittedBox(
                          child: Text(item.title,
                              maxLines: 1,
                              style: plex(13,
                                  w: FontWeight.w700,
                                  color: goldInk,
                                  height: 1.22))),
                    ])))));
  }

  @override
  Widget build(BuildContext context) {
    final items = designs, perks = benefits;
    return SingleChildScrollView(
        key: PageStorageKey('level-$tier'),
        child: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 530),
                child: Column(children: [
                  VipStage(
                      level: tier,
                      name: name,
                      onPreview: () => _open(context, items,
                          items.indexWhere((e) => e.kind == _Kind.portrait))),
                  _heading('تصاميم المستوى'),
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: LayoutBuilder(builder: (_, b) {
                        final height =
                            (b.maxWidth / 3 * 1.12).clamp(112.0, 155.0);
                        return Column(children: [
                          for (int start = 0; start < items.length; start += 3)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: SizedBox(
                                    height: height,
                                    child: Row(children: [
                                      for (int i = start;
                                          i < math.min(items.length, start + 3);
                                          i++) ...[
                                        if (i > start) const SizedBox(width: 9),
                                        Expanded(
                                            flex: items.length - start == 2 &&
                                                    i == start
                                                ? 2
                                                : 1,
                                            child: _tile(context, items, i)),
                                      ]
                                    ]))),
                        ]);
                      })),
                  _heading(perks.isEmpty
                      ? 'الامتيازات'
                      : 'الامتيازات  ·  ${perks.length}'),
                  if (perks.isEmpty)
                    Padding(
                        padding: const EdgeInsets.all(18),
                        child: Text('لم تُحدّد امتيازات هذا المستوى بعد',
                            style: plex(14, color: _muted)))
                  else
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: LayoutBuilder(builder: (context, b) {
                          final cols = b.maxWidth >= 395 ? 4 : 3;
                          return Wrap(
                              runSpacing: 21,
                              alignment: WrapAlignment.start,
                              children: [
                                for (int i = 0; i < perks.length; i++)
                                  SizedBox(
                                      width: b.maxWidth / cols,
                                      child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () => _open(context, perks, i),
                                          child: Column(children: [
                                            _visual(perks[i]),
                                            const SizedBox(height: 8),
                                            Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 4),
                                                child: Text(perks[i].title,
                                                    textAlign: TextAlign.center,
                                                    style: plex(13,
                                                        w: FontWeight.w500,
                                                        color: goldInk,
                                                        height: 1.35))),
                                          ]))),
                              ]);
                        })),
                  const SizedBox(height: 25),
                ]))));
  }

  Widget _largeVisual(_Item item) {
    if (item.kind == _Kind.perk) {
      final v = preview;
      final display = name.trim().isEmpty ? 'عضو' : name;
      if (item.icon == 'bolt') return VipArrival(v, uid, display);
      if (item.icon == 'chat_bubble_outline') {
        return Center(
            child: VipBubble(v,
                child: Text('أهلًا بكم في غرفتي',
                    style: kufi(15, color: goldInk))));
      }
      if (item.icon == 'badge' || item.icon == 'drive_file_rename_outline') {
        return Center(child: VipName(display, v, kufi(27)));
      }
      if (item.icon == 'tag') {
        return Center(
            child: Text('ID 123456',
                style: kufi(22, color: v.idColor ?? goldInk)));
      }
      if (item.icon == 'stars' ||
          item.icon == 'movie_filter' ||
          item.icon == 'auto_awesome') {
        final card = item.icon == 'stars';
        return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(fit: StackFit.expand, children: [
              if (item.icon != 'auto_awesome') VipBackdrop(v, card: card),
              Align(
                  alignment: card || item.icon == 'auto_awesome'
                      ? Alignment.center
                      : const Alignment(.85, .15),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (card)
                          VipPortrait(v, uid, display)
                        else
                          Avatar(name: display, key2: uid, size: 60),
                        const SizedBox(height: 9),
                        VipName(display, v, kufi(18)),
                        if (item.icon == 'auto_awesome') VipDecoration(v),
                      ]))),
            ]));
      }
      if (item.icon == 'verified') return _visual(designs.first, full: true);
      if (item.icon == 'directions_car' && car != null) {
        return VipRidePreview(url: car!);
      }
      if (item.icon == 'workspace_premium' && frame != null) {
        return _visual(const _Item(_Kind.frame, ''), full: true);
      }
      if (item.icon == 'keyboard') {
        return Center(
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ColorTypingText(name, style: kufi(31), level: tier)));
      }
    }
    return _visual(item, full: true);
  }

  String _caption(_Item item) {
    switch (item.kind) {
      case _Kind.crest:
        return 'شارة ${vipTitle(tier)} الخاصة بمستوى VIP $tier';
      case _Kind.ride:
        return 'اضغط على رمز التكبير لمشاهدة المركبة بملء الشاشة';
      case _Kind.frame:
        return 'معاينة الإطار على صورتك الشخصية';
      case _Kind.title:
        return 'معاينة اسمك في لوحة المستوى';
      case _Kind.portrait:
        return 'VIP $tier   ·   ${vipTitle(tier)}';
      case _Kind.perk:
        return switch (item.icon) {
          'stars' => 'تظهر بطاقتك عند الضغط على صورتك داخل الغرفة.',
          'chat_bubble_outline' => 'خلفية رسائلك في الغرفة والمحادثات الخاصة.',
          'bolt' => 'يظهر اسمك وصورتك عند دخول الغرفة.',
          'movie_filter' => 'خلفية ملفك الشخصي مع شرارات ضوئية.',
          'graphic_eq' => 'تظهر موجات مضيئة حول صورتك أثناء التحدث على المايك.',
          'visibility_off' =>
            'يمكنك اختيار الدخول المخفي من إعدادات ملفك الشخصي.',
          'masks' => 'اختر الدخول الغامض لإخفاء اسمك عند دخول الغرف.',
          'account_circle' =>
            'يمكنك اختيار صورة متحركة بصيغة GIF من تعديل الملف الشخصي.',
          'drive_file_rename_outline' ||
          'badge' =>
            'معاينة لتأثير اللون على اسمك.',
          'history_toggle_off' => 'تستطيع إخفاء زياراتك للملفات الشخصية.',
          _ => 'ضمن امتيازات ${vipTitle(tier)}  ·  VIP $tier',
        };
    }
  }

  Widget _previewCard(_Item item, int i, int count) {
    final surface = BoxDecoration(
      border: Border.all(color: const Color(0xffcf9a54), width: 1.4),
      borderRadius: BorderRadius.circular(21),
      gradient: RadialGradient(radius: 1, center: Alignment.topCenter, colors: [
        Color.alphaBlend(
            accent.withValues(alpha: .21), const Color(0xff453021)),
        const Color(0xff1d120c)
      ]),
    );
    final media = Container(
      decoration: BoxDecoration(
          border: Border.all(color: const Color(0xff906638)),
          color: const Color(0x660b0703),
          borderRadius: BorderRadius.circular(15)),
      padding: const EdgeInsets.all(9),
      child: SizedBox.expand(child: _largeVisual(item)),
    );
    return Center(
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: AspectRatio(
                aspectRatio: .75,
                child: LayoutBuilder(builder: (_, b) {
                  final top = b.maxWidth * .11;
                  Widget label(String text, double size) => Center(
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ConstrainedBox(
                              constraints:
                                  BoxConstraints(maxWidth: b.maxWidth - 32),
                              child: Text(text,
                                  style:
                                      kufi(size, color: goldInk, height: 1.4),
                                  textAlign: TextAlign.center))));
                  return Stack(alignment: Alignment.topCenter, children: [
                    Positioned.fill(
                        top: top,
                        child: DecoratedBox(
                          decoration: surface,
                          child: Padding(
                              padding: EdgeInsets.fromLTRB(15, top, 15, 12),
                              child: Column(children: [
                                Expanded(flex: 2, child: label(item.title, 20)),
                                Expanded(flex: 8, child: media),
                                Expanded(
                                    flex: 2, child: label(_caption(item), 14)),
                                FittedBox(
                                    child: Text('${i + 1}  /  $count',
                                        textDirection: TextDirection.ltr,
                                        style: plex(13, color: _muted))),
                              ])),
                        )),
                    Positioned(
                        top: 0, left: 2, right: 2, child: ornament('crown')),
                  ]);
                }))));
  }

  Future<void> _open(BuildContext context, List<_Item> items, int index) async {
    final controller =
        PageController(viewportFraction: .84, initialPage: index);
    try {
      await showDialog<void>(
          context: context,
          barrierColor: const Color(0xd9080604),
          builder: (ctx) {
            final carousel = PageView.builder(
                controller: controller,
                itemCount: items.length,
                itemBuilder: (_, i) => _previewCard(items[i], i, items.length));
            final close = DecoratedBox(
                decoration: const BoxDecoration(
                    shape: BoxShape.circle, gradient: imperialGold),
                child: IconButton(
                    tooltip: 'إغلاق المعاينة',
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: _bg)));
            return Directionality(
                textDirection: TextDirection.rtl,
                child: Center(
                    child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxWidth: 510, maxHeight: 550),
                        child: Material(
                            color: Colors.transparent,
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(child: carousel),
                                  const SizedBox(height: 12),
                                  close,
                                  const SizedBox(height: 12),
                                ])))));
          });
    } finally {
      controller.dispose();
    }
  }
}
