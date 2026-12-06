import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/countries.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'chat_screen.dart';
import '../core/vip_styles.dart';
import 'moments_screen.dart';
import 'family_screen.dart';
import 'growth_screens.dart';
import 'widgets.dart';

/// ملف مستخدم آخر: بيانات حقيقية فقط (Firestore للاسم والنبذة والدولة، والخادم للمستويات والمتابعة).
class PublicProfileScreen extends StatefulWidget {
  final String uid;
  const PublicProfileScreen({super.key, required this.uid});
  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  final me = FirebaseAuth.instance.currentUser!.uid;
  String name = '', username = '', bio = '';
  String? country, frame;
  List<String> interests = [];
  Map? family;
  int tab = 0;
  int followers = 0, following = 0, visitors = 0, friends = 0;
  bool iFollow = false, loading = true, busy = false;
  LevelInfo? wealth, charm;
  List<String> photos = [];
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
      username = (m['username'] ?? '') as String;
      bio = (m['bio'] ?? '') as String;
      country = m['country'] as String?;
      interests = ((m['interests'] ?? const []) as List).whereType<String>().toList();
      final lv = await Api.i.get('/users/${widget.uid}/levels') as Map;
      final so = await Api.i.get('/users/${widget.uid}/social') as Map;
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

  Widget _cover() {
    final vs = VipStyles.peek(widget.uid);
    final decor = vs != null && (vs.has('profile_decor') || vs.has('profile_effect'));
    final hideCountry = vs != null && vs.has('hide_country');
    return SizedBox(
      height: 250,
      child: Stack(fit: StackFit.expand, children: [
        if (photos.isNotEmpty)
          Image.network(photos.first, fit: BoxFit.cover, cacheWidth: 900, errorBuilder: (_, __, ___) => const DecoratedBox(decoration: BoxDecoration(gradient: Y.pageGradient)))
        else
          const DecoratedBox(decoration: BoxDecoration(gradient: Y.pageGradient)),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33000000), Color(0x00000000), Color(0x99000000)]),
          ),
        ),
        PositionedDirectional(
          start: 18, end: 18, bottom: 16,
          child: Row(children: [
            Container(
              padding: decor ? const EdgeInsets.all(3) : EdgeInsets.zero,
              decoration: decor ? const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFF6E3B4), Color(0xFFC79A3E), Color(0xFFF6E3B4)])) : null,
              child: Avatar(name: name, key2: widget.uid, size: 64, frame: frame, frameUrl: vs?.frameUrl),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Flexible(child: Text(name, style: kufi(22, color: vs?.nameColor ?? Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  if (vs != null && vs.has('vip_icon')) ...[const SizedBox(width: 8), VipTag(vs.level)],
                ]),
                const SizedBox(height: 4),
                Text('ID:$username${!hideCountry && country != null && kCountries[country] != null ? '  ·  ${kCountries[country]}' : ''}',
                    style: plex(12.5, color: Colors.white70)),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final self = widget.uid == me;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          actions: [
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
                    _cover(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [_stat('$visitors', 'الزوار'), _stat('$friends', 'أصدقاء'), _stat('$following', 'تمت المتابعة'), _stat('$followers', 'المعجبون')]),
                        const SizedBox(height: 16),
                        Row(children: [
                          for (final e in const ['ملف التعريف', 'تألق', 'لحظات'].asMap().entries)
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => tab = e.key),
                                behavior: HitTestBehavior.opaque,
                                child: Column(children: [
                                  Text(e.value, style: plex(15, w: tab == e.key ? FontWeight.w800 : FontWeight.w500, color: tab == e.key ? Y.ink : Y.muted)),
                                  const SizedBox(height: 6),
                                  Container(width: 26, height: 3, decoration: BoxDecoration(color: tab == e.key ? Y.mint : Colors.transparent, borderRadius: BorderRadius.circular(2))),
                                ]),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 14),
                        if (tab == 1)
                          Row(children: [
                            _lvl('مستوى الثروة', wealth?.level ?? 1, Y.mint),
                            const SizedBox(width: 10),
                            _lvl('مستوى الجاذبية', charm?.level ?? 1, Y.pink),
                          ]),
                        if (tab == 2) MomentsList(uid: widget.uid),
                        if (tab == 0) ...[
                        if (bio.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
                            child: Text(bio, style: plex(14, color: Y.ink, height: 1.6)),
                          ),
                        ],
                        if (family != null) ...[
                          const SizedBox(height: 14),
                          GestureDetector(
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FamilyDetailScreen(id: family!['id'] as String))),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text(family!['emblem'] as String, style: const TextStyle(fontSize: 20)),
                                const SizedBox(width: 8),
                                Text('عائلة ${family!['name']}', style: plex(13.5, w: FontWeight.w600, color: Y.ink)),
                              ]),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        BadgesStrip(uid: widget.uid),
                        if (interests.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            for (final t in interests)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
                                child: Text(t, style: plex(13, color: Y.ink)),
                              ),
                          ]),
                        ],
                        if (photos.length > 1) ...[
                          const SizedBox(height: 14),
                          SizedBox(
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
                          ),
                        ],
                        ],
                        if (!self) ...[
                          const SizedBox(height: 22),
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
