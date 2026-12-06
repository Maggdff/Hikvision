import 'dart:async';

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

/// الشريط السفلي (5 أيقونات): الرئيسية، استكشاف، الألعاب، الرسائل (بشارة غير المقروء)، أنا.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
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

  Widget _item(int i, IconData on, IconData off, String label, {int badge = 0}) {
    final sel = tab == i;
    return Expanded(
      child: Semantics(
        label: label,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () { setState(() => tab = i); if (i == 3) _unread(); },
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Stack(clipBehavior: Clip.none, children: [
                AnimatedScale(
                  scale: sel ? 1.1 : 1,
                  duration: const Duration(milliseconds: 160),
                  child: Icon(sel ? on : off, size: 30, color: sel ? Y.ink : Y.muted),
                ),
                if (badge > 0)
                  PositionedDirectional(
                    top: -8, end: -10,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Y.pink, borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white, width: 1.5)),
                      child: Text(badge > 99 ? '99+' : '$badge', style: plex(10.5, w: FontWeight.w700, color: Colors.white, height: 1.1)),
                    ),
                  ),
              ]),
              const SizedBox(height: 5),
              // مؤشر التبويب النشط
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: sel ? 18 : 0,
                height: 3,
                decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(2)),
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
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(roomId: r.roomId!, title: r.title ?? '', password: r.password))),
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(color: Y.card, border: Border(top: BorderSide(color: Y.line))),
        child: Row(children: [
          const Icn(Ic.headset, size: 20, color: Y.mintDark),
          const SizedBox(width: 10),
          Expanded(child: Text(r.title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(13.5, w: FontWeight.w500, color: Y.ink))),
          if (v != null && v.connected)
            GestureDetector(
              onTap: () => v.setMic(!v.micOn),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Icn(v.micOn ? Ic.mic : Ic.micOff, size: 20, color: v.micOn ? Y.ink : Y.muted),
              ),
            ),
          GestureDetector(
            onTap: () => r.leave(),
            child: const Padding(padding: EdgeInsets.only(right: 6, left: 6), child: Icn(Ic.power, size: 19, color: C.red)),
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
        Expanded(child: IndexedStack(index: tab, children: const [HomeScreen(), ExploreScreen(), GamesHubScreen(embedded: true), MessagesScreen(), ProfileScreen()])),
        ListenableBuilder(listenable: ActiveRoom.i, builder: (_, __) => _miniBar()),
      ]),
      bottomNavigationBar: Container(
        height: 64 + bottom,
        padding: EdgeInsets.fromLTRB(6, 0, 6, bottom),
        decoration: const BoxDecoration(color: Y.card, border: Border(top: BorderSide(color: Y.line))),
        child: Row(children: [
          _item(0, Icons.home_rounded, Icons.home_outlined, 'الرئيسية'),
          _item(1, Icons.explore_rounded, Icons.explore_outlined, 'استكشاف'),
          _item(2, Icons.sports_esports_rounded, Icons.sports_esports_outlined, 'الألعاب'),
          _item(3, Icons.chat_bubble_rounded, Icons.chat_bubble_outline_rounded, 'الرسائل', badge: unread),
          _item(4, Icons.person_rounded, Icons.person_outline_rounded, 'أنا'),
        ]),
      ),
    );
  }
}
