import 'dart:async';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'explore_screen.dart';
import 'games_hub_screen.dart';
import 'room_backgrounds.dart';
import 'room_screen.dart';
import 'widgets.dart';

const _countries = <MapEntry<String, String>>[
  MapEntry('YE', 'اليمن'),
  MapEntry('EG', 'مصر'),
  MapEntry('IQ', 'العراق'),
  MapEntry('AE', 'الإمارات'),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0; // 0 شعبي، 1 متعلق (المتابَعون)، 2 المجاورون (دولتي)
  String? chip; // رمز الدولة أو null = رائج
  bool searching = false;
  final searchCtl = TextEditingController();
  List<RoomSummary>? rooms;
  List<PromoBanner> banners = const [];
  String? error;
  bool loading = true;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    searchCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final selectedTab = tab;
    final selectedChip = chip;
    setState(() { loading = true; error = null; });
    try {
      String path = '/rooms';
      if (selectedTab == 1) {
        path = '/rooms?scope=following';
      } else if (selectedTab == 2) {
        final uid = FirebaseAuth.instance.currentUser!.uid;
        final me = await Profiles.get(uid);
        if (me.country == null) throw ApiException(0, 'no_country');
        path = '/rooms?country=${me.country}';
      } else if (selectedChip != null) {
        path = '/rooms?country=$selectedChip';
      }
      final r = await Api.i.get(path) as Map;
      final list = (r['rooms'] as List).map((e) => RoomSummary.fromJson(e as Map)).toList();
      List<PromoBanner> bs = banners;
      if (selectedTab == 0 && selectedChip == null) {
        try {
          final b = await Api.i.get('/banners') as Map;
          bs = (b['banners'] as List).map((e) => PromoBanner.fromJson(e as Map)).toList();
        } catch (_) {}
      }
      if (!mounted || generation != _loadGeneration) return;
      setState(() { rooms = list; banners = bs; loading = false; });
    } on ApiException catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        error = e.code == 'no_country' ? 'حدّد دولتك في ملفك الشخصي لعرض غرف المجاورين' : e.message;
        loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        error = 'تعذّر تحميل الغرف، حاول مجدداً';
        loading = false;
      });
    }
  }

  Widget _topTab(int i, String label) {
    final on = tab == i;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (tab == i) return;
        setState(() { tab = i; chip = null; });
        _load();
      },
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: kufi(on ? 25 : 19, w: on ? FontWeight.w800 : FontWeight.w500, color: on ? Y.ink : Y.muted, height: 1.25)),
          const SizedBox(height: 2),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: on ? 16 : 0, height: 4,
            decoration: BoxDecoration(color: Y.ink, borderRadius: BorderRadius.circular(2)),
          ),
        ]),
      ),
    );
  }

  Widget _chip(String label, bool on, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsetsDirectional.only(end: 8),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? Y.mint : Y.card,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: on ? Y.mint : Y.line),
          ),
          child: Text(label, style: plex(13, w: FontWeight.w600, color: on ? Y.onMint : Y.sub)),
        ),
      );

  Widget _iconBtn(IconData i, VoidCallback onTap, {bool filled = false}) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 42, height: 42,
          margin: const EdgeInsetsDirectional.only(start: 10),
          decoration: BoxDecoration(
            color: filled ? Y.mint : Colors.white.withValues(alpha: .7),
            borderRadius: BorderRadius.circular(14),
            boxShadow: filled ? [BoxShadow(color: Y.mint.withValues(alpha: .45), blurRadius: 10, offset: const Offset(0, 4))] : null,
          ),
          child: Icon(i, size: 24, color: filled ? Colors.white : Y.ink),
        ),
      );

  static const _topics = <String>['عشوائي', 'دردشة', 'شعر', 'موسيقى', 'ألعاب', 'قصص', 'تعارف', 'قرآن'];

  /// زر المنزل: إن كانت لك غرفة مفتوحة يدخلها مباشرة، وإلا تُفتح نافذة الإنشاء.
  Future<void> _myRoom() async {
    try {
      final r = await Api.i.get('/me/room') as Map;
      final room = r['room'] as Map?;
      if (room != null) {
        if (!mounted) return;
        await Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(roomId: room['id'] as String, title: room['title'] as String)));
        _load();
        return;
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
      return;
    }
    // لا غرفة مفتوحة: إن كانت لك إعدادات محفوظة تُفتح غرفتك بها مباشرة دون نافذة إنشاء
    try {
      final r = await Api.i.get('/me/room-profile') as Map;
      final pf = r['profile'] as Map?;
      if (pf != null) {
        final t = pf['topic'] as String?;
        final made = await Api.i.post('/rooms', body: {
          'title': pf['title'],
          if (t != null) 'topic': t,
        }) as Map;
        if (!mounted) return;
        await Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(roomId: made['id'] as String, title: pf['title'] as String)));
        _load();
        return;
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
      return;
    }
    await _create();
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final pass = TextEditingController();
    String? topic;
    // آخر إعدادات حفظتها لغرفتك (الاسم والتصنيف؛ والوضع والصورة والخلفية والأقفال تُستعاد تلقائياً)
    try {
      final r = await Api.i.get('/me/room-profile') as Map;
      final pf = r['profile'] as Map?;
      if (pf != null) {
        title.text = (pf['title'] ?? '') as String;
        final t = pf['topic'] as String?;
        if (t != null && _topics.contains(t)) topic = t;
      }
    } catch (_) {}
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: C.surface,
          title: Text('غرفة جديدة', style: kufi(17)),
          content: StatefulBuilder(
            builder: (ctx, setD) => SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(controller: title, maxLength: 40, style: plex(14), decoration: InputDecoration(hintText: 'اسم الغرفة', hintStyle: plex(14, color: C.muted))),
                TextField(controller: pass, obscureText: true, style: plex(14), decoration: InputDecoration(hintText: 'كلمة مرور (اختياري)', hintStyle: plex(14, color: C.muted))),
                const SizedBox(height: 14),
                Text('التصنيف', style: plex(12.5, color: C.muted)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final t in _topics)
                    GestureDetector(
                      onTap: () => setD(() => topic = topic == t ? null : t),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: topic == t ? C.amber : C.surface2,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(t, style: plex(12.5, w: FontWeight.w600, color: topic == t ? C.onAmber : C.cream)),
                      ),
                    ),
                ]),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء', style: plex(14, color: C.muted))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('إنشاء', style: plex(14, w: FontWeight.w600, color: C.amber))),
          ],
        ),
      ),
    );
    if (ok != true || title.text.trim().length < 2) return;
    try {
      final r = await Api.i.post('/rooms', body: {
        'title': title.text.trim(),
        if (topic != null) 'topic': topic,
        if (pass.text.isNotEmpty) 'password': pass.text,
      }) as Map;
      if (!mounted) return;
      final id = r['id'] as String;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(roomId: id, title: title.text.trim(), password: pass.text.isEmpty ? null : pass.text)));
      _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = searchCtl.text.trim();
    final shown = (rooms ?? const <RoomSummary>[]).where((r) => q.isEmpty || r.title.contains(q)).toList();
    return Container(
      decoration: const BoxDecoration(gradient: Y.pageGradient),
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: searching
                ? Row(children: [
                    Expanded(
                      child: Container(
                        height: 42,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .85), borderRadius: BorderRadius.circular(21)),
                        child: Row(children: [
                          const Icon(Icons.search_rounded, color: Y.muted, size: 22),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: searchCtl,
                              autofocus: true,
                              onChanged: (_) => setState(() {}),
                              style: plex(14, color: Y.ink),
                              cursorColor: Y.mint,
                              decoration: InputDecoration(border: InputBorder.none, hintText: 'ابحث عن غرفة', hintStyle: plex(14, color: Y.muted)),
                            ),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: () => setState(() { searching = false; searchCtl.clear(); }),
                      child: Text('إلغاء', style: plex(14, w: FontWeight.w600, color: Y.sub)),
                    ),
                  ])
                : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    _topTab(1, 'متعلق'),
                    _topTab(0, 'شعبي'),
                    _topTab(2, 'المجاورون'),
                    const Spacer(),
                    _iconBtn(Icons.search_rounded, () => setState(() => searching = true)),
                    _iconBtn(Icons.home_rounded, _myRoom, filled: true),
                  ]),
          ),
          Expanded(
            child: RefreshIndicator(
              color: Y.mint,
              backgroundColor: Y.card,
              onRefresh: _load,
              child: _body(shown),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _body(List<RoomSummary> shown) {
    if (loading) return const Center(child: CircularProgressIndicator(color: Y.mint));
    if (error != null) {
      return ListView(children: [
        SizedBox(
          height: 300,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(error!, textAlign: TextAlign.center, style: plex(14, color: Y.sub)),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: _load,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                  decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(16)),
                  child: Text('إعادة المحاولة', style: plex(13.5, w: FontWeight.w700, color: Y.onMint)),
                ),
              ),
            ]),
          ),
        ),
      ]);
    }
    final side = (MediaQuery.of(context).size.width - 32 - 12) / 2;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), children: [
      if (tab == 0 && banners.isNotEmpty && !searching) _BannerCarousel(banners: banners, builder: _banner),
      if (tab == 0 && !searching) _shortcuts(),
      if (tab == 0 && !searching) ...[
        SizedBox(
          height: 34,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            _chip('رائج', chip == null, () { setState(() => chip = null); _load(); }),
            for (final c in _countries) _chip(c.value, chip == c.key, () { setState(() => chip = c.key); _load(); }),
          ]),
        ),
        const SizedBox(height: 14),
      ],
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 80),
          child: Column(children: [
            Text(searching ? 'لا توجد غرف مطابقة للبحث' : tab == 1 ? 'لا توجد غرف لمن تتابعهم الآن' : 'لا توجد غرف مفتوحة الآن', style: plex(14, color: Y.muted)),
            if (!searching)
              TextButton.icon(onPressed: _myRoom, icon: const Icon(Icons.home_rounded), label: const Text('غرفتي')),
          ]),
        )
      else
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 10, mainAxisExtent: side + 38,
          ),
          itemCount: shown.length,
          itemBuilder: (_, i) => _RoomCard(room: shown[i], side: side, onClose: _load),
        ),
    ]);
  }

  Widget _shortcut(IconData icon, String label, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .75), borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              Icon(icon, size: 24, color: Y.ink),
              const SizedBox(height: 4),
              Text(label, style: plex(12, w: FontWeight.w600, color: Y.ink)),
            ]),
          ),
        ),
      );

  Widget _shortcuts() => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          _shortcut(Icons.sports_esports_rounded, 'الألعاب', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GamesHubScreen()))),
          _shortcut(Icons.emoji_events_rounded, 'المتصدرون', () => Navigator.push(context, MaterialPageRoute(builder: (_) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(backgroundColor: C.ink, appBar: AppBar(backgroundColor: C.ink, elevation: 0, iconTheme: const IconThemeData(color: C.cream), title: Text('المتصدرون', style: kufi(18))), body: const ExploreScreen()))))),
          _shortcut(Icons.campaign_rounded, 'فعاليات', _openEvents),
        ]),
      );

  void _openEvents() {
    showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الفعاليات', style: kufi(17)),
            const SizedBox(height: 10),
            if (banners.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Text('لا توجد فعاليات الآن', style: plex(13, color: C.muted)))
            else
              Flexible(child: ListView(shrinkWrap: true, children: [for (final b in banners) _banner(b)])),
          ]),
        ),
      ),
    );
  }

  Widget _banner(PromoBanner b) => Container(
        height: 120,
        margin: const EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF19D3A2), Color(0xFF1DB9C3)]),
          boxShadow: [BoxShadow(color: Y.mint.withValues(alpha: .35), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Stack(clipBehavior: Clip.none, children: [
          PositionedDirectional(
            bottom: -36, end: -30,
            child: Opacity(opacity: .28, child: const Icn(Ic.crown, size: 118, color: Colors.white, sw: 1.2)),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(b.title, style: kufi(21, w: FontWeight.w800, color: Colors.white, height: 1.35)),
            if (b.subtitle != null) ...[
              const SizedBox(height: 6),
              Text(b.subtitle!, style: plex(12.5, w: FontWeight.w500, color: Colors.white.withValues(alpha: .92))),
            ],
          ]),
        ]),
      );
}

class _RoomCard extends StatelessWidget {
  final RoomSummary room;
  final double side;
  final VoidCallback onClose;
  const _RoomCard({required this.room, required this.side, required this.onClose});

  static String _gameName(String k) => const {
        'uno': 'UNO', 'chess': 'شطرنج', 'carrom': 'كاروم', 'ludo': 'لودو', 'wheel': 'العجلة', 'cat': 'القط',
      }[k] ?? 'لعبة';

  static const _tagColors = <Color>[Color(0xFF19D3A2), Color(0xFF1DB9C3), Color(0xFFFF7A59), Color(0xFF8E7CF0)];

  @override
  Widget build(BuildContext context) {
    final g = Y.gradientFor(room.id);
    final tag = room.isPrivate ? 'خاصة' : (room.topic?.isNotEmpty == true ? room.topic! : 'مباشر');
    final tagColor = _tagColors[room.id.codeUnits.fold<int>(0, (a, b) => a + b) % _tagColors.length];
    final letter = String.fromCharCode(room.title.trim().isEmpty ? 0x645 : room.title.trim().runes.first);
    return GestureDetector(
      onTap: () async {
        String? pw;
        if (room.isPrivate) {
          final c = TextEditingController();
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                backgroundColor: C.surface,
                title: Text('غرفة خاصة', style: kufi(17)),
                content: TextField(controller: c, obscureText: true, style: plex(14), decoration: InputDecoration(hintText: 'كلمة المرور', hintStyle: plex(14, color: C.muted))),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء', style: plex(14, color: C.muted))),
                  TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('دخول', style: plex(14, w: FontWeight.w600, color: C.amber))),
                ],
              ),
            ),
          );
          if (ok != true) return;
          pw = c.text;
        }
        if (!context.mounted) return;
        await Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(roomId: room.id, title: room.title, password: pw)));
        onClose();
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: side, height: side,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: g),
            border: Border.all(color: Colors.white.withValues(alpha: .7), width: 1.5),
            boxShadow: [BoxShadow(color: g[0].withValues(alpha: .35), blurRadius: 12, offset: const Offset(0, 5))],
          ),
          child: Stack(children: [
            if (room.imageUrl != null)
              Positioned.fill(child: Image.network(room.imageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()))
            else if (isBuiltInTheme(room.themeId)) Positioned.fill(child: RoomBackground(themeId: room.themeId!, detail: 0)),
            if (room.imageUrl == null)
            Positioned(
              left: 0, right: 0, top: side * .16,
              child: room.seatedUids.isEmpty
                  ? Center(child: Text(letter, style: kufi(side * .4, w: FontWeight.w800, color: Colors.white.withValues(alpha: .4))))
                  : _Faces(uids: room.seatedUids, size: side * .3),
            ),
            // تعتيم سفلي لوضوح الشريط
            Positioned(
              left: 0, right: 0, bottom: 0, height: side * .5,
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black.withValues(alpha: .45)])),
              ),
            ),
            if (room.isPrivate)
              PositionedDirectional(
                top: 10, start: 10,
                child: Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: .35), shape: BoxShape.circle),
                  child: const Icon(Icons.lock_rounded, size: 16, color: Colors.white),
                ),
              ),
            // الجالسون على الميكروفون: صور صغيرة متراكبة
            if (room.seatedUids.isNotEmpty)
              PositionedDirectional(
                bottom: 36, start: 10,
                child: _FaceStrip(uids: room.seatedUids, total: room.seatedCount),
              ),
            if (room.gameKind != null)
              PositionedDirectional(
                top: 10, end: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: .45), borderRadius: BorderRadius.circular(10)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.sports_esports_rounded, size: 15, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(_gameName(room.gameKind!), style: plex(10.5, w: FontWeight.w700, color: Colors.white)),
                  ]),
                ),
              ),
            PositionedDirectional(
              bottom: 10, start: 12,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${room.seatedCount}', style: kufi(17, w: FontWeight.w800, color: Colors.white, height: 1.1)),
                const SizedBox(width: 5),
                const Icn(Ic.bars, size: 13, color: Y.mint, sw: 2.6),
              ]),
            ),
            PositionedDirectional(
              bottom: 9, end: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: tagColor, borderRadius: BorderRadius.circular(8)),
                child: Text(tag, maxLines: 1, style: plex(11.5, w: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(room.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(14, w: FontWeight.w600, color: Y.ink)),
        ),
      ]),
    );
  }
}

/// وجوه أصحاب المقاعد على بطاقة الغرفة (حتى 3، متراكبة). الصور تُجلب مرة وتُخزَّن.
class _Faces extends StatefulWidget {
  final List<String> uids;
  final double size;
  const _Faces({required this.uids, required this.size});
  @override
  State<_Faces> createState() => _FacesState();
}

class _FacesState extends State<_Faces> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _Faces old) {
    super.didUpdateWidget(old);
    _load();
  }

  Future<void> _load() async {
    for (final u in widget.uids.take(3)) {
      if (Profiles.peek(u) == null) {
        await Profiles.get(u);
        if (mounted) setState(() {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.uids.take(3).toList();
    final sz = widget.size;
    final step = sz * .72;
    final total = sz + step * (list.length - 1);
    return Center(
      child: SizedBox(
        width: total, height: sz,
        child: Stack(children: [
          for (var i = list.length - 1; i >= 0; i--)
            Positioned(
              left: i * step,
              child: Container(
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                child: Avatar(name: Profiles.peek(list[i])?.name ?? '', key2: list[i], size: sz - 4),
              ),
            ),
        ]),
      ),
    );
  }
}


/// لافتات الرئيسية: تتبدّل تلقائياً كل 5 ثوانٍ مع نقاط، وتسحب باليد.
class _BannerCarousel extends StatefulWidget {
  final List<PromoBanner> banners;
  final Widget Function(PromoBanner) builder;
  const _BannerCarousel({required this.banners, required this.builder});
  @override
  State<_BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<_BannerCarousel> {
  final ctl = PageController();
  Timer? t;
  int page = 0;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || widget.banners.length < 2 || !ctl.hasClients) return;
      ctl.animateToPage((page + 1) % widget.banners.length, duration: const Duration(milliseconds: 450), curve: Curves.easeOut);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.banners.length;
    return Column(children: [
      SizedBox(
        height: 134,
        child: PageView.builder(
          controller: ctl,
          itemCount: n,
          onPageChanged: (i) => setState(() => page = i),
          itemBuilder: (_, i) => widget.builder(widget.banners[i]),
        ),
      ),
      if (n > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < n; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(color: i == page ? Y.ink : Y.ink.withValues(alpha: .25), borderRadius: BorderRadius.circular(3)),
              ),
          ]),
        ),
    ]);
  }
}


/// صف صور صغيرة متراكبة لأصحاب المقاعد (حتى 6) مع دائرة «…» إن زاد العدد.
class _FaceStrip extends StatefulWidget {
  final List<String> uids;
  final int total;
  const _FaceStrip({required this.uids, required this.total});
  @override
  State<_FaceStrip> createState() => _FaceStripState();
}

class _FaceStripState extends State<_FaceStrip> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _FaceStrip old) {
    super.didUpdateWidget(old);
    _load();
  }

  Future<void> _load() async {
    for (final u in widget.uids.take(6)) {
      if (Profiles.peek(u) == null) {
        await Profiles.get(u);
        if (mounted) setState(() {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const sz = 24.0, step = 17.0;
    final list = widget.uids.take(6).toList();
    final more = widget.total > list.length;
    final n = list.length + (more ? 1 : 0);
    return SizedBox(
      width: sz + step * (n - 1),
      height: sz,
      child: Stack(children: [
        for (var i = 0; i < list.length; i++)
          PositionedDirectional(
            start: i * step,
            child: Container(
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
              child: Avatar(name: Profiles.peek(list[i])?.name ?? '', key2: list[i], size: sz),
            ),
          ),
        if (more)
          PositionedDirectional(
            start: list.length * step,
            child: Container(
              width: sz, height: sz,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.black54, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
              child: const Icon(Icons.more_horiz_rounded, size: 14, color: Colors.white),
            ),
          ),
      ]),
    );
  }
}
