import 'dart:async';
import 'dart:math' as math;
import 'dart:collection';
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
import '../core/vip_styles.dart';
import 'animated_emoji.dart';
import 'vip_badge.dart';
import 'vip_effects.dart';
import 'vip_skins.dart';
import 'gift_banner.dart';
import 'games_hub_screen.dart';
import 'messages_screen.dart';
import 'room_notice_banner.dart';
import 'svga.dart';
import 'pk_bar.dart';
import 'room_info_sheet.dart';
import 'room_contrib_sheet.dart';
import '../core/sfx.dart';
import 'events_badge.dart';
import 'gift_sheet.dart';
import 'game_screen.dart';
import 'room_backgrounds.dart';
import 'user_sheet.dart';
import 'feature_window.dart';
import 'gift_fade.dart';
import 'widgets.dart';

class RoomScreen extends StatefulWidget {
  final String roomId;
  final String title;
  final String? password;
  const RoomScreen({super.key, required this.roomId, required this.title, this.password});
  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> with WidgetsBindingObserver {
  late VoiceSession voice;
  late RoomMusicPlayer music;
  bool resumed = false, keep = false;
  final me = FirebaseAuth.instance.currentUser!.uid;
  RoomState? state;
  String? error;
  bool joining = true, following = false;
  final Map<(String, String), StoreEffect> _storeEffects = {};

  final List<ChatMessage> messages = [];
  int lastMsgId = 0;
  int? myEntryMessageId;
  bool loadedHistory = false;
  Timer? stateTimer, msgTimer, clock, beatTimer;
  final input = TextEditingController();
  final scroll = ScrollController();
  Gift? effect;
  final pendingEffects = Queue<Gift>();
  int effectSequence = 0;
  final _noticeQueue = <RoomNotice>[];
  final _seenNotices = <String>{};
  RoomNotice? _activeNotice;
  Timer? _noticeTimer;
  bool _confirmingNotice = false, _movingNotice = false, _leftForNotice = false;
  bool pollingMessages = false;
  final _arrivalQueue=<ChatMessage>[];
  Timer? _arrivalTimer;
  ChatMessage? _arrival;

  void _nextArrival(){
    if(!mounted || _arrival!=null || _arrivalQueue.isEmpty)return;
    final m=_arrivalQueue.removeAt(0);
    setState(()=>_arrival=m);
    Profiles.get(m.uid).then((_){ if(mounted && _arrival==m)setState((){}); });
    _arrivalTimer=Timer(const Duration(milliseconds:3600),(){
      if(!mounted)return;
      setState(()=>_arrival=null);
      _nextArrival();
    });
  }

  Widget _ribbon(ChatMessage m){
    final vip=VipStyle.fromJson({'level':m.meta!['bannerLevel'],'perks':['entry_effects'],
      'media':{'entry_effects':m.meta?['bannerUrl']}});
    return IgnorePointer(child:TweenAnimationBuilder<double>(key:ValueKey(m.id),
        duration:const Duration(milliseconds:3600),tween:Tween(begin:0,end:1),
        builder:(_,t,child)=>FractionalTranslation(translation:Offset(t<.15?math.pow(1-t/.15,3).toDouble():t>.84?-math.pow((t-.84)/.16,3).toDouble():0,0),child:child),
        child:VipArrival(vip,m.uid,Profiles.peek(m.uid)?.name??'')));
  }

  final carQueue = <({int id, String url})>[];
  ({int id, String url})? carNow;
  final List<GiftBannerData> bannerQueue = [];
  final bannerSlots = List<GiftBannerData?>.filled(2, null);
  final Map<String, String> emojiBy = {};

  @override
  void initState() {
    super.initState();
    _refreshWindows();
    _loadMyLevel();
    VipPrefs.load();
    Sfx.load();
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
    WidgetsBinding.instance.addObserver(this);
    _join();
  }

  /// عند العودة من الخلفية: نبضة فورية ومزامنة (قد يكون الخادم نظّف مقعدي أثناء الانقطاع).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !joining) {
      _beat();
      _refreshState();
    }
  }

  /// نبضة حضور: تُبقي مقعدي/غرفتي حيّة على الخادم، وتكتشف الإزالة بعد انقطاع الإنترنت.
  Future<void> _beat() async {
    if (_movingNotice) return;
    _refreshWindows();
    try {
      final r = await Api.i.post('/rooms/${widget.roomId}/presence') as Map;
      final seat = r['seat'] as int?;
      if (mounted && state != null && seat != state!.mySeat) {
        if (state!.mySeat != null && seat == null && state!.myRole != 'owner') {
          toast(context, 'أُخليَ مقعدك بسبب انقطاع الاتصال');
          if (voice.micOn) voice.setMic(false);
        }
        await _refreshState();
      }
    } on ApiException catch (e) {
      if (e.status == 404 || e.status == 403) await _refreshState();
    }
  }

  void _onVoice() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _arrivalTimer?.cancel();
    beatTimer?.cancel();
    stateTimer?.cancel();
    msgTimer?.cancel();
    _noticeTimer?.cancel();
    clock?.cancel();
    voice.removeListener(_onVoice);
    if (keep && state != null) {
      // «احتفظ»: تنتقل الجلسة إلى الغرفة المصغّرة ولا يُقطع الصوت ولا الموسيقى
      ActiveRoom.i.adopt(id: widget.roomId, roomTitle: widget.title, pass: widget.password, v: voice, m: music);
    } else {
      // مغادرة كاملة: حرّر المقعد/الحضور على الخادم بأفضل جهد (إن فشل ينظّفه الخادم بعد مهلة الحضور)
      if (!_leftForNotice) {
        unawaited(Api.i.post('/rooms/${widget.roomId}/leave').then<void>((_) {}, onError: (_) {}));
      }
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
      myEntryMessageId = j.entryMessageId;
      await _refreshState();
      if (!mounted) return;
      setState(() => joining = false);
      if (!resumed) voice.connect(j.url, j.token, canPublish: j.role != 'listener');
      beatTimer = Timer.periodic(const Duration(seconds: 15), (_) => _beat());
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
    if (_movingNotice) return;
    try {
      final response = await Api.i.get('/rooms/${widget.roomId}') as Map;
      if (!mounted || _movingNotice) return;
      final s = RoomState.fromJson(response);
      final effects = StoreEffect.decode(response['effects']);
      for (final seat in s.seats) {
        Profiles.get(seat.uid).then((_) => mounted ? setState(() {}) : null);
        if (seat.frame != null) Catalog.refreshIfMissing(frameId: seat.frame);
      }
      Profiles.get(s.ownerUid).then((_) => mounted ? setState(() {}) : null);
      VipStyles.prefetch([me, s.ownerUid, ...s.seats.map((e) => e.uid)]).then((_) => mounted ? setState(() {}) : null);
      if (mounted) {
        setState(() {
          state = s;
          _storeEffects
            ..clear()
            ..addEntries(effects.map((e) => MapEntry((e.uid, e.kind), e)));
        });
      }
      music.apply(s.music, s.receivedAt);
    } on ApiException catch (e) {
      if (e.status == 404 || e.status == 403) {
        if (mounted && !_movingNotice) {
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
    if (pollingMessages || _movingNotice) return;
    pollingMessages = true;
    try {
      final firstLoad = !loadedHistory;
      final query = firstLoad ? '' : '?after=$lastMsgId';
      final r = await Api.i.get('/rooms/${widget.roomId}/messages$query') as Map;
      if (mounted) _acceptNotices(r['notices']);
      final fresh = (r['messages'] as List).map((e) => ChatMessage.fromJson(e as Map)).toList();
      loadedHistory = true;
      if (fresh.isEmpty || !mounted) return;
      VipStyles.prefetch(fresh.map((m) => m.uid)).then((_) { if (mounted) setState(() {}); });
      for (final m in fresh) {
        if (m.uid != 'mystery') Profiles.get(m.uid);
        if (m.id > lastMsgId) lastMsgId = m.id;
        if (m.kind == 'text' && !firstLoad && (kRoomEmojis.contains(m.body.trim()) || kVipEmojis.contains(m.body.trim()))) {
          final u = m.uid;
          emojiBy[u] = m.body.trim();
          Timer(const Duration(milliseconds: 2800), () { if (mounted && emojiBy[u] == m.body.trim()) setState(() => emojiBy.remove(u)); });
        }
        if (m.kind == 'entry' && m.meta?['mystery'] != true && (!firstLoad || m.id == myEntryMessageId) && (m.uid == me || !VipPrefs.hideEntries.value || m.meta?['noHide'] == true)) {
          if(m.meta?['bannerLevel'] is int && _arrivalQueue.length<12){
            _arrivalQueue.add(m);
            _nextArrival();
          }
          final cu = (m.meta?['entryEffectUrl'] as String?) ?? vipCarUrl(m.meta);
          if (cu != null && carQueue.length < 20) { carQueue.add((id: m.id, url: cu)); _nextCar(); }
        }
        if (m.kind == 'gift' && !firstLoad) {
          final gid = m.meta?['giftId'] as String?;
          final price = ((m.meta?['priceCoins'] ?? 0) as num).toInt();
          final to = m.meta?['recipientUid'] as String?;
          if (gid != null) {
            Profiles.get(m.uid);
            if (to != null) Profiles.get(to);
            final incoming = GiftBannerData(
              giftId: gid,
              giftName: (m.meta?['nameAr'] ?? '') as String,
              sender: m.uid == me ? 'أنت' : (Profiles.peek(m.uid)?.name ?? ''),
              recipient: to == me ? 'أنت' : (to == null ? '' : (Profiles.peek(to)?.name ?? '')),
              price: price,
              senderId: m.uid,
              recipientId: to ?? '',
            );
            _showBanner(incoming);
          }
          if (gid != null && m.uid != me) {
            await Catalog.refreshIfMissing(giftId: gid);
            _playEffect(Gift.fromJson({'id': gid, 'nameAr': m.meta?['nameAr'] ?? '', 'tier': _tierOf((m.meta?['priceCoins'] ?? 0) as int), 'priceCoins': m.meta?['priceCoins'] ?? 0}));
          }
        }
      }
      if (fresh.any((m) => m.kind == 'entry' && m.uid != me) && !VipPrefs.hideEntries.value) Sfx.play('enter');
      setState(() => messages.addAll(fresh));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });
    } catch (_) {
    } finally {
      pollingMessages = false;
    }
  }

  void _acceptNotices(Object? raw) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (raw is! List || _movingNotice || ModalRoute.isCurrentOf(context) != true ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    for (final row in raw.whereType<Map>()) {
      final notice = RoomNotice.fromJson(row);
      if (!_seenNotices.add(notice.id)) continue;
      if (_seenNotices.length > 160) _seenNotices.remove(_seenNotices.first);
      _noticeQueue.add(notice);
    }
    if (_noticeQueue.length > 6) _noticeQueue.removeRange(0, _noticeQueue.length - 6);
    if (_activeNotice == null && _noticeQueue.isNotEmpty) _nextNotice();
  }

  void _nextNotice() {
    if (!mounted) return;
    final next = _noticeQueue.isEmpty || _movingNotice ? null : _noticeQueue.removeAt(0);
    setState(() => _activeNotice = next);
    if (next == null) return;
    unawaited(Future.wait([
      Profiles.get(next.uid),
      if (next.recipientUid case final recipient?) Profiles.get(recipient),
    ]).then((_) {
      if (mounted && identical(_activeNotice, next)) setState(() {});
    }));
    _noticeTimer = Timer(RoomNoticeBanner.duration, _nextNotice);
  }

  Future<void> _goToNotice(RoomNotice notice) async {
    if (_confirmingNotice || _movingNotice || notice.roomId == widget.roomId) return;
    _confirmingNotice = true;
    try {
      final confirmed = await confirmRoomNoticeJump(
        context, target: notice.roomTitle, isOwner: state?.ownerUid == me,
      );
      if (!confirmed || !mounted || ModalRoute.isCurrentOf(context) != true) return;

      final path = '/rooms/${notice.roomId}/notice-destination';
      final destination = await Api.i.get(path) as Map;
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      final title = destination['title'] as String;
      String? password;
      if (destination['requiresPassword'] == true) {
        password = await roomNoticePassword(context, title: title);
        if (password == null || !mounted || ModalRoute.isCurrentOf(context) != true) return;
        await Api.i.post(path, body: {'password': password});
        if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      }

      setState(() => _movingNotice = true);
      await Api.i.post('/rooms/${widget.roomId}/leave');
      if (!mounted) return;
      _leftForNotice = true;
      keep = false;
      beatTimer?.cancel();
      stateTimer?.cancel();
      msgTimer?.cancel();
      _noticeTimer?.cancel();
      await Future.wait([voice.disconnect(), music.setMuted(true)]);
      if (!mounted) return;
      Navigator.pushReplacement<void, void>(context, MaterialPageRoute(
        builder: (_) => RoomScreen(roomId: notice.roomId, title: title, password: password),
      ));
    } on ApiException catch (exception) {
      if (!mounted) return;
      setState(() => _movingNotice = false);
      toast(context, exception.status == 404
          ? 'الغرفة المقصودة لم تعد متاحة'
          : exception.message);
    } finally {
      _confirmingNotice = false;
    }
  }

  void _showBanner(GiftBannerData incoming) {
    if (!mounted) return;
    final matching = bannerSlots.indexWhere((slot) => slot?.canCombine(incoming) == true);
    final empty = bannerSlots.indexOf(null);
    if (matching >= 0) {
      setState(() => bannerSlots[matching] = bannerSlots[matching]!.repeated());
    } else if (empty >= 0) {
      setState(() => bannerSlots[empty] = incoming);
    } else if (bannerQueue.isNotEmpty && bannerQueue.last.canCombine(incoming)) {
      bannerQueue.last = bannerQueue.last.repeated();
    } else if (bannerQueue.length < 20) {
      bannerQueue.add(incoming);
    }
  }

  void _finishBanner(int slot) {
    if (!mounted) return;
    setState(() => bannerSlots[slot] = bannerQueue.isEmpty ? null : bannerQueue.removeAt(0));
  }

  String _tierOf(int price) => price >= 1000 ? 'large' : price >= 200 ? 'medium' : 'small';

  void _nextCar() {
    if (carNow != null || carQueue.isEmpty || !mounted) return;
    setState(() => carNow = carQueue.removeAt(0));
  }

  void _carDone() {
    if (!mounted) return;
    setState(() => carNow = null);
    _nextCar();
  }

  void _playEffect(Gift g) {
    if (!mounted) return;
    if (effect != null) {
      if (pendingEffects.length < 12) pendingEffects.addLast(g);
      return;
    }
    Sfx.play('gift');
    setState(() { effect = g; effectSequence++; });
  }

  void _finishEffect() {
    if (!mounted) return;
    setState(() => effect = null);
    if (pendingEffects.isNotEmpty) _playEffect(pendingEffects.removeFirst());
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

  /// كتم/إلغاء كتم ميكروفوني (لأي جالس بمن فيهم المضيف). عند الكتم نُبلغ الخادم أيضاً.
  Future<void> _toggleMic() async {
    final turnOff = voice.micOn;
    await voice.setMic(!turnOff);
    if (turnOff) {
      try {
        await Api.i.post('/rooms/${widget.roomId}/seat/mute');
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  bool pendingSeat = false;

  Future<void> _seatTap(int i) async {
    final s = state;
    if (s == null) return;
    final occupant = s.seatAt(i);
    if (occupant == null) {
      if (s.lockedSeats.contains(i)) {
        toast(context, s.myRole == 'member' ? 'هذا المقعد مقفل' : 'المقعد مقفل — اضغط مطولاً لفتحه');
        return;
      }
      if (s.mySeat != null) {
        if (s.myRole == 'owner' && s.maxSeats == 9) return;
        try {
          await Api.i.post('/rooms/${widget.roomId}/seat/move', body: {'seat': i});
          await _refreshState();
        } on ApiException catch (e) {
          if (mounted) toast(context, e.code == 'seat_taken' ? 'المقعد مشغول' : e.message);
        }
        return;
      }
      try {
        final r = await Api.i.post('/rooms/${widget.roomId}/seat-requests') as Map;
        if (r['status'] == 'approved') {
          await _refreshState();
        } else if (mounted) {
          setState(() => pendingSeat = true);
          toast(context, 'أُرسل طلب الصعود، بانتظار موافقة المضيف');
        }
      } on ApiException catch (e) {
        if (mounted) toast(context, e.message);
      }
    } else if (occupant.uid == me) {
      await _toggleMic();
    } else {
      await _showMember(occupant.uid);
    }
  }

  List<FeatureWindow> _windows = const [];
  int _patchRevision = -1;
  bool _loadingWindows = false;
  Future<void> _refreshWindows() async {
    if (_loadingWindows || !mounted) return;
    _loadingWindows = true;
    try {
      final config = await Api.i.get('/appearance') as Map;
      final patch = config['navigation']?['patch'];
      final rev = patch?['revision'] ?? 0;
      if (!mounted || rev is! int || rev == _patchRevision) return;
      refreshGiftFade(patch);
      final windows = FeatureWindow.read(patch);
      setState(() {
        _patchRevision = rev;
        _windows = windows;
      });
    } catch (_) {
      // Keep the last valid configuration during network interruptions.
    } finally {
      _loadingWindows = false;
    }
  }

  bool _viewingMember = false;

  Future<void> _showMember(String uid, [String target = 'seat']) async {
    final s = state;
    if (s == null || uid.isEmpty || _viewingMember) return;
    _viewingMember = true;
    try {
      final window = _windows.where((w) => w.target == target).firstOrNull;
      if (window != null) {
        final original = await window.open(context, uid: uid, me: me, windows: _windows);
        if (!original || !mounted) return;
      }
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: .48),
        isScrollControlled: true,
        useSafeArea: true,
        sheetAnimationStyle: AnimationStyle(
          duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 340),
          reverseDuration: const Duration(milliseconds: 230),
        ),
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: UserSheet(me: me, roomId: widget.roomId, myRole: s.myRole,
            uid: uid, owner: s.ownerUid == uid,
            seat: s.seats.where((seat) => seat.uid == uid).firstOrNull),
        ),
      );
    } finally {
      _viewingMember = false;
      if (mounted) _refreshState();
    }
  }

  Future<void> _openMode() async {
    final s = state;
    if (s == null) return;
    final n = await showDialog<int>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: C.surface,
          title: Text('وضع الميكروفون', style: kufi(17)),
          content: SeatModePicker(current: s.maxSeats, onPick: (v) => Navigator.pop(ctx, v)),
        ),
      ),
    );
    if (n == null || n == s.maxSeats) return;
    try {
      await Api.i.put('/rooms/${widget.roomId}/seat-mode', body: {'maxSeats': n});
      await _refreshState();
      if (mounted) toast(context, 'تم تغيير الوضع إلى $n مقعد');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  /// قفل الغرفة بكلمة سر (6 أرقام) أو فتحها؛ للمالك فقط.
  Future<void> _roomPassword() async {
    final s = state;
    if (s == null) return;
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: C.surface,
          title: Text(s.isPrivate ? 'الغرفة مقفلة' : 'قفل الغرفة', style: kufi(17)),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.isPrivate ? 'اكتب رمزاً جديداً لتغييره، أو افتح القفل.' : 'لن يدخل الغرفة إلا من يعرف الرمز.', style: plex(12.5, color: C.muted)),
            const SizedBox(height: 8),
            TextField(
              controller: c,
              keyboardType: TextInputType.number,
              maxLength: 6,
              obscureText: true,
              style: plex(14),
              decoration: InputDecoration(hintText: '6 أرقام', hintStyle: plex(14, color: C.muted), counterText: ''),
            ),
          ]),
          actions: [
            if (s.isPrivate) TextButton(onPressed: () => Navigator.pop(ctx, 'remove'), child: Text('فتح القفل', style: plex(14, color: C.muted))),
            TextButton(onPressed: () => Navigator.pop(ctx, 'set'), child: Text(s.isPrivate ? 'تغيير الرمز' : 'قفل', style: plex(14, w: FontWeight.w600, color: C.amber))),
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
      await _refreshState();
      if (mounted) toast(context, r == 'set' ? 'تم قفل الغرفة' : 'تم فتح الغرفة للجميع');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _toggleApproval() async {
    final s = state;
    if (s == null) return;
    try {
      await Api.i.put('/rooms/${widget.roomId}/lock', body: {'approval': !s.seatApproval});
      await _refreshState();
      if (mounted) toast(context, !s.seatApproval ? 'الصعود الآن بطلب وموافقة' : 'الصعود حر للجميع');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  void _openEmoji() {
    final s = state;
    if (s == null || (s.chatLocked && s.myRole == 'member')) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            for (final e in [...kRoomEmojis, ...kVipEmojis])
              GestureDetector(
                onTap: () async {
                  if (kVipEmojis.contains(e) && !(VipStyles.peek(me)?.has('exclusive_emoji') ?? false)) {
                    toast(context, 'إيموجي حصرية لأعضاء VIP');
                    return;
                  }
                  Navigator.pop(ctx);
                  try {
                    await Api.i.post('/rooms/${widget.roomId}/messages', body: {'body': e});
                    _pollMessages();
                  } on ApiException catch (x) {
                    if (mounted) toast(context, x.message);
                  }
                },
                child: Container(width: 54, height: 54, alignment: Alignment.center, decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16)), child: Opacity(opacity: kVipEmojis.contains(e) && !(VipStyles.peek(me)?.has('exclusive_emoji') ?? false) ? .4 : 1, child: AnimatedEmoji(emoji: e, size: 28))),
              ),
          ]),
        ),
      ),
    );
  }

  void _openContrib() => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => RoomContribSheet(roomId: widget.roomId),
      );

  Future<void> _openGiftLog() async {
    List<Map> rows = [];
    try {
      final r = await Api.i.get('/rooms/${widget.roomId}/gift-log') as Map;
      rows = (r['gifts'] as List).cast<Map>();
      for (final g in rows) {
        Profiles.get(g['senderUid'] as String);
        Profiles.get(g['recipientUid'] as String);
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .6,
          child: Column(children: [
            const SizedBox(height: 14),
            Text('سجل الهدايا', style: kufi(17)),
            const SizedBox(height: 8),
            Expanded(
              child: rows.isEmpty
                  ? Center(child: Text('لا توجد هدايا بعد', style: plex(13, color: C.muted)))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final g = rows[i];
                        final from = Profiles.peek(g['senderUid'] as String)?.name ?? '...';
                        final to = Profiles.peek(g['recipientUid'] as String)?.name ?? '...';
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(children: [
                            const Icn(Ic.gift, size: 16, color: C.amber),
                            const SizedBox(width: 8),
                            Expanded(child: Text('$from ← $to · ${g['nameAr']}', style: plex(13), maxLines: 1, overflow: TextOverflow.ellipsis)),
                            Text(groupedNumber((g['priceCoins'] as num).toInt()), style: plex(12.5, w: FontWeight.w600, color: C.amber)),
                          ]),
                        );
                      },
                    ),
            ),
          ]),
        ),
      ),
    );
  }

  int myWealthLevel = 1;

  Future<void> _loadMyLevel() async {
    try {
      final lv = await Api.i.get('/levels') as Map;
      if (mounted) setState(() => myWealthLevel = LevelInfo.fromJson(lv['wealth'] as Map).level);
    } catch (_) {}
  }

  void _openScoreboard() {
    final s = state;
    if (s == null) return;
    final rows = [...s.seats]..sort((a, b) => b.points.compareTo(a.points));
    showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('لوحة النتيجة', style: kufi(17)),
            const SizedBox(height: 4),
            Text('مجموع الهدايا في الغرفة: ${groupedNumber(s.giftTotal)}', style: plex(12, color: C.muted)),
            const SizedBox(height: 10),
            if (rows.every((r) => r.points == 0))
              Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('لا هدايا بعد', style: plex(13, color: C.muted)))
            else
              for (var i = 0; i < rows.length; i++)
                if (rows[i].points > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      SizedBox(width: 26, child: Text('${i + 1}', style: plex(14, w: FontWeight.w800, color: i == 0 ? C.amber : C.muted))),
                      Avatar(name: Profiles.peek(rows[i].uid)?.name ?? '', key2: rows[i].uid, size: 34),
                      const SizedBox(width: 10),
                      Expanded(child: Text(Profiles.peek(rows[i].uid)?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(13.5))),
                      const CoinIcon(12),
                      const SizedBox(width: 4),
                      Text(groupedNumber(rows[i].points), style: plex(13, w: FontWeight.w600, color: C.amber)),
                    ]),
                  ),
          ]),
        ),
      ),
    );
  }

  void _openPk() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => PkPicker(roomId: widget.roomId),
    );
    _refreshState();
  }

  void _openGifts() {
    final s = state;
    if (s == null) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .45),
      isScrollControlled: true,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: GiftSheet(
          roomId: widget.roomId,
          myUid: me,
          seats: s.seats,
          onSent: (g) {
            _playEffect(g);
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
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: _MenuSheet(
          roomId: widget.roomId, state: s, musicMuted: music.muted,
          onChanged: () { _refreshState(); },
          onClosed: () { Navigator.pop(ctx); Navigator.pop(context); },
          onMusic: () { Navigator.pop(ctx); _openMusic(); },
          onTheme: () { Navigator.pop(ctx); _openThemes(); },
          onScoreboard: () { Navigator.pop(ctx); _openScoreboard(); },
          onPk: () { Navigator.pop(ctx); _openPk(); },
          onMode: () { Navigator.pop(ctx); _openMode(); },
          onPassword: () { Navigator.pop(ctx); _roomPassword(); },
          onApproval: () { Navigator.pop(ctx); _toggleApproval(); },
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
    final mq = MediaQuery.of(context);
    final kbLift = (mq.viewInsets.bottom - mq.padding.bottom).clamp(0.0, double.infinity);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) { if (!didPop && !_movingNotice) _minimize(); },
      child: Scaffold(
      backgroundColor: C.ink,
      // لا نُصغّر الجسم عند ظهور لوحة المفاتيح، وإلا أُعيد قياس طبقات الحركات (SVGA والسيارات والخلفية) فتتشوّه؛
      // نرفع محتوى الغرفة فقط بمقدار اللوحة (انظر kbLift) وتبقى الحركات بحجمها الكامل.
      resizeToAvoidBottomInset: false,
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
                    : Stack(children: [
                        Padding(padding: EdgeInsets.only(bottom: kbLift), child: _content(s)),
                        if (effect != null) Positioned.fill(child: GiftEffect(key: ValueKey(effectSequence), gift: effect!, onDone: _finishEffect)),
                        if (carNow != null) Positioned.fill(child: CarEntryEffect(key: ValueKey(carNow!.id), url: carNow!.url, onDone: _carDone)),
                        if (_arrival case final m?) Positioned(top:mq.size.height*.27,left:10,right:10,child:_ribbon(m)),
                        for (var slot = 0; slot < bannerSlots.length; slot++)
                          if (bannerSlots[slot] != null)
                            Positioned(
                              right: 6,
                              bottom: mq.size.height * .16 + slot * 46,
                              width: (mq.size.width * .62).clamp(154.0, 280.0).toDouble(),
                              child: IgnorePointer(child: GiftBanner(
                                key: ValueKey((slot, bannerSlots[slot]!.giftId, bannerSlots[slot]!.senderId, bannerSlots[slot]!.recipientId, bannerSlots[slot]!.price)),
                                data: bannerSlots[slot]!,
                                onDone: () => _finishBanner(slot),
                              )),
                            ),
                        if (_activeNotice case final notice?)
                          Positioned(
                            top: 40,
                            left: mq.size.width * .045,
                            right: mq.size.width * .045,
                            child: RoomNoticeBanner(
                              key: ValueKey(notice.id),
                              notice: notice,
                              onTap: notice.roomId == widget.roomId ? null : () => _goToNotice(notice),
                            ),
                          ),
                        if (_movingNotice) ...[
                          const Positioned.fill(child: ModalBarrier(dismissible: false, color: Colors.black45)),
                          const Center(child: CircularProgressIndicator(color: C.amber)),
                        ],
                      ]),
        ),
      ]),
    ),
    );
  }

  /// «احتفظ» = غرفة مصغّرة تبقى تعمل، «خروج» = مغادرة كاملة.
  /// زر الرجوع في الهاتف: تبقى الغرفة مصغّرة (صوت وموسيقى وحضور) ولا تُغادَر؛ المغادرة من زر الخروج فقط.
  void _minimize() {
    if (state == null || !voice.connected) {
      Navigator.pop(context);
      return;
    }
    keep = true;
    Navigator.pop(context);
  }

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
          content: Text(
            state?.ownerUid == me ? 'خروج المضيف يُغلق الغرفة للجميع. اختر «احتفظ» لإبقائها مفتوحة مصغّرة.' : 'هل تريد إبقاء الغرفة مصغّرة لتسمعها أثناء تصفح التطبيق؟',
            style: plex(14),
          ),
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

  Future<void> _openInfo() async {
    final s = state;
    if (s == null) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => RoomInfoSheet(state: s, isOwner: s.myRole == 'owner', onChanged: _refreshState),
    );
    _refreshState();
  }

  Widget _menuBtn() => GestureDetector(
        onTap: _openMenu,
        child: Container(
          width: 40, height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
          child: const Icn(Ic.more, size: 22, color: C.cream),
        ),
      );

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
    final body = Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
        child: Row(children: [
          Expanded(
            child: GestureDetector(
              onTap: _openInfo,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
                child: Row(children: [
                  RoomImage(url: s.imageUrl, title: s.title, id: s.id, size: 42, radius: 12),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: kufi(14)),
                      const SizedBox(height: 2),
                      Row(children: [
                        Text('ID ${s.publicId ?? '—'}', style: plex(10.5, color: C.muted)),
                        const SizedBox(width: 10),
                        const Icn(Ic.user, size: 12, color: C.muted),
                        const SizedBox(width: 4),
                        Text('${s.seats.length}', style: plex(10.5, color: C.muted)),
                        if (s.seatApproval && s.mySeat == null && pendingSeat) ...[
                          const SizedBox(width: 10),
                          Text('قيد الانتظار', style: plex(10.5, w: FontWeight.w700, color: C.amber)),
                        ],
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 8),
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
          const SizedBox(width: 8),
          _menuBtn(),
          const SizedBox(width: 8),
          _exitBtn(),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        child: Row(children: [
          _chipBox(Row(children: [const Icn(Ic.clock, size: 13, color: C.muted), const SizedBox(width: 5), Text(_elapsed(), style: plex(11.5, color: C.muted))])),
          const SizedBox(width: 8),
          GestureDetector(onTap: _openContrib, child: _chipBox(Row(children: [Text(compactNumber(s.giftTotal), style: plex(11.5, color: C.muted)), const SizedBox(width: 5), const DiamondIcon(12, color: C.cream, opacity: .9)]))),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => setState(() => VipPrefs.hideEntries.value = !VipPrefs.hideEntries.value),
            child: _chipBox(Icn(VipPrefs.hideEntries.value ? Ic.eyeOff : Ic.star, size: 14, color: C.muted)),
          ),
          const SizedBox(width: 8),
          GestureDetector(onTap: _openGiftLog, child: _chipBox(Row(children: [const Icn(Ic.gift, size: 13, color: C.muted), const SizedBox(width: 5), Text('سجل', style: plex(11.5, color: C.muted))]))),
        ]),
      ),
      if (s.pk != null) PkBar(roomId: widget.roomId, pk: s.pk!, isOwner: s.ownerUid == me, onChanged: _refreshState),
      // كل المقاعد تظهر معاً بلا تمرير (مثل YoHo)؛ التمرير احتياطي فقط للشاشات القصيرة جداً.
      if (s.maxSeats > 9)
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .55),
          child: SingleChildScrollView(child: Column(children: _seatsArea(s, speaking, muted, hostName, host, 5, 79 / 102))),
        )
      else
        ..._seatsArea(s, speaking, muted, hostName, host, 4, 82 / 108),
      Expanded(
        child: Stack(children: [
        Column(children: [
          FeatureButtons(_windows, 'room'),
          Expanded(child: ListView.separated(
          controller: scroll,
          padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 62, 10),
          itemCount: messages.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _msg(messages[i]),
        )),
        ]),
        ]),
      ),
      _bottomBar(s),
    ]);
    // أزرار عائمة (مستوى الثروة، الفعاليات، الألعاب) فوق الشريط السفلي دون أن تُقصّ بمساحة الدردشة
    return Stack(fit: StackFit.expand, children: [
      body,
      PositionedDirectional(
        end: 8, bottom: 84,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: const Color(0xFF2E9E6B), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white54)),
            child: Text('LV$myWealthLevel', style: plex(12, w: FontWeight.w800, color: Colors.white)),
          ),
          const SizedBox(height: 10),
          const EventsFloatingIcon(),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GamesHubScreen())),
            child: Container(
              width: 46, height: 46,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .16)),
              child: const Icn(Ic.game, color: Colors.white, size: 26),
            ),
          ),
        ]),
      ),
    ]);
  }

  /// منطقة المقاعد: في وضع 9 مقاعد المضيف في الأعلى ثابتاً؛ في بقية الأوضاع كل المقاعد (0..n-1) في الشبكة وللمضيف أن يتنقل.
  List<Widget> _seatsArea(RoomState s, Set<String> speaking, Set<String> muted, String hostName, Seat? host, int cols, double ratio) {
    final fixedHost = s.maxSeats == 9;
    final hostFramed = s.ownerFrame != null || VipStyles.peek(s.ownerUid)?.frameUrl != null;
    return [
      if (fixedHost) ...[
        SizedBox(height: hostFramed ? 4 : 24),
        _hostColumn(s, speaking, muted, hostName, host),
        SizedBox(height: hostFramed ? 14 : 34),
      ] else
        const SizedBox(height: 22),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: LayoutBuilder(builder: (_, c) {
          final count = s.maxSeats - (fixedHost ? 1 : 0);
          final n = count < cols ? count : cols; // 2 مقاعد: صف واحد بعمودين
          final cw = c.maxWidth / n;
          final ch = (c.maxWidth / cols) / ratio;
          // Wrap بمحاذاة الوسط: الصف الأخير الناقص يتوسّط بدل أن يلتصق بجهة واحدة (كما في YoHo).
          return Wrap(
            alignment: WrapAlignment.center,
            runSpacing: s.maxSeats > 9 ? 4 : 14,
            children: [for (var i = fixedHost ? 1 : 0; i < s.maxSeats; i++) SizedBox(width: cw, height: ch, child: _seat(s, i, speaking, muted))],
          );
        }),
      ),
    ];
  }

  /// المضيف: الإطار (1.7× الصورة) يحجز مساحته، فتصغر الصورة قليلاً عند وجود إطار بدل أن يغطي الاسم والشريط.
  Widget _hostColumn(RoomState s, Set<String> speaking, Set<String> muted, String hostName, Seat? host) {
    final framed = s.ownerFrame != null || VipStyles.peek(s.ownerUid)?.frameUrl != null;
    final av = framed ? 64.0 : 80.0;
    final box = framed ? av * 1.7 : av;
    return Column(children: [
      GestureDetector(
        onTap: s.ownerUid == me ? _toggleMic : () => _showMember(s.ownerUid, 'host'),
        child: SizedBox(
          width: box, height: box,
          child: Center(
            child: SizedBox(
              width: av, height: av,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                _wave(s.ownerUid, speaking.contains(s.ownerUid), av, Avatar(name: hostName, key2: s.ownerUid, size: av, ring: speaking.contains(s.ownerUid), frame: s.ownerFrame, frameUrl: VipStyles.peek(s.ownerUid)?.frameUrl)),
                const Positioned(top: -10, child: Icn(Ic.crown, size: 18, color: C.amber, sw: 1.8)),
                if (emojiBy[s.ownerUid] != null)
                  Positioned(top: 8, child: IgnorePointer(child: AnimatedEmoji(key: ValueKey('h${emojiBy[s.ownerUid]}'), emoji: emojiBy[s.ownerUid]!, size: 40, burst: true))),
                if (muted.contains(s.ownerUid) || (s.ownerUid == me && !voice.micOn))
                  Positioned(
                    bottom: -2, right: 0,
                    child: Container(
                      width: 24, height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: C.red, shape: BoxShape.circle, border: Border.all(color: C.ink, width: 2)),
                      child: const Icn(Ic.micOff, size: 13, color: Colors.white, sw: 2.2),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
      SizedBox(height: framed ? 4 : 12),
      GestureDetector(
        onTap: () => _showMember(s.ownerUid, 'host'),
        child: Text(hostName.isEmpty ? 'المضيف' : hostName, maxLines: 1,
            overflow: TextOverflow.ellipsis, style: kufi(14)),
      ),
      const SizedBox(height: 5),
      _points(host?.points ?? 0, 10.5, 10, 17),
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

  Future<void> _toggleLock(RoomState s, int i) async {
    if (s.myRole == 'member' || s.seatAt(i) != null) return;
    final lock = !s.lockedSeats.contains(i);
    try {
      await Api.i.post('/rooms/${widget.roomId}/seats/$i/${lock ? 'lock' : 'unlock'}');
      await _refreshState();
      if (mounted) toast(context, lock ? 'تم قفل المقعد' : 'تم فتح المقعد');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Widget _seat(RoomState s, int i, Set<String> speaking, Set<String> muted) {
    final seat = s.seatAt(i);
    final locked = seat == null && s.lockedSeats.contains(i);
    final many = s.maxSeats > 9;
    final framed = seat != null && (seat.frame != null || VipStyles.peek(seat.uid)?.frameUrl != null);
    final av = framed ? (many ? 36.0 : 38.0) : (many ? 46.0 : 56.0);
    final base = many ? 46.0 : 56.0;
    final box = framed ? av * 1.7 : base;
    return GestureDetector(
      onTap: () => _seatTap(i),
      onLongPress: () => _toggleLock(s, i),
      child: Column(children: [
        SizedBox(
          width: box, height: box,
          child: seat == null
              ? Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .14), border: Border.all(color: Colors.white.withValues(alpha: .28), width: 1.2)),
                  alignment: Alignment.center,
                  // مقعد فارغ بعلامة + كما في YoHo (القفل يبقى للمقعد المقفول)
                  child: locked
                      ? const Icon(Icons.lock_rounded, size: 22, color: Colors.white70)
                      : Icon(Icons.add_rounded, size: many ? 26 : 32, color: Colors.white),
                )
              : Center(child: SizedBox(width: av, height: av, child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                  _wave(seat.uid, speaking.contains(seat.uid), av, Avatar(name: Profiles.peek(seat.uid)?.name ?? '', key2: seat.uid, size: av, ring: speaking.contains(seat.uid), frame: seat.frame, frameUrl: VipStyles.peek(seat.uid)?.frameUrl)),
                  if (seat.uid == s.ownerUid) const Positioned(top: -12, child: Icn(Ic.crown, size: 16, color: C.amber, sw: 1.8)),
                  if (emojiBy[seat.uid] != null)
                    Positioned(top: -6, child: IgnorePointer(child: AnimatedEmoji(key: ValueKey('${seat.uid}${emojiBy[seat.uid]}'), emoji: emojiBy[seat.uid]!, size: 34, burst: true))),
                  if (muted.contains(seat.uid) || (seat.uid == me && !voice.micOn))
                    Positioned(
                      bottom: -1, right: -1,
                      child: Container(
                        width: 18, height: 18,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: C.red, shape: BoxShape.circle, border: Border.all(color: C.ink, width: 2)),
                        child: const Icn(Ic.micOff, size: 10, color: Colors.white, sw: 2.2),
                      ),
                    ),
                ]))),
        ),
        SizedBox(height: framed ? 3 : 7),
        SizedBox(
          width: many ? 72 : 80,
          child: NameOverlay(seat == null ? null : VipStyles.peek(seat.uid),
              Text(seat == null ? '${i + 1}' : (Profiles.peek(seat.uid)?.name ?? ''),
              textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: seat == null ? plex(many ? 14 : 15, w: FontWeight.w600, color: Colors.white) : plex(11.5, w: FontWeight.w500, color: VipStyles.peek(seat.uid)?.nameColor ?? C.cream))),
        ),
        if (seat != null) ...[const SizedBox(height: 4), _points(seat.points, 10, 9, 16)],
      ]),
    );
  }

  Widget _wave(String uid, bool on, double size, Widget child) {
    final mic = _storeEffects[(uid, 'mic')]?.url;
    final wave = on ? _storeEffects[(uid, 'wave')]?.url : null;
    final vip = VipStyles.peek(uid);
    final portrait = wave == null && vip != null && vip.has('mic_wave')
        ? MicWave(active: on, color: kVipPalettes[(vip.level - 1).clamp(0, 11)].glow, size: size, child: child)
        : child;
    if (mic == null && wave == null) return portrait;
    return SizedBox.square(
      dimension: size,
      child: Stack(clipBehavior: Clip.none, children: [
        if (wave != null)
          Positioned.fill(
            left: -size * 0.4, right: -size * 0.4, top: -size * 0.4, bottom: -size * 0.4,
            child: IgnorePointer(child: SvgaView(url: wave)),
          ),
        Positioned.fill(child: portrait),
        if (mic != null)
          Positioned.fill(
            left: -size * 0.22, right: -size * 0.22, top: -size * 0.22, bottom: -size * 0.22,
            child: IgnorePointer(child: SvgaView(url: mic)),
          ),
      ]),
    );
  }

  Widget _nameLine(String uid, String name, {String? messageTitle}) {
    final st = VipStyles.peek(uid);
    final title = _storeEffects[(uid, 'title')]?.name ?? messageTitle;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (st != null && st.has('vip_icon')) ...[VipTag(st.level), const SizedBox(width: 5)],
      if (title != null)
        Flexible(child: Padding(
          padding: const EdgeInsetsDirectional.only(end: 5),
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(11, color: C.amber, w: FontWeight.w700)),
        )),
      Flexible(child:VipName(name,st,plex(12,color:C.muted))),
    ]);
  }

  Widget _msg(ChatMessage m) {
    final child = _messageContent(m);
    if (m.uid.isEmpty || m.meta?['mystery'] == true ||
        !const {'text', 'gift', 'entry', 'emoji'}.contains(m.kind)) {
      return child;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showMember(m.uid, 'message'),
      child: child,
    );
  }

  Widget _messageContent(ChatMessage m) {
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
    if (m.kind == 'entry') {
      final mystery = m.meta?['mystery'] == true;
      final st = VipStyles.peek(m.uid);
      if (VipPrefs.hideEntries.value && m.meta?['noHide'] != true) return const SizedBox.shrink();
      return EntryBanner(mystery: mystery, name: name, style: st);
    }
    if (kRoomEmojis.contains(m.body.trim()) || kVipEmojis.contains(m.body.trim())) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _nameLine(m.uid, name, messageTitle: m.meta?['storeTitle'] as String?),
        const SizedBox(height: 3),
        AnimatedEmoji(emoji: m.body.trim(), size: 34),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _nameLine(m.uid, name, messageTitle: m.meta?['storeTitle'] as String?),
      const SizedBox(height: 3),
      _messageBody(m,VipStyles.peek(m.uid)),
    ]);
  }

  Widget _messageBody(ChatMessage m,VipStyle? vip){
    final body=vip!=null && vip.has('typing_effect')
        ? ColorTypingText(m.body,level:vip.level,style:plex(14,w:FontWeight.w700,height:1.5))
        : Text(m.body,style:plex(14,color:const Color(0xffffe9a8),height:1.5));
    if(vip!=null && vip.has('exclusive_bubble'))return VipBubble(vip,child:body);
    return Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:7),
      decoration:BoxDecoration(color:Colors.black.withValues(alpha:.38),borderRadius:BorderRadius.circular(16)),
      child:body);
  }

  Widget _bottomBar(RoomState s) => Container(
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: .25)),
        child: Row(children: [
          GestureDetector(
            onTap: _openMenu,
            child: Container(
              width: 44, height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), shape: BoxShape.circle),
              child: const Icn(Ic.grid, size: 22, color: C.cream),
            ),
          ),
          Expanded(
            child: Container(
              height: 42,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(21)),
              child: Row(children: [
                Expanded(child: TextField(
                controller: input,
                enabled: !(s.chatLocked && s.myRole == 'member'),
                onSubmitted: (_) => _sendText(),
                maxLength: 300,
                style: plex(13, color: Colors.white),
                cursorColor: Colors.white,
                decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: (s.chatLocked && s.myRole == 'member') ? 'الدردشة مقفلة' : 'اكتب رسالة…', hintStyle: plex(13, color: C.muted)),
              )),
                GestureDetector(
                  onTap: _openEmoji,
                  child: const Icn(Ic.emoji, size: 22, color: C.muted),
                ),
              ]),
            ),
          ),
          if (s.mySeat != null && voice.connected) ...[
            GestureDetector(
              onTap: _toggleMic,
              child: Container(
                width: 44, height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: voice.micOn ? C.surface2 : C.red,
                  shape: BoxShape.circle,
                  border: Border.all(color: voice.micOn ? C.line : C.red),
                ),
                child: Icn(voice.micOn ? Ic.mic : Ic.micOff, size: 22, color: voice.micOn ? C.cream : Colors.white, sw: 1.8),
              ),
            ),
            const SizedBox(width: 8),
          ],
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(backgroundColor: Y.bg, appBar: AppBar(backgroundColor: Y.bgTop, elevation: 0, iconTheme: const IconThemeData(color: Y.ink)), body: const MessagesScreen())))),
            child: Container(
              width: 44, height: 44,
              margin: const EdgeInsetsDirectional.only(end: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), shape: BoxShape.circle),
              child: const Icn(Ic.mail, size: 22, color: Colors.white),
            ),
          ),
          GestureDetector(
            onTap: _openGifts,
            child: Container(
              width: 48, height: 48,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFB06CFF), Color(0xFF5B8CFF)])),
              child: const Icn(Ic.gift, size: 24, color: Colors.white, sw: 1.8),
            ),
          ),
        ]),
      );
}

class _MenuSheet extends StatefulWidget {
  final String roomId;
  final RoomState state;
  final VoidCallback onChanged, onClosed, onMusic, onTheme, onMuteMusic, onScoreboard, onPk, onMode, onPassword, onApproval;
  final bool musicMuted;
  const _MenuSheet({
    required this.roomId, required this.state, required this.onChanged, required this.onClosed,
    required this.onMusic, required this.onTheme, required this.onMuteMusic, required this.musicMuted,
    required this.onScoreboard, required this.onPk, required this.onMode, required this.onPassword, required this.onApproval,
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

  Future<void> _setLock(String what, bool on) async {
    try {
      await Api.i.put('/rooms/${widget.roomId}/lock', body: {what: on});
      widget.onChanged();
      if (mounted) {
        toast(context, what == 'approval' ? (on ? 'الصعود الآن بطلب وموافقة' : 'الصعود حر للجميع') : what == 'chat' ? (on ? 'تم قفل الدردشة' : 'تم فتح الدردشة') : (on ? 'أُغلق الدخول على الجدد' : 'فُتح الدخول'));
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  /// زر دائري بأيقونة ونص تحته (شبكة 5 أعمدة)؛ `on` يلوّنه كهرمانياً للدلالة على أن الخيار مفعّل.
  Widget _tile(String iconPath, String label, VoidCallback onTap, {bool on = false}) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 54, height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? C.amber.withValues(alpha: .16) : C.surface2,
              border: on ? Border.all(color: C.amber.withValues(alpha: .6)) : null,
            ),
            child: Center(child: Icn(iconPath, size: 26, color: on ? C.amber : C.cream)),
          ),
          const SizedBox(height: 6),
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: plex(11.5, w: FontWeight.w500, color: on ? C.amber : C.cream, height: 1.25)),
        ]),
      );

  Widget _section(String title, List<Widget> tiles) {
    if (tiles.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 8, bottom: 12), child: Text(title, style: kufi(14))),
      LayoutBuilder(builder: (_, c) {
        final w = c.maxWidth / 5;
        return Wrap(runSpacing: 16, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
      }),
    ]);
  }

  Widget _wideBtn(String label, String iconPath, VoidCallback onTap, {Color color = C.cream}) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icn(iconPath, size: 20, color: color),
            const SizedBox(width: 8),
            Text(label, style: plex(13.5, w: FontWeight.w600, color: color)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final st = widget.state;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .82),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 36, height: 4, margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: C.cream.withValues(alpha: .18), borderRadius: BorderRadius.circular(2)))),
            if (isHost && (requests?.isNotEmpty ?? false)) ...[
              Text('طلبات الصعود', style: kufi(14)),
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
            _section('أدوات أساسية', [
              if (st.mySeat != null && !isHost)
                _tile(Ic.leave, 'النزول من المقعد', () async {
                  try {
                    await Api.i.post('/rooms/${widget.roomId}/seat/leave');
                    widget.onChanged();
                    if (mounted) Navigator.pop(context);
                  } on ApiException catch (e) {
                    if (mounted) toast(context, e.message);
                  }
                }),
              if (isStaff) _tile(Ic.music, 'الموسيقى', widget.onMusic),
              if (st.music != null)
                _tile(widget.musicMuted ? Ic.volumeOn : Ic.volumeOff, widget.musicMuted ? 'تشغيل الموسيقى' : 'كتم الموسيقى', widget.onMuteMusic, on: widget.musicMuted),
              if (isHost) _tile(Ic.palette, 'سمة الغرفة', widget.onTheme),
              if (isStaff) _tile(Ic.trash, 'مسح الدردشة', _clearChat),
              if (isStaff)
                _tile(st.chatLocked ? Ic.chat : Ic.chat, st.chatLocked ? 'فتح الدردشة' : 'قفل الدردشة', () => _setLock('chat', !st.chatLocked), on: st.chatLocked),
              if (isStaff)
                _tile(st.entryLocked ? Ic.lock : Ic.user, st.entryLocked ? 'فتح الدخول' : 'قفل الدخول', () => _setLock('entry', !st.entryLocked), on: st.entryLocked),
              if (isStaff) _tile(Ic.shield, 'الصعود بموافقة', widget.onApproval, on: st.seatApproval),
              if (isHost) _tile(Ic.seat, 'وضع الميكروفون · ${st.maxSeats}', widget.onMode),
              if (isHost) _tile(st.isPrivate ? Ic.lock : Ic.unlock, st.isPrivate ? 'الغرفة مقفلة' : 'قفل الغرفة', widget.onPassword, on: st.isPrivate),
            ]),
            const SizedBox(height: 14),
            _section('طرق التفاعل', [
              _tile(Ic.game, 'الألعاب', () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(roomId: widget.roomId))); }),
              _tile(Ic.trophy, 'لوحة النتيجة', widget.onScoreboard),
              if (isHost && st.pk == null) _tile(Ic.bolt, 'تحدّي PK', widget.onPk),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: _wideBtn('مغادرة الغرفة', Ic.leave, widget.onClosed)),
              if (isHost) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: _wideBtn('إغلاق الغرفة', Ic.power, () async {
                    try {
                      await Api.i.post('/rooms/${widget.roomId}/close');
                      widget.onClosed();
                    } on ApiException catch (e) {
                      if (mounted) toast(context, e.message);
                    }
                  }, color: C.red),
                ),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}


/// خلفية سمة الغرفة: صورة من مستودع الأصول مع تعتيم للحفاظ على وضوح النص.
class _ThemeBackdrop extends StatefulWidget {
  final String themeId;
  const _ThemeBackdrop({required this.themeId});
  @override
  State<_ThemeBackdrop> createState() => _ThemeBackdropState();
}

class _ThemeBackdropState extends State<_ThemeBackdrop> {
  String? _url;
  Future<Uint8List>? _bytes;
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Catalog.rev,
      builder: (_, __, ___) {
        final themeId = widget.themeId;
        final url = Catalog.themeImage(themeId);
        if (url != _url) {
          _url = url;
          _bytes = url == null || isBuiltInTheme(themeId) ? null : RemoteAssets.bytes(url);
        }
        if (isBuiltInTheme(themeId)) {
          return Stack(fit: StackFit.expand, children: [
            RoomBackground(themeId: themeId),
            Container(color: C.ink.withValues(alpha: .28)),
          ]);
        }
        if (url == null) return const SizedBox.shrink();
        return FutureBuilder<Uint8List>(
          future: _bytes,
          builder: (_, snap) {
            if (!snap.hasData) return const SizedBox.shrink();
            return Stack(fit: StackFit.expand, children: [
              Image.memory(snap.data!, fit: BoxFit.cover, gaplessPlayback: true),
              Container(color: C.ink.withValues(alpha: .55)),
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
          Text('خلفية الغرفة', style: kufi(17)),
          const SizedBox(height: 12),
          Flexible(
            child: GridView.count(
              shrinkWrap: true, crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .72,
              children: [
                _tile(context, null, 'بدون', null),
                for (final t in items) _tile(context, t.key, t.value, t.key),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _tile(BuildContext context, String? id, String label, String? bg) {
    final on = current == id;
    return GestureDetector(
      onTap: () => _set(context, id),
      child: Column(children: [
        Expanded(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: C.surface2,
              border: Border.all(color: on ? C.amber : Colors.transparent, width: 2),
            ),
            child: bg != null && isBuiltInTheme(bg) ? RoomBackground(themeId: bg, detail: 0) : const Center(child: Icon(Icons.block_rounded, color: C.muted)),
          ),
        ),
        const SizedBox(height: 5),
        Text(label, maxLines: 1, style: plex(12, w: FontWeight.w500, color: on ? C.amber : C.cream)),
      ]),
    );
  }
}


/// أوضاع الميكروفون: عدد المقاعد الكلي (شاملاً المضيف).
const kSeatModes = <int>[2, 5, 8, 9, 12, 15, 20];

class SeatModePicker extends StatelessWidget {
  final int current;
  final ValueChanged<int> onPick;
  const SeatModePicker({super.key, required this.current, required this.onPick});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final n in kSeatModes)
          GestureDetector(
            onTap: () => onPick(n),
            child: Container(
              width: 64,
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: current == n ? C.amber : C.surface2, borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                Text('$n', style: plex(17, w: FontWeight.w800, color: current == n ? C.onAmber : C.cream)),
                Text('مقعد', style: plex(10.5, color: current == n ? C.onAmber : C.muted)),
              ]),
            ),
          ),
      ]);
}
