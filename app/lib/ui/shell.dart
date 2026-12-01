import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/catalog.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../room/active_room.dart';
import 'explore_screen.dart';
import 'home_screen.dart';
import 'messages_screen.dart';
import 'profile_screen.dart';
import 'room_screen.dart';
import 'widgets.dart';

/// الشريط السفلي: الرئيسية، استكشاف، الرسائل (بعدّاد غير المقروء)، أنا.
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

  Widget _item(int i, String icon, String label, {int badge = 0}) {
    final on = tab == i;
    final col = on ? C.amber : C.muted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () { setState(() => tab = i); if (i == 2) _unread(); },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
            decoration: BoxDecoration(
              color: on ? C.amber.withOpacity(.10) : Colors.transparent,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: on ? C.amber.withOpacity(.18) : Colors.transparent),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Stack(clipBehavior: Clip.none, children: [
                AnimatedScale(
                  scale: on ? 1.08 : 1,
                  duration: const Duration(milliseconds: 180),
                  child: Icn(icon, size: 22, color: col, sw: on ? 1.9 : 1.6),
                ),
                if (badge > 0)
                  Positioned(
                    top: -5, left: -8,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(9), border: Border.all(color: C.surface, width: 1.5)),
                      child: Text(badge > 9 ? '9+' : '$badge', textAlign: TextAlign.center, style: plex(9, w: FontWeight.w700, color: Colors.white)),
                    ),
                  ),
              ]),
              const SizedBox(height: 5),
              Text(label, style: plex(10, w: on ? FontWeight.w700 : FontWeight.w400, color: col)),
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
        decoration: const BoxDecoration(color: C.surface2, border: Border(top: BorderSide(color: C.line))),
        child: Row(children: [
          const Icn(Ic.headset, size: 20, color: C.amber),
          const SizedBox(width: 10),
          Expanded(child: Text(r.title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(13.5, w: FontWeight.w500))),
          if (v != null && v.connected)
            GestureDetector(
              onTap: () => v.setMic(!v.micOn),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Icn(v.micOn ? Ic.mic : Ic.micOff, size: 20, color: v.micOn ? C.cream : C.muted),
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
    return Scaffold(
      backgroundColor: tab == 3 ? C.paper : C.ink,
      body: Column(children: [
        Expanded(child: IndexedStack(index: tab, children: const [HomeScreen(), ExploreScreen(), MessagesScreen(), ProfileScreen()])),
        ListenableBuilder(listenable: ActiveRoom.i, builder: (_, __) => _miniBar()),
      ]),
      bottomNavigationBar: Container(
        height: 76 + MediaQuery.of(context).padding.bottom,
        padding: EdgeInsets.fromLTRB(8, 0, 8, MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(color: C.surface, border: Border(top: BorderSide(color: C.line))),
        child: Row(children: [
          _item(0, Ic.home, 'الرئيسية'),
          _item(1, Ic.search, 'استكشاف'),
          _item(2, Ic.chat, 'الرسائل', badge: unread),
          _item(3, Ic.user, 'أنا'),
        ]),
      ),
    );
  }
}
