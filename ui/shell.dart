import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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

/// فهارس التبويبات. الترتيب في الـ Row هو نفسه؛ والاتجاه RTL يضع الرئيسية في أقصى اليمين
/// تماماً كما في YoHo: الرئيسية، استكشاف، الألعاب، الرسائل، أنا.
class _Tab {
  static const home = 0;
  static const explore = 1;
  static const games = 2;
  static const messages = 3;
  static const profile = 4;
}

/// الشاشات التي لم تُعد صياغتها بالثيم الفاتح بعد؛ يتحول الشريط السفلي معها إلى الداكن
/// كي لا يظهر نص فاتح على خلفية فاتحة. احذف التبويب من هذه المجموعة عند إعادة تصميمه.
const _darkTabs = <int>{_Tab.explore, _Tab.games, _Tab.messages};

/// الشريط السفلي بخمس أيقونات (بدون عناوين) مع شارة حمراء لعدّاد الرسائل غير المقروءة.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = _Tab.home;
  int unread = 0;
  Timer? unreadTimer;

  @override
  void initState() {
    super.initState();
    Catalog.load();
    _unread();
    unreadTimer = Timer.periodic(const Duration(seconds: 20), (_) => _unread());
  }

  @override
  void dispose() {
    unreadTimer?.cancel();
    super.dispose();
  }

  Future<void> _unread() async {
    try {
      final r = await Api.i.get('/dm/unread') as Map;
      if (mounted) setState(() => unread = (r['unread'] as num).toInt());
    } catch (_) {}
  }

  bool get _dark => _darkTabs.contains(tab);

  void _select(int i) {
    setState(() => tab = i);
    if (i == _Tab.messages) _unread();
  }

  Widget _item(int i, String icon, String label, {bool fillable = true, int badge = 0}) {
    final on = tab == i;
    final Color col = on ? (_dark ? C.cream : C.textDark) : (_dark ? C.muted : C.textFaint);
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _select(i),
          child: Center(
            child: Stack(clipBehavior: Clip.none, children: [
              AnimatedScale(
                scale: on ? 1.08 : 1,
                duration: const Duration(milliseconds: 160),
                child: _NavIcon(paths: icon, color: col, filled: on && fillable),
              ),
              if (badge > 0)
                PositionedDirectional(
                  top: -7,
                  end: -11,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.badge,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: _dark ? C.surface : C.card, width: 1.5),
                    ),
                    child: Text(
                      badge > 99 ? '99+' : '$badge',
                      textAlign: TextAlign.center,
                      style: plex(10.5, w: FontWeight.w700, color: Colors.white, height: 1.1),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  /// الغرفة المصغّرة: شريط عائم فوق التنقل. اضغط للعودة، أو أغلقها لمغادرة الصوت.
  Widget _miniBar() {
    final r = ActiveRoom.i;
    if (!r.active) return const SizedBox.shrink();
    final v = r.voice;
    final dark = _dark;
    final fg = dark ? C.cream : C.textDark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => RoomScreen(roomId: r.roomId!, title: r.title ?? '', password: r.password)),
        ),
        child: Container(
          height: 54,
          padding: const EdgeInsetsDirectional.only(start: 8, end: 14),
          decoration: BoxDecoration(
            color: dark ? C.surface2 : C.card,
            borderRadius: BorderRadius.circular(27),
            border: Border.all(color: dark ? C.line : C.hairline),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.35 : 0.10), blurRadius: 16, offset: const Offset(0, 4))],
          ),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: C.mintGradient),
              child: const Icn(Ic.bars, size: 18, color: Colors.white, sw: 2.2),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(r.title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(13.5, w: FontWeight.w600, color: fg)),
            ),
            if (v != null && v.connected)
              GestureDetector(
                onTap: () => v.setMic(!v.micOn),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Icn(v.micOn ? Ic.mic : Ic.micOff, size: 21, color: v.micOn ? C.mintDeep : (dark ? C.muted : C.textSub)),
                ),
              ),
            GestureDetector(
              onTap: () => r.leave(),
              child: const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icn(Ic.power, size: 20, color: C.red)),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final Color pageBg = tab == _Tab.home
        ? C.lightBg
        : tab == _Tab.profile
            ? C.paper
            : C.ink;
    return Scaffold(
      backgroundColor: pageBg,
      body: Column(children: [
        Expanded(
          child: IndexedStack(index: tab, children: [
            HomeScreen(onOpenRanking: () => _select(_Tab.explore)),
            const ExploreScreen(),
            // لا تُبنى إلا عند فتحها: الشاشة تستطلع الخادم كل 4 ثوانٍ ولا نريد ذلك وهي مخفية
            tab == _Tab.games ? const GamesHubScreen() : const SizedBox.shrink(),
            const MessagesScreen(),
            const ProfileScreen(),
          ]),
        ),
        ListenableBuilder(listenable: ActiveRoom.i, builder: (_, __) => _miniBar()),
      ]),
      bottomNavigationBar: Container(
        height: 62 + bottomInset,
        padding: EdgeInsets.only(bottom: bottomInset),
        decoration: BoxDecoration(
          color: _dark ? C.surface : C.card,
          border: Border(top: BorderSide(color: _dark ? C.line : C.hairline)),
          boxShadow: _dark
              ? null
              : [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 14, offset: const Offset(0, -3))],
        ),
        child: Row(children: [
          _item(_Tab.home, Ic.home, 'الرئيسية'),
          _item(_Tab.explore, Ic.compass, 'استكشاف', fillable: false),
          _item(_Tab.games, Ic.star, 'الألعاب'),
          _item(_Tab.messages, Ic.chat, 'الرسائل', badge: unread),
          _item(_Tab.profile, Ic.user, 'أنا'),
        ]),
      ),
    );
  }
}

/// أيقونة التنقل: خطية عند الخمول، ومعبّأة (أو أسمك للبوصلة) عند التحديد.
class _NavIcon extends StatelessWidget {
  final String paths;
  final Color color;
  final bool filled;
  const _NavIcon({required this.paths, required this.color, required this.filled});

  @override
  Widget build(BuildContext context) {
    final hex = '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    var body = paths;
    if (filled) {
      body = body
          .replaceAll('<path ', '<path fill="$hex" ')
          .replaceAll('<circle ', '<circle fill="$hex" ')
          .replaceAll('<rect ', '<rect fill="$hex" ');
    }
    final sw = filled ? 1.9 : 1.7;
    final svg =
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="$sw" stroke-linecap="round" stroke-linejoin="round">$body</svg>';
    return SvgPicture.string(svg, width: 27, height: 27);
  }
}
