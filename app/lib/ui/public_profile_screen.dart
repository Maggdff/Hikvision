import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/countries.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'chat_screen.dart';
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
      final lv = await Api.i.get('/users/${widget.uid}/levels') as Map;
      final so = await Api.i.get('/users/${widget.uid}/social') as Map;
      try {
        final ph = await Api.i.get('/users/${widget.uid}/photos') as Map;
        photos = (ph['photos'] as List).map((e) => (e as Map)['url'] as String).toList();
      } catch (_) {}
      Profiles.invalidate(widget.uid);
      await Profiles.get(widget.uid);
      var vis = 0, fr = 0;
      try {
        final st = await Api.i.get('/users/${widget.uid}/stats') as Map;
        vis = (st['visitors'] as num).toInt();
        fr = (st['friends'] as num).toInt();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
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
          Text(v, style: kufi(20, color: C.ink)),
          const SizedBox(height: 3),
          Text(label, style: plex(11.5, color: C.paperMuted)),
        ]),
      );

  Widget _lvl(String label, int n) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.paperLine)),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(label, style: plex(13.5, w: FontWeight.w500, color: C.ink)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(6)),
              child: Text('$n', style: plex(11, w: FontWeight.w600, color: C.amber)),
            ),
          ]),
        ),
      );

  Widget _btn(String label, VoidCallback onTap, {bool filled = true}) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: filled ? C.amber : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: filled ? null : Border.all(color: C.paperLine),
            ),
            child: Text(label, style: plex(14.5, w: FontWeight.w600, color: filled ? C.onAmber : C.ink)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final self = widget.uid == me;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: C.paper,
        appBar: AppBar(
          backgroundColor: C.paper,
          elevation: 0,
          iconTheme: const IconThemeData(color: C.ink),
          actions: [
            if (!self && !loading && error == null)
              PopupMenuButton<String>(
                color: Colors.white,
                onSelected: (v) { if (v == 'block') _block(); },
                itemBuilder: (_) => [PopupMenuItem(value: 'block', child: Text('حظر المراسلة', style: plex(13.5, color: C.ink)))],
              ),
          ],
        ),
        body: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: _load)
                : ListView(padding: const EdgeInsets.fromLTRB(18, 4, 18, 24), children: [
                    Row(children: [
                      Padding(padding: const EdgeInsets.all(14), child: Avatar(name: name, key2: widget.uid, size: 84, frame: frame)),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(name, style: kufi(21, color: C.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 4),
                          Text('@$username${country != null && kCountries[country] != null ? '  ·  ${kCountries[country]}' : ''}',
                              style: plex(12.5, color: C.paperMuted)),
                        ]),
                      ),
                    ]),
                    if (bio.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(bio, style: plex(13.5, color: C.ink, height: 1.6)),
                    ],
                    if (photos.length > 1) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 92,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: photos.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) => ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.network(photos[i], width: 92, height: 92, fit: BoxFit.cover, cacheWidth: 300, errorBuilder: (_, __, ___) => const SizedBox(width: 92, height: 92)),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(children: [_stat('$visitors', 'زوّار'), _stat('$friends', 'أصدقاء'), _stat('$following', 'تمت المتابعة'), _stat('$followers', 'المعجبون')]),
                    const SizedBox(height: 22),
                    Row(children: [
                      _lvl('مستوى الثروة', wealth?.level ?? 1),
                      const SizedBox(width: 10),
                      _lvl('مستوى الجاذبية', charm?.level ?? 1),
                    ]),
                    if (!self) ...[
                      const SizedBox(height: 22),
                      Row(children: [
                        _btn(iFollow ? 'تمت المتابعة' : 'متابعة', _toggleFollow, filled: !iFollow),
                        const SizedBox(width: 10),
                        _btn('مراسلة', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(peerUid: widget.uid, peerName: name))), filled: iFollow),
                      ]),
                    ],
                  ]),
      ),
    );
  }
}
