import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/catalog.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import '../room/active_room.dart';
import '../room/music.dart';
import '../room/voice.dart';
import '../core/assets.dart';
import 'gift_sheet.dart';
import 'game_screen.dart';
import 'user_sheet.dart';
import 'widgets.dart';

class RoomScreen extends StatefulWidget {
  final String roomId;
  final String title;
  final String? password;
  const RoomScreen({super.key, required this.roomId, required this.title, this.password});
  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  late VoiceSession voice;
  late RoomMusicPlayer music;
  bool resumed = false, keep = false;
  final me = FirebaseAuth.instance.currentUser!.uid;
  RoomState? state;
  String? error;
  bool joining = true, following = false;
  final List<ChatMessage> messages = [];
  int lastMsgId = 0;
  Timer? stateTimer, msgTimer, clock;
  final input = TextEditingController();
  final scroll = ScrollController();
  Gift? effect;
  String? effectBy;

  @override
  void initState() {
    super.initState();
    final held = ActiveRoom.i.take(widget.roomId);
    if (held != null) {
      voice = held.voice;
      music = held.music;
      resumed = true;
    } else {
      if (ActiveRoom.i.active) ActiveRoom.i.leave();
      voice = VoiceSession();
      music = RoomMusicPlayer();
    }
    voice.addListener(_onVoice);
    _join();
  }

  void _onVoice() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    stateTimer?.cancel();
    msgTimer?.cancel();
    clock?.cancel();
    voice.removeListener(_onVoice);
    if (keep && state != null) {
      // «احتفظ»: تنتقل الجلسة إلى الغرفة المصغّرة ولا يُقطع الصوت ولا الموسيقى
      ActiveRoom.i.adopt(id: widget.roomId, roomTitle: widget.title, pass: widget.password, v: voice, m: music);
    } else {
      music.dispose();
      voice.disconnect();
      voice.dispose();
    }
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    setState(() { joining = true; error = null; });
    try {
      final j = JoinInfo.fromJson(await Api.i.post('/rooms/${widget.roomId}/join', body: {
        if (widget.password != null) 'password': widget.password,
      }) as Map);
      await _refreshState();
      if (!mounted) return;
      setState(() => joining = false);
      if (!resumed) voice.connect(j.url, j.token, canPublish: j.role != 'listener');
      stateTimer = Timer.periodic(const Duration(seconds: 4), (_) => _refreshState());
      msgTimer = Timer.periodic(const Duration(seconds: 2), (_) => _pollMessages());
      clock = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
      _pollMessages();
      _loadFollow();
    } on ApiException catch (e) {
      if (mounted) setState(() { error = e.message; joining = false; });
    }
  }

  Future<void> _refreshState() async {
    try {
      final s = RoomState.fromJson(await Api.i.get('/rooms/${widget.roomId}') as Map);
      for (final seat in s.seats) {
        Profiles.get(seat.uid).then((_) => mounted ? setState(() {}) : null);
        if (seat.frame != null) Catalog.refreshIfMissing(frameId: seat.frame);
      }
      Profiles.get(s.ownerUid).then((_) => mounted ? setState(() {}) : null);
      if (mounted) setState(() => state = s);
      music.apply(s.music, s.receivedAt);
    } on ApiException catch (e) {
      if (e.status == 404 || e.status == 403) {
        if (mounted) {
          toast(context, 'أُغلقت الغرفة');
          Navigator.pop(context);
        }
      }
    }
  }

  Future<void> _loadFollow() async {
    final s = state;
    if (s == null || s.ownerUid == me) return;
    try {
      final r = await Api.i.get('/users/${s.ownerUid}/social') as Map;
      if (mounted) setState(() => following = (r['iFollow'] ?? false) as bool);
    } catch (_) {}
  }

  Future<void> _toggleFollow() async {
    final s = state;
    if (s == null) return;
    try {
      if (following) {
        await Api.i.delete('/follows/${s.ownerUid}');
      } else {
        await Api.i.put('/follows/${s.ownerUid}');
      }
      if (mounted) setState(() => following = !following);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _pollMessages() async {
    try {
      final r = await Api.i.get('/rooms/${widget.roomId}/messages?after=$lastMsgId') as Map;
      final fresh = (r['messages'] as List).map((e) => ChatMessage.fromJson(e as Map)).toList();
      if (fresh.isEmpty || !mounted) return;
      final firstLoad = lastMsgId == 0;
      for (final m in fresh) {
        Profiles.get(m.uid);
        if (m.id > lastMsgId) lastMsgId = m.id;
        if (m.kind == 'gift' && !firstLoad) {
          final gid = m.meta?['giftId'] as String?;
          if (gid != null && m.uid != me) {
            await Catalog.refreshIfMissing(giftId: gid);
            _playEffect(Gift.fromJson({'id': gid, 'nameAr': m.meta?['nameAr'] ?? '', 'tier': _tierOf((m.meta?['priceCoins'] ?? 0) as int), 'priceCoins': m.meta?['priceCoins'] ?? 0}), m.uid);
          }
        }
      }
      setState(() => messages.addAll(fresh));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });
    } catch (_) {}
  }

  String _tierOf(int price) => price >= 1000 ? 'large' : price >= 200 ? 'medium' : 'small';

  void _playEffect(Gift g, String by) {
    if (effect != null) return;
    setState(() { effect = g; effectBy = by; });
  }

  Future<void> _sendText() async {
    final t = input.text.trim();
    if (t.isEmpty) return;
    input.clear();
    try {
      await Api.i.post('/rooms/${widget.roomId}/messages', body: {'body': t});
      _pollMessages();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _seatTap(int i) async {
    final s = state;
    if (s == null) return;
    final occupant = s.seatAt(i);
    if (occupant == null) {
      if (s.mySeat != null) return;
      try {
        await Api.i.post('/rooms/${widget.roomId}/seat-requests');
        if (mounted) toast(context, 'أُرسل طلب الصعود، بانتظار موافقة المضيف');
      } on ApiException catch (e) {
        if (mounted) toast(context, e.message);
      }
    } else if (occupant.uid == me) {
      await voice.setMic(!voice.micOn);
    } else {
      await showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withOpacity(.45),
        isScrollControlled: true,
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: UserSheet(roomId: widget.roomId, myRole: s.myRole, seat: occupant),
        ),
      );
      _refreshState();
    }
  }

  void _openGifts() {
    final s = state;
    if (s == null) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.45),
      isScrollControlled: true,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: GiftSheet(
          roomId: widget.roomId,
          myUid: me,
          seats: s.seats,
          onSent: (g) {
            _playEffect(g, me);
            _pollMessages();
          },
        ),
      ),
    );
  }

  void _openMenu() {
    final s = state;
    if (s == null) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: _MenuSheet(
          roomId: widget.roomId, state: s, musicMuted: music.muted,
          onChanged: () { _refreshState(); },
          onClosed: () { Navigator.pop(ctx); Navigator.pop(context); },
          onMusic: () { Navigator.pop(ctx); _openMusic(); },
          onTheme: () { Navigator.pop(ctx); _openThemes(); },
          onMuteMusic: () async { await music.setMuted(!music.muted); if (ctx.mounted) Navigator.pop(ctx); },
        ),
      ),
    );
  }

  Future<void> _openMusic() async {
    final s = state;
    if (s == null) return;
    await Catalog.load();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: _MusicSheet(roomId: widget.roomId, current: s.music),
      ),
    );
    _refreshState();
  }

  Future<void> _openThemes() async {
    final s = state;
    if (s == null) return;
    await Catalog.load();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: _ThemeSheet(roomId: widget.roomId, current: s.themeId),
      ),
    );
    _refreshState();
  }

  String _elapsed() {
    final c = state?.createdAt;
    if (c == null) return '00:00:00';
    final d = DateTime.now().toUtc().difference(c.toUtc());
    final t = d.isNegative ? Duration.zero : d;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.inHours)}:${two(t.inMinutes % 60)}:${two(t.inSeconds % 60)}';
  }

  Widget _chipBox(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9),
        height: 28,
        decoration: BoxDecoration(border: Border.all(color: C.line), borderRadius: BorderRadius.circular(8)),
        child: Center(child: child),
      );

  @override
  Widget build(BuildContext context) {
    final s = state;
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) { if (!didPop) _exit(); },
      child: Scaffold(
      backgroundColor: C.ink,
      body: Stack(children: [
        if (s?.themeId != null) Positioned.fill(child: _ThemeBackdrop(themeId: s!.themeId!)),
        SafeArea(
        child: joining
            ? const Loading()
            : error != null
                ? Stack(children: [
                    ErrorBox(message: error!, onRetry: _join),
                    Positioned(top: 14, right: 14, child: _exitBtn()),
                  ])
                : s == null
                    ? const Loading()
                    : Stack(children: [_content(s), if (effect != null) Positioned.fill(child: GiftEffect(gift: effect!, onDone: () => setState(() => effect = null)))]),
        ),
      ]),
    ),
    );
  }

  /// «احتفظ» = غرفة مصغّرة تبقى تعمل، «خروج» = مغادرة كاملة.
  Future<void> _exit() async {
    if (state == null || !voice.connected) {
      Navigator.pop(context);
      return;
    }
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: C.surface,
          title: Text('مغادرة الغرفة', style: kufi(17)),
          content: Text('هل تريد إبقاء الغرفة مصغّرة لتسمعها أثناء تصفح التطبيق؟', style: plex(14)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'leave'), child: Text('خروج', style: plex(14, color: C.muted))),
            TextButton(onPressed: () => Navigator.pop(ctx, 'keep'), child: Text('احتفظ', style: plex(14, w: FontWeight.w600, color: C.amber))),
          ],
        ),
      ),
    );
    if (r == null || !mounted) return;
    keep = r == 'keep';
    Navigator.pop(context);
  }

  Widget _exitBtn() => GestureDetector(
        onTap: _exit,
        child: Container(
          width: 40, height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
          child: const Icn(Ic.power, size: 19, color: C.cream),
        ),
      );

  Widget _content(RoomState s) {
    final speaking = voice.speaking;
    final muted = voice.muted;
    final host = s.seatAt(0);
    final hostName = Profiles.peek(s.ownerUid)?.name ?? '';
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
        child: Row(children: [
          _exitBtn(),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: kufi(15)),
              const SizedBox(height: 1),
              Row(children: [
                Text('ID ${s.id.replaceAll('-', '').substring(0, 6).toUpperCase()}', style: plex(11, color: C.muted)),
                const SizedBox(width: 10),
                const Icn(Ic.user, size: 12, color: C.muted),
                const SizedBox(width: 4),
                Text('${s.seats.length}', style: plex(11, color: C.muted)),
              ]),
            ]),
          ),
          if (s.ownerUid != me)
            GestureDetector(
              onTap: _toggleFollow,
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: following ? C.surface2 : C.amber, borderRadius: BorderRadius.circular(17)),
                child: Text(following ? 'تمت المتابعة' : 'متابعة', style: plex(12.5, w: FontWeight.w600, color: following ? C.muted : C.onAmber)),
              ),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        child: Row(children: [
          _chipBox(Row(children: [const Icn(Ic.clock, size: 13, color: C.muted), const SizedBox(width: 5), Text(_elapsed(), style: plex(11.5, color: C.muted))])),
          const SizedBox(width: 8),
          _chipBox(Row(children: [Text(compactNumber(s.giftTotal), style: plex(11.5, color: C.muted)), const SizedBox(width: 5), const DiamondIcon(12, color: C.cream, opacity: .9)])),
        ]),
      ),
      const SizedBox(height: 18),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF343027), C.surface]),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: C.amber.withOpacity(.22)),
            boxShadow: [BoxShadow(color: C.amber.withOpacity(.06), blurRadius: 22, spreadRadius: 1)],
          ),
          child: Row(children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: C.amber.withOpacity(.13), shape: BoxShape.circle),
              child: const Icon(Icons.workspace_premium_rounded, color: C.amber, size: 17),
            ),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('مضيف الغرفة', style: plex(10, color: C.muted)),
              const SizedBox(height: 3),
              Text(hostName.isEmpty ? 'المضيف' : hostName, maxLines: 1, overflow: TextOverflow.ellipsis, style: kufi(13)),
              const SizedBox(height: 6),
              Align(alignment: AlignmentDirectional.centerStart, child: _points(host?.points ?? 0, 10, 9, 17)),
            ])),
            const SizedBox(width: 10),
            Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
              Avatar(name: hostName, key2: s.ownerUid, size: 68, ring: speaking.contains(s.ownerUid), frame: s.ownerFrame),
              const Positioned(top: -9, child: Icn(Ic.crown, size: 19, color: C.amber, sw: 1.8)),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 18),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 14,
          childAspectRatio: 82 / 120,
          children: [for (var i = 1; i < s.maxSeats; i++) _seat(s, i, speaking, muted)],
        ),
      ),
      Expanded(
        child: ListView.separated(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          itemCount: messages.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _msg(messages[i]),
        ),
      ),
      _bottomBar(s),
    ]);
  }

  Widget _points(int v, double fs, double coin, double lh) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        height: lh,
        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          CoinIcon(coin),
          const SizedBox(width: 4),
          Text(groupedNumber(v), style: plex(fs, color: C.muted)),
        ]),
      );

  Widget _seat(RoomState s, int i, Set<String> speaking, Set<String> muted) {
    final seat = s.seatAt(i);
    final occupied = seat != null;
    final isSpeaking = seat != null && speaking.contains(seat.uid);
    final isMuted = seat != null && (muted.contains(seat.uid) || (seat.uid == me && !voice.micOn));
    final name = seat == null ? 'مقعد ${i + 1}' : (Profiles.peek(seat.uid)?.name ?? 'مستخدم');
    final roleLabel = seat == null ? null : (seat.role == 'moderator' ? 'مشرف' : (seat.role == 'owner' || seat.role == 'host') ? 'مضيف' : null);

    return Semantics(
      button: true,
      label: occupied ? '$name، ${isMuted ? 'الميكروفون مكتوم' : 'على المقعد'}' : 'مقعد فارغ ${i + 1}',
      child: InkWell(
        onTap: () => _seatTap(i),
        borderRadius: BorderRadius.circular(19),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(4, 9, 4, 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: occupied
                  ? [C.surface2.withOpacity(.98), C.surface.withOpacity(.94)]
                  : [C.surface.withOpacity(.72), C.ink.withOpacity(.55)],
            ),
            borderRadius: BorderRadius.circular(19),
            border: Border.all(
              color: isSpeaking ? C.amber : (occupied ? C.line : C.cream.withOpacity(.12)),
              width: isSpeaking ? 1.7 : 1,
            ),
            boxShadow: isSpeaking
                ? [BoxShadow(color: C.amber.withOpacity(.22), blurRadius: 15, spreadRadius: 1)]
                : const [],
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(
              width: 58,
              height: 58,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                if (isSpeaking)
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: C.amber.withOpacity(.7), width: 1.4),
                      boxShadow: [BoxShadow(color: C.amber.withOpacity(.18), blurRadius: 12)],
                    ),
                  ),
                if (seat != null)
                  Avatar(
                    name: name,
                    key2: seat.uid,
                    size: 52,
                    ring: isSpeaking,
                    frame: seat.frame,
                  )
                else
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: C.ink.withOpacity(.48),
                      border: Border.all(color: C.cream.withOpacity(.2), width: 1.2),
                    ),
                    child: const Icon(Icons.add_rounded, color: C.muted, size: 25),
                  ),
                if (seat != null)
                  Positioned(
                    bottom: -1,
                    right: -1,
                    child: Container(
                      width: 19,
                      height: 19,
                      decoration: BoxDecoration(
                        color: isMuted ? C.red : (isSpeaking ? const Color(0xFF45B979) : C.surface2),
                        shape: BoxShape.circle,
                        border: Border.all(color: C.surface, width: 2),
                      ),
                      child: Icon(
                        isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                        size: 10,
                        color: Colors.white,
                      ),
                    ),
                  ),
                if (!occupied)
                  Positioned(
                    top: -2,
                    left: -1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(8)),
                      child: Text('${i + 1}', style: plex(9, w: FontWeight.w700, color: C.onAmber)),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 7),
            SizedBox(
              width: double.infinity,
              child: Text(
                name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: plex(10.5, w: occupied ? FontWeight.w600 : FontWeight.w400, color: occupied ? C.cream : C.muted),
              ),
            ),
            const SizedBox(height: 4),
            if (seat != null)
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (roleLabel != null) ...[
                  Icon((seat.role == 'owner' || seat.role == 'host') ? Icons.workspace_premium_rounded : Icons.shield_rounded, size: 10, color: C.amber),
                  const SizedBox(width: 3),
                  Text(roleLabel, style: plex(9, color: C.amber)),
                ] else ...[
                  const CoinIcon(9),
                  const SizedBox(width: 3),
                  Text(compactNumber(seat.points), style: plex(9.5, color: C.muted)),
                ],
              ])
            else
              Text('اطلب الصعود', style: plex(9, color: C.muted)),
          ]),
        ),
      ),
    );
  }

  Widget _msg(ChatMessage m) {
    final name = Profiles.peek(m.uid)?.name ?? '';
    if (m.kind == 'gift') {
      final nm = m.meta?['nameAr'] ?? '';
      return Center(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icn(Ic.gift, size: 14, color: C.amber),
          const SizedBox(width: 7),
          Text('$name أرسل $nm', style: plex(11.5, color: C.muted)),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(name, style: plex(11, color: C.muted)),
      const SizedBox(height: 3),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: C.surface,
          border: Border.all(color: C.line),
          borderRadius: const BorderRadiusDirectional.only(
            topStart: Radius.circular(4), topEnd: Radius.circular(14), bottomStart: Radius.circular(14), bottomEnd: Radius.circular(14)),
        ),
        child: Text(m.body, style: plex(13)),
      ),
    ]);
  }

  Widget _bottomBar(RoomState s) => Container(
        height: 82,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: C.surface.withOpacity(.98),
          border: const Border(top: BorderSide(color: C.line)),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(.12), blurRadius: 18, offset: const Offset(0, -5))],
        ),
        child: Row(children: [
          _roomTool(
            icon: Ic.grid,
            label: 'المزيد',
            onTap: _openMenu,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 46,
              padding: const EdgeInsetsDirectional.only(start: 15, end: 5),
              decoration: BoxDecoration(
                color: C.surface2,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: C.line),
              ),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    onSubmitted: (_) => _sendText(),
                    maxLength: 300,
                    style: plex(13),
                    cursorColor: C.amber,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      counterText: '',
                      hintText: 'اكتب رسالة…',
                      hintStyle: plex(13, color: C.muted),
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إرسال الرسالة',
                  visualDensity: VisualDensity.compact,
                  onPressed: _sendText,
                  icon: const Icon(Icons.send_rounded, size: 19, color: C.amber),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          _roomTool(
            icon: s.mySeat != null && voice.micOn ? Ic.mic : Ic.micOff,
            label: s.mySeat == null ? 'اطلب مقعد' : (voice.micOn ? 'الميكروفون' : 'مكتوم'),
            active: s.mySeat != null && voice.micOn,
            onTap: voice.connected ? () {
              if (s.mySeat != null) {
                voice.setMic(!voice.micOn);
              } else {
                var requested = false;
                for (var i = 1; i < s.maxSeats; i++) {
                  if (s.seatAt(i) == null) {
                    _seatTap(i);
                    requested = true;
                    break;
                  }
                }
                if (!requested) toast(context, 'لا توجد مقاعد فارغة');
              }
            } : null,
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _openGifts,
            child: Container(
              width: 48, height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFFD27A), C.amber], begin: Alignment.topLeft, end: Alignment.bottomRight),
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: C.amber.withOpacity(.22), blurRadius: 12, offset: const Offset(0, 4))],
              ),
              child: const Icn(Ic.gift, size: 23, color: C.onAmber, sw: 1.9),
            ),
          ),
        ]),
      );

  Widget _roomTool({required String icon, required String label, required VoidCallback? onTap, bool active = false}) =>
      Semantics(
        button: true,
        label: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 46,
            height: 48,
            decoration: BoxDecoration(
              color: active ? C.amber.withOpacity(.13) : C.surface2,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: active ? C.amber.withOpacity(.35) : C.line),
            ),
            child: Center(child: Icn(icon, size: 21, color: active ? C.amber : C.cream, sw: 1.7)),
          ),
        ),
      );
}

class _MenuSheet extends StatefulWidget {
  final String roomId;
  final RoomState state;
  final VoidCallback onChanged, onClosed, onMusic, onTheme, onMuteMusic;
  final bool musicMuted;
  const _MenuSheet({
    required this.roomId, required this.state, required this.onChanged, required this.onClosed,
    required this.onMusic, required this.onTheme, required this.onMuteMusic, required this.musicMuted,
  });
  @override
  State<_MenuSheet> createState() => _MenuSheetState();
}

class _MenuSheetState extends State<_MenuSheet> {
  final me = FirebaseAuth.instance.currentUser!.uid;
  List<Map>? requests;

  bool get isHost => widget.state.ownerUid == me;

  @override
  void initState() {
    super.initState();
    if (isHost) _loadReq();
  }

  Future<void> _loadReq() async {
    try {
      final r = await Api.i.get('/rooms/${widget.roomId}/seat-requests') as Map;
      final list = (r['requests'] as List).cast<Map>();
      for (final q in list) {
        Profiles.get(q['uid'] as String).then((_) => mounted ? setState(() {}) : null);
      }
      if (mounted) setState(() => requests = list);
    } catch (_) {}
  }

  Future<void> _decide(Map q, bool ok) async {
    try {
      await Api.i.post('/rooms/${widget.roomId}/seat-requests/${q['id']}/${ok ? 'approve' : 'reject'}');
      widget.onChanged();
      _loadReq();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  bool get isStaff => widget.state.myRole == 'owner' || widget.state.myRole == 'moderator';

  Future<void> _clearChat() async {
    try {
      await Api.i.delete('/rooms/${widget.roomId}/messages');
      widget.onChanged();
      if (mounted) {
        toast(context, 'تم مسح الدردشة');
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _lockDialog() async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: C.surface,
          title: Text('كلمة سر الغرفة', style: kufi(17)),
          content: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            maxLength: 6,
            obscureText: true,
            style: plex(14),
            decoration: InputDecoration(hintText: '6 أرقام', hintStyle: plex(14, color: C.muted), counterText: ''),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'remove'), child: Text('إزالة القفل', style: plex(14, color: C.muted))),
            TextButton(onPressed: () => Navigator.pop(ctx, 'set'), child: Text('حفظ', style: plex(14, w: FontWeight.w600, color: C.amber))),
          ],
        ),
      ),
    );
    if (r == null) return;
    final pass = c.text.trim();
    if (r == 'set' && !RegExp(r'^[0-9]{6}$').hasMatch(pass)) {
      if (mounted) toast(context, 'كلمة السر 6 أرقام بالضبط');
      return;
    }
    try {
      await Api.i.put('/rooms/${widget.roomId}/password', body: {'password': r == 'set' ? pass : null});
      if (mounted) {
        toast(context, r == 'set' ? 'تم قفل الغرفة' : 'تم فتح الغرفة');
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Widget _row(String label, VoidCallback onTap, {Color color = C.cream}) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Align(alignment: AlignmentDirectional.centerStart, child: Text(label, style: plex(14.5, w: FontWeight.w500, color: color)))),
      );

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: C.cream.withOpacity(.18), borderRadius: BorderRadius.circular(2))),
          if (isHost && (requests?.isNotEmpty ?? false)) ...[
            Align(alignment: AlignmentDirectional.centerStart, child: Text('طلبات الصعود', style: kufi(14))),
            for (final q in requests!)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(child: Text(Profiles.peek(q['uid'] as String)?.name ?? '', style: plex(13.5))),
                  GestureDetector(onTap: () => _decide(q, false), child: Text('رفض', style: plex(13, color: C.muted))),
                  const SizedBox(width: 18),
                  GestureDetector(onTap: () => _decide(q, true), child: Text('قبول', style: plex(13, w: FontWeight.w600, color: C.amber))),
                ]),
              ),
            const Divider(color: C.line),
          ],
          if (widget.state.mySeat != null && !isHost)
            _row('النزول من المقعد', () async {
              try {
                await Api.i.post('/rooms/${widget.roomId}/seat/leave');
                widget.onChanged();
                if (mounted) Navigator.pop(context);
              } on ApiException catch (e) {
                if (mounted) toast(context, e.message);
              }
            }),
          _row('الألعاب', () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(roomId: widget.roomId))); }),
          if (isStaff) _row('الموسيقى', widget.onMusic),
          if (isHost) _row('سمة الغرفة', widget.onTheme),
          if (widget.state.music != null) _row(widget.musicMuted ? 'تشغيل الموسيقى عندي' : 'كتم الموسيقى عندي', widget.onMuteMusic),
          if (isStaff) _row('مسح الدردشة', _clearChat),
          if (isHost) _row('كلمة سر الغرفة', _lockDialog),
          if (isHost)
            _row('إغلاق الغرفة', () async {
              try {
                await Api.i.post('/rooms/${widget.roomId}/close');
                widget.onClosed();
              } on ApiException catch (e) {
                if (mounted) toast(context, e.message);
              }
            }, color: C.red),
          _row('مغادرة الغرفة', widget.onClosed),
        ]),
      ),
    );
  }
}


/// خلفية سمة الغرفة: صورة من مستودع الأصول مع تعتيم للحفاظ على وضوح النص.
class _ThemeBackdrop extends StatelessWidget {
  final String themeId;
  const _ThemeBackdrop({required this.themeId});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Catalog.rev,
      builder: (_, __, ___) {
        final url = Catalog.themeImage(themeId);
        if (url == null) return const SizedBox.shrink();
        return FutureBuilder<Uint8List>(
          future: RemoteAssets.bytes(url),
          builder: (_, snap) {
            if (!snap.hasData) return const SizedBox.shrink();
            return Stack(fit: StackFit.expand, children: [
              Image.memory(snap.data!, fit: BoxFit.cover, gaplessPlayback: true),
              Container(color: C.ink.withOpacity(.55)),
            ]);
          },
        );
      },
    );
  }
}

class _MusicSheet extends StatefulWidget {
  final String roomId;
  final RoomMusic? current;
  const _MusicSheet({required this.roomId, required this.current});
  @override
  State<_MusicSheet> createState() => _MusicSheetState();
}

class _RoomTrack {
  final String id, title;
  _RoomTrack(Map j)
      : id = j['id'] as String,
        title = j['title'] as String;
}

class _MusicSheetState extends State<_MusicSheet> {
  late RoomMusic? cur = widget.current;
  List<_RoomTrack> mine = [];
  bool busy = false, uploading = false;

  @override
  void initState() {
    super.initState();
    _loadMine();
  }

  Future<void> _loadMine() async {
    try {
      final r = await Api.i.get('/rooms/${widget.roomId}/tracks') as Map;
      if (mounted) setState(() => mine = (r['tracks'] as List).map((e) => _RoomTrack(e as Map)).toList());
    } catch (_) {}
  }

  Future<void> _do(String action, {String? track, String? roomTrack}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await Api.i.post('/rooms/${widget.roomId}/music', body: {
        'action': action,
        if (track != null) 'trackId': track,
        if (roomTrack != null) 'roomTrackId': roomTrack,
      });
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) {
        toast(context, e.message);
        setState(() => busy = false);
      }
    }
  }

  static String _mime(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.mp3')) return 'audio/mpeg';
    if (n.endsWith('.m4a') || n.endsWith('.mp4')) return 'audio/mp4';
    if (n.endsWith('.aac')) return 'audio/aac';
    if (n.endsWith('.ogg') || n.endsWith('.oga')) return 'audio/ogg';
    if (n.endsWith('.wav')) return 'audio/wav';
    return 'application/octet-stream'; // الخادم يتحقق من نوع الملف الفعلي
  }

  /// اختيار ملف صوتي من الجهاز ورفعه إلى الغرفة ثم تشغيله للجميع.
  Future<void> _pickAndUpload() async {
    if (uploading || busy) return;
    final r = await FilePicker.platform.pickFiles(type: FileType.audio);
    final f = r?.files.single;
    final path = f?.path;
    if (f == null || path == null) return;
    if (f.size > 20 * 1000 * 1000) {
      if (mounted) toast(context, 'الملف أكبر من 20MB');
      return;
    }
    setState(() => uploading = true);
    try {
      final bytes = await File(path).readAsBytes();
      final dot = f.name.lastIndexOf('.');
      final title = (dot > 0 ? f.name.substring(0, dot) : f.name).trim();
      final res = await Api.i.postBytes(
        '/rooms/${widget.roomId}/tracks?title=${Uri.encodeQueryComponent(title.isEmpty ? 'مقطع' : title)}',
        bytes,
        contentType: _mime(f.name),
        timeout: const Duration(minutes: 3),
      ) as Map;
      if (!mounted) return;
      setState(() => uploading = false);
      await _do('play', roomTrack: res['id'] as String);
    } on ApiException catch (e) {
      if (mounted) {
        toast(context, e.message);
        setState(() => uploading = false);
      }
    } catch (_) {
      if (mounted) {
        toast(context, 'تعذّر رفع الملف');
        setState(() => uploading = false);
      }
    }
  }

  Future<void> _delete(_RoomTrack t) async {
    try {
      await Api.i.delete('/rooms/${widget.roomId}/tracks/${t.id}');
      if (!mounted) return;
      setState(() => mine.removeWhere((x) => x.id == t.id));
      if (cur?.trackId == t.id) setState(() => cur = null);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Widget _row(String title, bool on, VoidCallback onTap, {VoidCallback? onDelete}) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(14.5, w: FontWeight.w500, color: on ? C.amber : C.cream))),
            if (on) Text('الآن', style: plex(11.5, color: C.amber)),
            if (onDelete != null)
              GestureDetector(
                onTap: onDelete,
                child: const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Icon(Icons.close, size: 18, color: C.muted)),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final library = Catalog.tracks.entries.toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('موسيقى الغرفة', style: kufi(17)),
          const SizedBox(height: 4),
          Text('يسمعها كل من في الغرفة معاً', style: plex(12, color: C.muted)),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _pickAndUpload,
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(14)),
              child: uploading
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: C.onAmber)),
                      const SizedBox(width: 10),
                      Text('جارٍ الرفع...', style: plex(14, w: FontWeight.w600, color: C.onAmber)),
                    ])
                  : Text('اختر ملفاً صوتياً من جهازك', style: plex(14, w: FontWeight.w600, color: C.onAmber)),
            ),
          ),
          if (cur != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => _do(cur!.playing ? 'pause' : 'resume'),
                child: Container(height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12)),
                    child: Text(cur!.playing ? 'إيقاف مؤقت' : 'استئناف', style: plex(14, w: FontWeight.w600))),
              )),
              const SizedBox(width: 10),
              Expanded(child: GestureDetector(
                onTap: () => _do('stop'),
                child: Container(height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12)),
                    child: Text('إيقاف', style: plex(14, w: FontWeight.w500, color: C.red))),
              )),
            ]),
          ],
          const SizedBox(height: 8),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              if (mine.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('مقاطعك في هذه الغرفة', style: plex(12, color: C.muted))),
              for (final t in mine) _row(t.title, cur?.trackId == t.id, () => _do('play', roomTrack: t.id), onDelete: () => _delete(t)),
              if (library.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('مكتبة التطبيق', style: plex(12, color: C.muted))),
              for (final t in library) _row(t.value, cur?.trackId == t.key, () => _do('play', track: t.key)),
              if (mine.isEmpty && library.isEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Text('لم ترفع مقاطع بعد', style: plex(13, color: C.muted))),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ThemeSheet extends StatelessWidget {
  final String roomId;
  final String? current;
  const _ThemeSheet({required this.roomId, required this.current});

  Future<void> _set(BuildContext context, String? id) async {
    try {
      await Api.i.put('/rooms/$roomId/theme', body: {'themeId': id});
      if (context.mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = Catalog.themes.entries.toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('سمة الغرفة', style: kufi(17)),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _set(context, null),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 13), child: Text('بدون سمة', style: plex(14.5, w: FontWeight.w500, color: current == null ? C.amber : C.cream))),
              ),
              for (final t in items)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _set(context, t.key),
                  child: Padding(padding: const EdgeInsets.symmetric(vertical: 13), child: Text(t.value, style: plex(14.5, w: FontWeight.w500, color: current == t.key ? C.amber : C.cream))),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
