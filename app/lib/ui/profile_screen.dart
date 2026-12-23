import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import '../core/vip_styles.dart';
import 'admin_catalog_screen.dart';
import 'admin_banners_screen.dart';
import 'admin_room_notices_screen.dart';
import 'authenticator_screen.dart';
import 'login_methods.dart';
import 'room_reports.dart';
import 'edit_profile_screen.dart';
import 'games_hub_screen.dart';
import 'moments_screen.dart';
import 'public_profile_screen.dart';
import 'settings_screen.dart';
import 'recharge_screen.dart';
import 'diamond_screen.dart';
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
  int diamonds = 0;
  LevelInfo? wealth, charm;
  String? frame;
  bool isAdmin = false;
  bool _openingAuthenticator = false;
  bool canManageBanners = false;
  String? error;
  bool loading = true;
  bool _loaded = false; // أول تحميل فقط يعرض مؤشر التحميل؛ التحديثات اللاحقة تبقي المحتوى ثابتاً بلا وميض

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { loading = !_loaded; error = null; });
    try {
      final d = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final m = d.data();
      name = (m?['displayName'] ?? '') as String;
      username = (m?['username'] ?? '') as String;
      Profiles.invalidate(uid);
      await Profiles.get(uid);
      VipStyles.invalidate(uid);
      await VipStyles.prefetch([uid]);
      final w = await Api.i.get('/wallet') as Map;
      final lv = await Api.i.get('/levels') as Map;
      final so = await Api.i.get('/users/$uid/social') as Map;
      final me = await Api.i.get('/me') as Map;
      final st = await Api.i.get('/users/$uid/stats') as Map;
      try {
        diamonds = ((await Api.i.get('/diamonds') as Map)['balance'] as num).toInt();
      } catch (_) {}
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
        canManageBanners = me['canManageBanners'] as bool? ?? isAdmin;
        loading = false;
        _loaded = true;
      });
    } on ApiException catch (e) {
      _fail(e.message);
    } catch (_) {
      _fail('تعذّر تحميل الملف الشخصي');
    }
  }

  void _fail(String msg) {
    if (!mounted) return;
    if (_loaded) {
      setState(() => loading = false);
      toast(context, msg);
    } else {
      setState(() { error = msg; loading = false; });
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

  Future<void> _configureAuthenticator() async {
    if (_openingAuthenticator) return;
    _openingAuthenticator = true;
    try {
      await setUpAuthenticator(context);
    } finally {
      _openingAuthenticator = false;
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

  static const _pageGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFD6F4E4), Color(0xFFEAF8EF), Y.bg],
    stops: [0, .38, .75],
  );

  static const _shadow = [BoxShadow(color: Color(0x120F2A1F), blurRadius: 16, offset: Offset(0, 5))];

  BoxDecoration get _cardDeco => BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16), boxShadow: _shadow);

  TextStyle _k(double s, {Color? c}) => kufi(s, color: c ?? _ink);
  TextStyle _p(double s, {FontWeight w = FontWeight.w400, Color? c}) => plex(s, w: w, color: c ?? _ink);

  Widget _stat(String v, String label) => Expanded(
        child: Column(children: [
          SizedBox(
            width: double.infinity,
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(v, maxLines: 1, style: kufi(21, w: FontWeight.w700, color: Y.ink))),
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: double.infinity,
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: _p(12.5, c: Y.muted))),
          ),
        ]),
      );

  Widget get _statDivider => const Padding(padding: EdgeInsets.only(top: 6), child: SizedBox(width: 1, height: 32, child: ColoredBox(color: Y.line)));

  Widget _walletCard(String value, String label, Widget icon, {VoidCallback? onTap}) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: _cardDeco,
            child: Row(children: [
              SizedBox(width: 40, height: 40, child: Center(child: icon)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(value, maxLines: 1, softWrap: false, style: _k(22)),
                    ),
                  ),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _p(12.5, c: Y.muted)),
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
              width: 48, height: 48,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(15)),
              child: Icon(icon, size: 26, color: fg),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, textAlign: TextAlign.center, style: _p(13.5, w: FontWeight.w600))),
            ),
          ]),
        ),
      );

  /// بطاقة اختصارات موحّدة بشبكة 4 × 2 (الصف الأول يمين الشاشة أولاً بسبب RTL).
  Widget _shortcutsCard(List<Widget> r1, List<Widget> r2) => Container(
        padding: const EdgeInsets.fromLTRB(6, 14, 6, 12),
        decoration: _cardDeco,
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: r1),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: r2),
        ]),
      );

  Widget _row(IconData icon, Color fg, String label, {Widget? trailing, VoidCallback? onTap}) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Row(children: [
              Icon(icon, size: 26, color: fg),
              const SizedBox(width: 14),
              Expanded(child: Text(label, style: _p(15.5, w: FontWeight.w600, c: Y.ink))),
              if (trailing != null) ...[const SizedBox(width: 8), trailing, const SizedBox(width: 10)],
              const Icon(Icons.chevron_left_rounded, size: 24, color: Y.muted),
            ]),
          ),
        ),
      );

  Widget get _divider => const Divider(height: 1, thickness: 1, indent: 40, color: Y.line);

  Widget _lvl(int n, Color bg) => Container(
        constraints: const BoxConstraints(minWidth: 36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Text('$n', style: plex(13, w: FontWeight.w800, color: Colors.white)),
      );

  Future<void> _edit() async {
    final ok = await Navigator.push(context, MaterialPageRoute(builder: (_) => const EditProfileScreen()));
    if (ok == true) _load();
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  /// رأس الصفحة: الإطار (1.7× الصورة) يحجز مساحته داخل الصف، فلا يتداخل مع الاسم أو المعرّف ولا يخرج من الشاشة.
  Widget _header() {
    const av = 72.0;
    final vipFrame = VipStyles.peek(uid)?.frameUrl;
    final box = (frame != null || vipFrame != null) ? av * 1.7 : av;
    return GestureDetector(
      onTap: () => _open(PublicProfileScreen(uid: uid)),
      behavior: HitTestBehavior.opaque,
      child: Row(children: [
        SizedBox(
          width: box, height: box,
          child: Center(
            child: SizedBox(
              width: av, height: av,
              child: Stack(clipBehavior: Clip.none, children: [
                Avatar(name: name, key2: uid, size: av, frame: frame, frameUrl: vipFrame),
                PositionedDirectional(
                  bottom: -3, end: -3,
                  child: GestureDetector(
                    onTap: _edit,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                    width: 30, height: 30,
                    decoration: BoxDecoration(color: Y.mint, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5)),
                    child: const Icon(Icons.edit_rounded, size: 15, color: Colors.white),
                  )),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: _k(24), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 6),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: username));
                toast(context, 'تم نسخ المعرّف');
              },
              behavior: HitTestBehavior.opaque,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text('ID:$username', textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis, style: _p(14, c: Y.muted))),
                const SizedBox(width: 6),
                const Icon(Icons.copy_rounded, size: 16, color: Y.muted),
              ]),
            ),
          ]),
        ),
        const Icon(Icons.chevron_left_rounded, size: 26, color: Y.muted),
      ]),
    );
  }

  Widget _content() => MediaQuery.withClampedTextScaling(
        minScaleFactor: 1,
        maxScaleFactor: 1.2,
        child: RefreshIndicator(
          color: Y.mint,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Semantics(
                  label: 'الإعدادات',
                  button: true,
                  child: GestureDetector(
                    onTap: () => _open(const SettingsScreen()),
                    behavior: HitTestBehavior.opaque,
                    child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.settings_outlined, size: 27, color: Y.ink)),
                  ),
                ),
              ),
              _header(),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _stat('${visitors ?? 0}', 'الزوار'),
                _statDivider,
                _stat('${friends ?? 0}', 'الأصدقاء'),
                _statDivider,
                _stat('${following ?? 0}', 'تمت المتابعة'),
                _statDivider,
                _stat('${followers ?? 0}', 'المعجبون'),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                _walletCard(groupedNumber(balance ?? 0), 'شحن', const CoinIcon(36), onTap: () => _open(const RechargeScreen())),
                const SizedBox(width: 8),
                _walletCard(groupedNumber(diamonds), 'الماس', const DiamondIcon(34, color: Color(0xFF29B6F6)), onTap: () => _open(const DiamondScreen())),
              ]),
              const SizedBox(height: 8),
              _shortcutsCard([
                _tile(Icons.storefront_rounded, const Color(0xFFFFE3EF), const Color(0xFFFF4D8D), 'المتجر', () => _open(const StoreScreen())),
                _tile(Icons.checkroom_rounded, const Color(0xFFE0F2FF), const Color(0xFF2B8CE6), 'مظهري', () => _open(const MyLookScreen())),
                _tile(Icons.sports_esports_rounded, const Color(0xFFFFE0F7), const Color(0xFFB04DE0), 'ألعاب',
                    () => Navigator.push(context, MaterialPageRoute(builder: (_) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(backgroundColor: Y.bg, appBar: AppBar(backgroundColor: Y.bg, elevation: 0, iconTheme: const IconThemeData(color: Y.ink)), body: const GamesHubScreen()))))),
                _tile(Icons.edit_note_rounded, const Color(0xFFE3F8EE), Y.mintDark, 'تعديل البيانات', _edit),
              ], [
                _tile(Icons.workspace_premium_rounded, const Color(0xFF2A2F3F), const Color(0xFFE9C97A), 'VIP', () => _open(const VipScreen())),
                _tile(Icons.photo_library_outlined, const Color(0xFFE6E9FF), const Color(0xFF5B6CFF), 'لحظاتي', () => Navigator.push(context, MaterialPageRoute(builder: (_) => MomentsScreen(uid: uid)))),
                _tile(Icons.task_alt_rounded, const Color(0xFFFFF0D6), const Color(0xFFF59E0B), 'المهام اليومية', () => _open(const TasksScreen())),
                _tile(Icons.card_giftcard_rounded, const Color(0xFFFFE9D6), const Color(0xFFF97316), 'مركز الدعوات', () => _open(const InviteScreen())),
              ]),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: _cardDeco,
                child: Column(children: [
                  _row(Icons.workspace_premium_outlined, const Color(0xFFFF5C8A), 'مستوى الثروة', trailing: _lvl(wealth?.level ?? 1, Y.mint)),
                  _divider,
                  _row(Icons.favorite_border_rounded, const Color(0xFF8E7CF0), 'مستوى الجاذبية', trailing: _lvl(charm?.level ?? 1, const Color(0xFFFF5C8A))),
                  _divider,
                  // وظائف كانت موجودة كبلاطات؛ نُقلت إلى القائمة دون حذف.
                  _row(Icons.groups_rounded, const Color(0xFF14A38B), 'العائلة', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyScreen()))),
                  _divider,
                  _row(Icons.insights_rounded, const Color(0xFF3B82F6), 'مركز المضيف', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HostCenterScreen()))),
                  _divider,
                  _row(Icons.celebration_rounded, const Color(0xFFEC4899), 'الفعاليات', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EventsScreen(isAdmin: isAdmin)))),
                  _divider,
                  _row(Icons.power_settings_new_rounded, Colors.redAccent, 'تسجيل الخروج', onTap: _signOut),
                  _divider,
                  _row(Icons.link_rounded, Y.sub, 'طرق تسجيل الدخول',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LinkedLoginMethodsScreen()))),
                  if (isAdmin) ...[
                    _divider,
                    _row(Icons.verified_user_outlined, Y.sub, 'التحقق الثنائي للإدارة',
                      onTap: _configureAuthenticator),
                    _divider,
                    _row(Icons.flag_outlined, Y.sub, 'بلاغات الغرف', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RoomReportQueue()))),
                    _divider,
                    _row(Icons.card_giftcard_rounded, Y.gold, 'عملات تجريبية (50,000)', onTap: _testCoins),
                    _divider,
                    if (canManageBanners) ...[
                      _row(Icons.campaign_outlined, Y.sub, 'إدارة الإعلانات',
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminBannersScreen()))),
                      _divider,
                      _row(Icons.notifications_active_outlined, Y.sub, 'إشعارات الغرف',
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminRoomNoticesScreen()))),
                      _divider,
                    ],
                    _row(Icons.tune_rounded, Y.sub, 'إدارة المحتوى (هدايا، إطارات، سمات، موسيقى)', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminCatalogScreen()))),
                  ],
                ]),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: _pageGradient),
      child: SafeArea(
        bottom: false,
        child: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: _load)
                : _content(),
      ),
    );
  }
}
