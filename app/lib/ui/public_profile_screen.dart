import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/countries.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'chat_screen.dart';
import 'edit_profile_screen.dart';
import '../core/vip_styles.dart';
import 'vip_skins.dart';
import 'moments_screen.dart';
import 'family_screen.dart';
import 'growth_screens.dart';
import 'widgets.dart';
import 'store_effects.dart';

/// ملف مستخدم آخر: بيانات حقيقية فقط (Firestore للاسم والنبذة والدولة، والخادم للمستويات والمتابعة).
class PublicProfileScreen extends StatefulWidget {
  final String uid;
  const PublicProfileScreen({super.key, required this.uid});
  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  final me = FirebaseAuth.instance.currentUser!.uid;
  String name = '', publicId = '', bio = '';
  String? country, frame;
  List<String> interests = [];
  Map? family;
  int tab = 0;
  int followers = 0, following = 0, visitors = 0, friends = 0;
  bool iFollow = false, loading = true, busy = false;
  LevelInfo? wealth, charm;
  List<String> photos = [];
  List<StoreEffect> _storeEffects = [];
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final d = await FirebaseFirestore.instance.collection('users').doc(widget.uid).get();
      final m = d.data();
      if (m == null) throw ApiException(404, 'user_not_found');
      name = (m['displayName'] ?? '') as String;
      bio = (m['bio'] ?? '') as String;
      country = m['country'] as String?;
      interests = ((m['interests'] ?? const []) as List).whereType<String>().toList();
      final lv = await Api.i.get('/users/${widget.uid}/levels') as Map;
      final so = await Api.i.get('/users/${widget.uid}/social') as Map;
      publicId = so['publicId']?.toString() ?? '';
      try {
        final ph = await Api.i.get('/users/${widget.uid}/photos') as Map;
        photos = (ph['photos'] as List).map((e) => (e as Map)['url'] as String).toList();
      } catch (_) {}
      Profiles.invalidate(widget.uid);
      await Profiles.get(widget.uid);
      VipStyles.invalidate(widget.uid);
      await VipStyles.prefetch([widget.uid]);
      Map? fam;
      try {
        fam = (await Api.i.get('/users/${widget.uid}/family') as Map)['family'] as Map?;
      } catch (_) {}
      var vis = 0, fr = 0;
      try {
        final st = await Api.i.get('/users/${widget.uid}/stats') as Map;
        vis = (st['visitors'] as num).toInt();
        fr = (st['friends'] as num).toInt();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        family = fam;
        visitors = vis;
        friends = fr;
        wealth = LevelInfo.fromJson(lv['wealth'] as Map);
        charm = LevelInfo.fromJson(lv['charm'] as Map);
        followers = (so['followers'] as num).toInt();
        following = (so['followingCount'] as num).toInt();
        iFollow = (so['iFollow'] ?? false) as bool;
        frame = so['frame'] as String?;
        _storeEffects = StoreEffect.decode(so['effects']);
        loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() { error = e.code == 'user_not_found' ? 'المستخدم غير موجود' : e.message; loading = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'تعذّر تحميل الملف الشخصي'; loading = false; });
    }
  }

  Future<void> _toggleFollow() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (iFollow) {
        await Api.i.delete('/follows/${widget.uid}');
      } else {
        await Api.i.put('/follows/${widget.uid}');
      }
      if (mounted) setState(() { iFollow = !iFollow; followers += iFollow ? 1 : -1; });
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _block() async {
    try {
      await Api.i.put('/dm-blocks/${widget.uid}');
      if (mounted) toast(context, 'تم حظر المراسلة');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Widget _stat(String v, String label) => Expanded(
        child: Column(children: [
          Text(v, style: kufi(22, color: Y.ink)),
          const SizedBox(height: 3),
          Text(label, style: plex(12.5, color: Y.muted)),
        ]),
      );

  Widget _lvl(String label, int n, Color bg) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(label, style: plex(13.5, w: FontWeight.w600, color: Y.ink)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
              child: Text('$n', style: plex(13, w: FontWeight.w800, color: Colors.white)),
            ),
          ]),
        ),
      );

  Widget _btn(String label, IconData icon, VoidCallback onTap, {bool filled = true}) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: filled ? Y.mint : Y.card,
              borderRadius: BorderRadius.circular(26),
              border: filled ? null : Border.all(color: Y.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 20, color: filled ? Colors.white : Y.ink),
              const SizedBox(width: 6),
              Text(label, style: plex(15, w: FontWeight.w700, color: filled ? Colors.white : Y.ink)),
            ]),
          ),
        ),
      );

  Future<void> _edit() async {
    final ok = await Navigator.push(context, MaterialPageRoute(builder: (_) => const EditProfileScreen()));
    if (ok == true) _load();
  }

  Widget _chip(Widget child, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(11)),
        child: child,
      );

  /// الغلاف: صورة كبيرة بعرض الشاشة (كما في YoHo) مع الصورة الشخصية والاسم والمستويات والمعرّف فوقها،
  /// وتنتهي بحافة بيضاء مستديرة تبدأ منها اللوحة السفلية.
  Widget _cover(double h) {
    final vs = VipStyles.peek(widget.uid);
    final card = _storeEffects.where((e) => e.kind == 'card').firstOrNull?.url;
    final badges = _storeEffects.where((e) => e.kind == 'ring' || e.kind == 'title');
    final hideCountry = vs != null && vs.has('hide_country');
    final cname = !hideCountry && country != null ? kCountries[country] : null;
    return SizedBox(
      height: h,
      child: Stack(fit: StackFit.expand, children: [
        if (card != null)
          StoreCardBackdrop(url: card)
        else if (vs!=null && vs.has('animated_cover'))
          VipBackdrop(vs)
        else if (photos.isNotEmpty)
          Image.network(photos.first, fit: BoxFit.cover, cacheWidth: 1000, errorBuilder: (_, __, ___) => const DecoratedBox(decoration: BoxDecoration(gradient: Y.pageGradient)))
        else
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF19D3A2), Color(0xFF1DB9C3)]))),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x55000000), Color(0x00000000), Color(0x00000000), Color(0xAA000000)], stops: [0, .25, .6, 1]),
          ),
        ),
        PositionedDirectional(
          start: 18, end: 18, bottom: 40,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
              child: Avatar(name: name, key2: widget.uid, size: 84, frame: frame, frameUrl: vs?.frameUrl),
            ),
            SizedBox(height: vs?.frameUrl!=null || frame!=null ? 28 : 10),
            Row(children: [
              Flexible(child: VipName(name,vs,kufi(27,color:Colors.white),decorated:vs?.has('profile_decor')!=true)),
            ]),
            if (vs!=null && vs.has('profile_decor')) VipDecoration(vs),
            if (badges.isNotEmpty) ...[
              const SizedBox(height: 5),
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final effect in badges) StoreEffectBadge(effect: effect),
              ]),
            ],
            const SizedBox(height: 6),
            Row(children: [
              _chip(Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${wealth?.level ?? 1}', style: plex(12, w: FontWeight.w800, color: Colors.white)),
                const SizedBox(width: 3),
                const Icon(Icons.star_rounded, size: 13, color: Colors.white),
              ]), Y.mint),
              const SizedBox(width: 6),
              _chip(Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.favorite_rounded, size: 12, color: Colors.white),
                const SizedBox(width: 3),
                Text('${charm?.level ?? 1}', style: plex(12, w: FontWeight.w800, color: Colors.white)),
              ]), Y.pink),
              if (vs != null && vs.has('vip_icon')) ...[const SizedBox(width: 6), VipTag(vs.level)],
            ]),
            const SizedBox(height: 8),
            Row(children: [
              GestureDetector(
                onTap: () {
                  if (publicId.isEmpty) return;
                  Clipboard.setData(ClipboardData(text: publicId));
                  toast(context, 'تم نسخ المعرّف');
                },
                behavior: HitTestBehavior.opaque,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(publicId.isEmpty ? 'ID: —' : 'ID: $publicId', textDirection: TextDirection.ltr, style: plex(13, color: vs?.idColor ?? Colors.white)),
                  const SizedBox(width: 5),
                  const Icon(Icons.copy_rounded, size: 15, color: Colors.white),
                ]),
              ),
              if (cname != null) Text('   |   $cname', style: plex(12.5, color: Colors.white)),
              Text('   |   المشجعون: $followers', style: plex(12.5, color: Colors.white)),
            ]),
          ]),
        ),
        Positioned(
          left: 0, right: 0, bottom: -1,
          child: Container(
            height: 28,
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          ),
        ),
      ]),
    );
  }

  Widget _section(String title, String? action, Widget child, {VoidCallback? onAction}) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(title, style: kufi(16, color: Y.ink)),
            const Spacer(),
            if (action != null)
              GestureDetector(
                onTap: onAction,
                behavior: HitTestBehavior.opaque,
                child: Row(children: [Text(action, style: plex(12.5, color: Y.muted)), const Icon(Icons.chevron_left_rounded, size: 18, color: Y.muted)]),
              ),
          ]),
          const SizedBox(height: 10),
          child,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final self = widget.uid == me;
    final coverH = (MediaQuery.of(context).size.height * .48).clamp(320.0, 460.0);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text(name, style: kufi(17, color: Colors.white)),
          actions: [
            if (self && !loading && error == null)
              IconButton(onPressed: _edit, icon: const Icon(Icons.edit_outlined, color: Colors.white)),
            if (!self && !loading && error == null)
              PopupMenuButton<String>(
                color: Colors.white,
                onSelected: (v) { if (v == 'block') _block(); },
                itemBuilder: (_) => [PopupMenuItem(value: 'block', child: Text('حظر المراسلة', style: plex(13.5, color: Y.ink)))],
              ),
          ],
        ),
        body: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: _load)
                : ListView(padding: EdgeInsets.zero, children: [
                    _cover(coverH),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(bio.isNotEmpty ? bio : 'لا توقيع الآن', style: plex(13.5, color: Y.muted, height: 1.5)),
                        const SizedBox(height: 14),
                        Row(children: [
                          for (final e in const ['ملف التعريف', 'تألق', 'لحظات'].asMap().entries)
                            GestureDetector(
                              onTap: () => setState(() => tab = e.key),
                              behavior: HitTestBehavior.opaque,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(end: 26),
                                child: Column(children: [
                                  Text(e.value, style: plex(16, w: tab == e.key ? FontWeight.w800 : FontWeight.w500, color: tab == e.key ? Y.ink : Y.muted)),
                                  const SizedBox(height: 6),
                                  Container(width: 22, height: 3.5, decoration: BoxDecoration(color: tab == e.key ? Y.mint : Colors.transparent, borderRadius: BorderRadius.circular(2))),
                                ]),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 18),
                        if (tab == 0) ...[
                          Row(children: [_stat('$visitors', 'الزوار'), _stat('$friends', 'أصدقاء'), _stat('$following', 'تمت المتابعة'), _stat('$followers', 'المعجبون')]),
                          const SizedBox(height: 18),
                          if (family != null)
                            _section('العائلة', null, GestureDetector(
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FamilyDetailScreen(id: family!['id'] as String))),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(color: Y.bg, borderRadius: BorderRadius.circular(16)),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text(family!['emblem'] as String, style: const TextStyle(fontSize: 20)),
                                  const SizedBox(width: 8),
                                  Text('عائلة ${family!['name']}', style: plex(13.5, w: FontWeight.w600, color: Y.ink)),
                                ]),
                              ),
                            )),
                          if (interests.isNotEmpty)
                            _section('الاهتمامات', null, Wrap(spacing: 8, runSpacing: 8, children: [
                              for (final t in interests)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(color: Y.bg, borderRadius: BorderRadius.circular(16)),
                                  child: Text(t, style: plex(13, color: Y.ink)),
                                ),
                            ])),
                          if (photos.length > 1)
                            _section('الصور', null, SizedBox(
                              height: 92,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: photos.length - 1,
                                separatorBuilder: (_, __) => const SizedBox(width: 8),
                                itemBuilder: (_, i) => ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.network(photos[i + 1], width: 92, height: 92, fit: BoxFit.cover, cacheWidth: 300, errorBuilder: (_, __, ___) => const SizedBox(width: 92, height: 92)),
                                ),
                              ),
                            )),
                        ],
                        if (tab == 1) ...[
                          _section('المستويات', null, Row(children: [
                            _lvl('مستوى الثروة', wealth?.level ?? 1, Y.mint),
                            const SizedBox(width: 10),
                            _lvl('مستوى الجاذبية', charm?.level ?? 1, Y.pink),
                          ])),
                          _section('الشارات', 'رؤية الكل', BadgesStrip(uid: widget.uid)),
                        ],
                        if (tab == 2) MomentsList(uid: widget.uid),
                        if (!self) ...[
                          const SizedBox(height: 10),
                          Row(children: [
                            _btn(iFollow ? 'تمت المتابعة' : 'متابعة', iFollow ? Icons.check_rounded : Icons.add_rounded, _toggleFollow, filled: !iFollow),
                            const SizedBox(width: 10),
                            _btn('مراسلة', Icons.chat_bubble_outline_rounded, () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(peerUid: widget.uid, peerName: name))), filled: iFollow),
                          ]),
                        ],
                      ]),
                    ),
                  ]),
      ),
    );
  }
}
