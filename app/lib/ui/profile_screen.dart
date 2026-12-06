import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'admin_catalog_screen.dart';
import 'edit_profile_screen.dart';
import 'games_hub_screen.dart';
import 'moments_screen.dart';
import 'store_screen.dart';
import 'tasks_screen.dart';
import 'family_screen.dart';
import 'growth_screens.dart';
import 'my_look_screen.dart';
import 'invite_screen.dart';
import 'vip_screen.dart';
import 'widgets.dart';

/// شاشة "أنا" بتصميم Majlis الفاتح. تعرض بيانات حقيقية فقط.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  String name = '', username = '';
  int? balance, followers, following, visitors, friends;
  LevelInfo? wealth, charm;
  String? frame;
  bool isAdmin = false;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final d = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final m = d.data();
      name = (m?['displayName'] ?? '') as String;
      username = (m?['username'] ?? '') as String;
      Profiles.invalidate(uid);
      await Profiles.get(uid);
      final w = await Api.i.get('/wallet') as Map;
      final lv = await Api.i.get('/levels') as Map;
      final so = await Api.i.get('/users/$uid/social') as Map;
      final me = await Api.i.get('/me') as Map;
      final st = await Api.i.get('/users/$uid/stats') as Map;
      if (!mounted) return;
      setState(() {
        balance = (w['balance'] as num).toInt();
        wealth = LevelInfo.fromJson(lv['wealth'] as Map);
        charm = LevelInfo.fromJson(lv['charm'] as Map);
        visitors = (st['visitors'] as num).toInt();
        friends = (st['friends'] as num).toInt();
        followers = (so['followers'] as num).toInt();
        following = (so['followingCount'] as num).toInt();
        frame = me['frame'] as String?;
        isAdmin = (me['isAdmin'] ?? false) as bool;
        loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() { error = e.message; loading = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'تعذّر تحميل الملف الشخصي'; loading = false; });
    }
  }

  /// منح عملات تجريبية لحسابي عبر مسار المنح الإداري الموجود (يمرّ بالدفتر ويتطلب ADMIN_UIDS).
  Future<void> _testCoins() async {
    try {
      final r = await Api.i.post('/admin/grants',
          body: {'uid': uid, 'amount': 50000, 'reason': 'عملات تجريبية للاختبار'}, idemKey: Api.newKey()) as Map;
      if (!mounted) return;
      setState(() => balance = (r['balance'] as num).toInt());
      toast(context, 'تمت إضافة 50,000 عملة تجريبية');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: C.surface,
          title: Text('تسجيل الخروج', style: kufi(17)),
          content: Text('هل تريد تسجيل الخروج؟', style: plex(14)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء', style: plex(14, color: C.muted))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('خروج', style: plex(14, w: FontWeight.w600, color: C.amber))),
          ],
        ),
      ),
    );
    if (ok == true) await FirebaseAuth.instance.signOut();
  }

  Color get _ink => Y.ink;

  TextStyle _k(double s, {Color? c}) => kufi(s, color: c ?? _ink);
  TextStyle _p(double s, {FontWeight w = FontWeight.w400, Color? c}) => plex(s, w: w, color: c ?? _ink);

  Widget _stat(String v, String label) => Expanded(
        child: Column(children: [
          Text(v, style: _k(24, c: Y.ink)),
          const SizedBox(height: 4),
          Text(label, style: _p(12.5, c: Y.muted)),
        ]),
      );

  Widget _walletCard(String value, String label, Widget icon, {VoidCallback? onTap}) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
            decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              icon,
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(value, style: _k(24), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(label, style: _p(12.5, c: Y.muted)),
                ]),
              ),
              const Icon(Icons.chevron_left_rounded, size: 22, color: Y.muted),
            ]),
          ),
        ),
      );

  Widget _tile(IconData icon, Color bg, Color fg, String label, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Column(children: [
            Container(
              width: 62, height: 62,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
              child: Icon(icon, size: 32, color: fg),
            ),
            const SizedBox(height: 8),
            Text(label, textAlign: TextAlign.center, style: _p(13.5, w: FontWeight.w600)),
          ]),
        ),
      );

  Widget _row(IconData icon, Color fg, String label, {Widget? trailing, VoidCallback? onTap}) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 15),
          child: Row(children: [
            Icon(icon, size: 28, color: fg),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: _p(16, w: FontWeight.w600))),
            if (trailing != null) ...[trailing, const SizedBox(width: 10)],
            const Icon(Icons.chevron_left_rounded, size: 24, color: Y.muted),
          ]),
        ),
      );

  Widget _lvl(int n, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Text('$n', style: plex(13, w: FontWeight.w800, color: Colors.white)),
      );

  Future<void> _edit() async {
    final ok = await Navigator.push(context, MaterialPageRoute(builder: (_) => const EditProfileScreen()));
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: Y.pageGradient),
      child: SafeArea(
        bottom: false,
        child: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: _load)
                : RefreshIndicator(
                    color: Y.mint,
                    onRefresh: _load,
                    child: ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 24), children: [
                      Row(children: [
                        GestureDetector(onTap: _signOut, child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.settings_outlined, size: 28, color: Y.ink))),
                      ]),
                      const SizedBox(height: 18),
                      GestureDetector(
                        onTap: _edit,
                        behavior: HitTestBehavior.opaque,
                        child: Row(children: [
                          Stack(clipBehavior: Clip.none, children: [
                            Avatar(name: name, key2: uid, size: 92, frame: frame),
                            PositionedDirectional(
                              bottom: -2, start: -2,
                              child: Container(
                                width: 34, height: 34,
                                decoration: BoxDecoration(color: Y.mint, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5)),
                                child: const Icon(Icons.edit_rounded, size: 17, color: Colors.white),
                              ),
                            ),
                          ]),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(name, style: _k(26), maxLines: 1, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 6),
                              GestureDetector(
                                onTap: () {
                                  Clipboard.setData(ClipboardData(text: username));
                                  toast(context, 'تم نسخ المعرّف');
                                },
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.copy_rounded, size: 16, color: Y.muted),
                                  const SizedBox(width: 6),
                                  Text('ID:$username', style: _p(14, c: Y.muted)),
                                ]),
                              ),
                            ]),
                          ),
                          const Icon(Icons.chevron_left_rounded, size: 26, color: Y.muted),
                        ]),
                      ),
                      const SizedBox(height: 22),
                      Row(children: [
                        _stat('${visitors ?? 0}', 'الزوار'),
                        _stat('${friends ?? 0}', 'أصدقاؤك'),
                        _stat('${following ?? 0}', 'تمت المتابعة'),
                        _stat('${followers ?? 0}', 'المعجبون'),
                      ]),
                      const SizedBox(height: 18),
                      Row(children: [
                        _walletCard(groupedNumber(balance ?? 0), 'العملات', const CoinIcon(40), onTap: () => toast(context, 'الشحن غير متاح بعد')),
                        const SizedBox(width: 10),
                        _walletCard(groupedNumber(charm?.points ?? 0), 'الجاذبية', const DiamondIcon(38, color: Color(0xFF29B6F6))),
                      ]),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.fromLTRB(8, 18, 8, 14),
                        decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _tile(Icons.storefront_rounded, const Color(0xFFFFE3EF), const Color(0xFFFF4D8D), 'المتجر', () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const StoreScreen()));
                            _load();
                          }),
                          _tile(Icons.checkroom_rounded, const Color(0xFFE0F2FF), const Color(0xFF2B8CE6), 'مظهري', () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const MyLookScreen()));
                            _load();
                          }),
                          _tile(Icons.sports_esports_rounded, const Color(0xFFFFE0F7), const Color(0xFFB04DE0), 'ألعاب', () => Navigator.push(context, MaterialPageRoute(builder: (_) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(backgroundColor: Y.bg, appBar: AppBar(backgroundColor: Y.bg, elevation: 0, iconTheme: const IconThemeData(color: Y.ink)), body: const GamesHubScreen()))))),
                          _tile(Icons.edit_note_rounded, const Color(0xFFE3F8EE), Y.mintDark, 'تعديل البيانات', _edit),
                        ]),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.fromLTRB(8, 18, 8, 14),
                        decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _tile(Icons.task_alt_rounded, const Color(0xFFFFF0D6), const Color(0xFFF59E0B), 'المهام اليومية', () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const TasksScreen()));
                            _load();
                          }),
                          _tile(Icons.photo_library_outlined, const Color(0xFFE6E9FF), const Color(0xFF5B6CFF), 'لحظاتي', () => Navigator.push(context, MaterialPageRoute(builder: (_) => MomentsScreen(uid: uid)))),
                          _tile(Icons.workspace_premium_rounded, const Color(0xFF2A2F3F), const Color(0xFFE9C97A), 'VIP', () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const VipScreen()));
                            _load();
                          }),
                          _tile(Icons.groups_rounded, const Color(0xFFE0F7F4), const Color(0xFF14A38B), 'العائلة', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyScreen()))),
                        ]),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.fromLTRB(8, 18, 8, 14),
                        decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _tile(Icons.card_giftcard_rounded, const Color(0xFFFFE9D6), const Color(0xFFF97316), 'مركز الدعوات', () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const InviteScreen()));
                            _load();
                          }),
                          _tile(Icons.insights_rounded, const Color(0xFFE6F0FF), const Color(0xFF3B82F6), 'مركز المضيف', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HostCenterScreen()))),
                          _tile(Icons.celebration_rounded, const Color(0xFFFFE6EE), const Color(0xFFEC4899), 'الفعاليات', () => Navigator.push(context, MaterialPageRoute(builder: (_) => EventsScreen(isAdmin: isAdmin)))),
                          const Expanded(child: SizedBox()),
                        ]),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
                        child: Column(children: [
                          _row(Icons.workspace_premium_outlined, const Color(0xFFFF5C8A), 'مستوى الثروة', trailing: _lvl(wealth?.level ?? 1, Y.mint)),
                          const Divider(height: 1, color: Y.line),
                          _row(Icons.favorite_border_rounded, const Color(0xFF8E7CF0), 'مستوى الجاذبية', trailing: _lvl(charm?.level ?? 1, const Color(0xFFFF5C8A))),
                          const Divider(height: 1, color: Y.line),
                          _row(Icons.power_settings_new_rounded, Colors.redAccent, 'تسجيل الخروج', onTap: _signOut),
                          if (isAdmin) ...[
                            const Divider(height: 1, color: Y.line),
                            _row(Icons.card_giftcard_rounded, Y.gold, 'عملات تجريبية (50,000)', onTap: _testCoins),
                            const Divider(height: 1, color: Y.line),
                            _row(Icons.tune_rounded, Y.sub, 'إدارة المحتوى (هدايا، إطارات، سمات، موسيقى)', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminCatalogScreen()))),
                          ],
                        ]),
                      ),
                    ]),
                  ),
      ),
    );
  }
}
