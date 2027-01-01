import '../core/models.dart';
import 'launch_offer.dart';
import 'app_patch.dart';
import 'feature_window.dart';
import 'gift_fade.dart';
import 'android_update.dart';
import 'advertisement_web.dart';
import 'recharge_screen.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/catalog.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../room/active_room.dart';
import 'explore_screen.dart';
import 'games_hub_screen.dart';
import 'home_screen.dart';
import 'messages_screen.dart';
import 'profile_screen.dart';
import 'room_screen.dart';
import 'widgets.dart';
import 'visible_polling.dart';
import 'connections.dart';

/// الشريط السفلي (5 أيقونات): الرئيسية، استكشاف، الألعاب، الرسائل (بشارة غير المقروء)، أنا.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell>
    with WidgetsBindingObserver, VisiblePolling<Shell> {
  Map _nav = const {};
  List<FeatureWindow> _windows = const [];
  AppPatch _patch = const AppPatch();
  bool _first = true;

  void _shortage() {
    Future.microtask(() {
      if (mounted) RechargeScreen.showQuick(context, shortage: true);
    });
  }

  @override
  void dispose() {
    if (Api.i.onInsufficientCoins == _shortage) {
      Api.i.onInsufficientCoins = null;
    }
    super.dispose();
  }

  Future<void> _appearance() async {
    try {
      final config = await Api.i.get('/appearance') as Map;
      if (!mounted) return;
      setState(() {
        _nav = config['navigation'] as Map? ?? const {};
        _patch = AppPatch.read(_nav['patch']);
        _windows = FeatureWindow.read(_nav['patch']);
      });
      refreshGiftFade(_nav['patch']);
      appAccent.value = _patch.accent;
      if (!_first) return;
      _first = false;
      final launch = config['launch'] as Map?;
      if (launch == null || launch['enabled'] != true) return;
      final id = launch['bannerId'];
      final banner = id == null
          ? null
          : PromoBanner.fromJson(await Api.i.get('/banners/$id') as Map);
      if (!mounted || tab != 0 || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final open = await showDialog<bool>(
          context: context,
          barrierColor: Colors.black54,
          builder: (_) => LaunchOffer(data: launch, banner: banner));
      if (!mounted || open != true) return;
      if (banner == null) {
        await RechargeScreen.showQuick(context);
      } else {
        await openAdvertisementWeb(
            context,
            banner.targetUrl == null
                ? hostedAdvertisementUri(banner.id)
                : advertisementHttpsUri(banner.targetUrl));
      }
    } on ApiException {
      // An expired or unpublished ad must never block entry.
    }
  }

  Widget _art(String key, bool selected) {
    final url = (selected ? _nav['${key}Selected'] : null) as String?;
    final image = url != null && url.isNotEmpty ? url : _nav[key] as String?;
    final fallback = Image.asset(
        'assets/navigation/ic_tabbar_${key}_${selected ? 's' : 'n'}.webp',
        width: 30,
        height: 30,
        excludeFromSemantics: true);
    return image == null || image.isEmpty
        ? fallback
        : Image.network(image,
            width: 30,
            height: 30,
            cacheWidth: 144,
            excludeFromSemantics: true,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => fallback);
  }

  int tab = 0;
  int unread = 0;
  final visited = <int>{0};
  static const pages = [
    HomeScreen(),
    ExploreScreen(),
    GamesHubScreen(embedded: true),
    MessagesScreen(),
    ProfileScreen()
  ];
  @override
  Duration get refreshInterval => const Duration(seconds: 20);
  @override
  Future<void> refreshVisible() async {
    await Future.wait([_unread(), _appearance()]);
  }

  @override
  void initState() {
    super.initState();
    Api.i.onInsufficientCoins = _shortage;
    Catalog.load();
    checkAndroidUpdate(context, silent: true);
  }

  Future<void> _unread() async {
    try {
      final r = await Api.i.get('/dm/unread') as Map;
      if (mounted) setState(() => unread = (r['unread'] as num).toInt());
    } catch (_) {}
  }

  Widget _item(int i, IconData on, IconData off, String label,
      {int badge = 0, String? art}) {
    final sel = tab == i;
    final custom = _patch.labels.isEmpty ? '' : _patch.labels[i];
    if (custom.isNotEmpty) label = custom;
    return Expanded(
      child: Semantics(
        label: label,
        button: true,
        selected: sel,
        value: badge > 0 ? '$badge غير مقروءة' : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() {
              tab = i;
              visited.add(i);
            });
            if (i == 3) _unread();
          },
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Stack(clipBehavior: Clip.none, children: [
                AnimatedScale(
                  scale: sel ? 1.1 : 1,
                  duration: const Duration(milliseconds: 160),
                  child: art == null
                      ? Icon(sel ? on : off,
                          size: 30, color: sel ? Y.ink : Y.muted)
                      : _art(art, sel),
                ),
                if (badge > 0)
                  PositionedDirectional(
                    top: -8,
                    end: -10,
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 18, minHeight: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: Y.pink,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: Colors.white, width: 1.5)),
                      child: Text(badge > 99 ? '99+' : '$badge',
                          style: plex(10.5,
                              w: FontWeight.w700,
                              color: Colors.white,
                              height: 1.1)),
                    ),
                  ),
              ]),
              const SizedBox(height: 5),
              if (custom.isNotEmpty)
                FittedBox(fit: BoxFit.scaleDown, child: Text(custom,
                  style: TextStyle(fontSize: 11, color: sel ? (_patch.accent ?? Y.teal) : Y.ink)))
              else
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: sel ? 22 : 0,
                height: 3.5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [_patch.accent ?? Y.mint, _patch.accent ?? Y.teal]),
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: sel
                      ? [
                          BoxShadow(
                              color: Y.mint.withValues(alpha: .45),
                              blurRadius: 6,
                              offset: const Offset(0, 1))
                        ]
                      : null,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// الغرفة المصغّرة: شريط فوق التنقل. اضغط للعودة، أو أغلقها لمغادرة الصوت.
  Widget _miniBar() {
    final r = ActiveRoom.i;
    if (!r.active) return const SizedBox.shrink();
    final v = r.voice;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => RoomScreen(
                  roomId: r.roomId!,
                  title: r.title ?? '',
                  password: r.password))),
      child: Container(
        height: 56,
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF102A24), Color(0xFF173A31)]),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Y.mint.withValues(alpha: .35)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: .18),
                blurRadius: 14,
                offset: const Offset(0, 5))
          ],
        ),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: Y.mint.withValues(alpha: .2), shape: BoxShape.circle),
            child:
                const Center(child: Icn(Ic.headset, size: 18, color: Y.mint)),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Text(r.title ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: plex(13.5, w: FontWeight.w600, color: Colors.white))),
          if (v != null && v.connected)
            GestureDetector(
              onTap: () => v.setMic(!v.micOn),
              child: Container(
                width: 34,
                height: 34,
                margin: const EdgeInsetsDirectional.only(end: 8),
                decoration: BoxDecoration(
                    color: v.micOn
                        ? Colors.white.withValues(alpha: .14)
                        : C.red.withValues(alpha: .25),
                    shape: BoxShape.circle),
                child: Center(
                    child: Icn(v.micOn ? Ic.mic : Ic.micOff,
                        size: 18, color: v.micOn ? Colors.white : C.red)),
              ),
            ),
          GestureDetector(
            onTap: () => r.leave(),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                  color: C.red.withValues(alpha: .18), shape: BoxShape.circle),
              child: const Center(child: Icn(Ic.power, size: 17, color: C.red)),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: tab == 0 ? Y.bg : (tab == 4 ? C.paper : C.ink),
      body: Column(children: [
        const ConnectionList(compact: true),
        FeatureButtons(_windows, 'tab$tab'),
        _patch.links(context, tab),
        Expanded(
            child: IndexedStack(index: tab, children: [
          for (var i = 0; i < pages.length; i++)
            TickerMode(
                enabled: i == tab,
                child:
                    visited.contains(i) ? pages[i] : const SizedBox.shrink()),
        ])),
        ListenableBuilder(
            listenable: ActiveRoom.i, builder: (_, __) => _miniBar()),
      ]),
      bottomNavigationBar: Container(
        height: 68 + bottom,
        padding: EdgeInsets.fromLTRB(8, 4, 8, bottom),
        decoration: BoxDecoration(
          color: Color(int.tryParse(
                  (_nav['color'] as String? ?? '').replaceFirst('#', 'ff'),
                  radix: 16) ??
              0xFFFFFFFF),
          image: (_nav['background'] as String? ?? '').isEmpty
              ? null
              : DecorationImage(
                  image: NetworkImage(_nav['background'] as String),
                  fit: BoxFit.cover,
                  onError: (_, __) {}),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          border: const Border(top: BorderSide(color: Y.line)),
          boxShadow: [
            BoxShadow(
                color: const Color(0xFF0E2A22).withValues(alpha: .07),
                blurRadius: 20,
                offset: const Offset(0, -6))
          ],
        ),
        child: Row(children: [
          _item(0, Icons.home_rounded, Icons.home_outlined, 'الرئيسية',
              art: 'live'),
          _item(1, Icons.explore_rounded, Icons.explore_outlined, 'استكشاف',
              art: 'explore'),
          _item(2, Icons.sports_esports_rounded, Icons.sports_esports_outlined,
              'الألعاب',
              art: 'games'),
          _item(3, Icons.chat_bubble_rounded, Icons.chat_bubble_outline_rounded,
              'الرسائل',
              badge: unread, art: 'chat'),
          _item(4, Icons.person_rounded, Icons.person_outline_rounded, 'أنا',
              art: 'me'),
        ]),
      ),
    );
  }
}
