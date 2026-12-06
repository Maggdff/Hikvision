import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import '../core/vip_styles.dart';
import 'svga.dart';
import 'vip_badge.dart';
import 'widgets.dart';

const _bg = Color(0xFF171A24);
const _panel = Color(0xFF292E3E);
const _gold = Color(0xFFE9C97A);
const _beige = Color(0xFFD8CBB0);

IconData _icon(String k) => switch (k) {
      'masks' => Icons.masks,
      'verified' => Icons.verified,
      'workspace_premium' => Icons.workspace_premium,
      'bolt' => Icons.bolt,
      'directions_car' => Icons.directions_car,
      'group_add' => Icons.group_add,
      'person_add_alt' => Icons.person_add_alt,
      'chat_bubble_outline' => Icons.chat_bubble_outline,
      'graphic_eq' => Icons.graphic_eq,
      'shield' => Icons.shield_outlined,
      'card_giftcard' => Icons.card_giftcard,
      'gpp_good' => Icons.gpp_good_outlined,
      'block' => Icons.block,
      'visibility_off' => Icons.visibility_off_outlined,
      'history_toggle_off' => Icons.history_toggle_off,
      'badge' => Icons.badge_outlined,
      'tag' => Icons.tag,
      'account_circle' => Icons.account_circle_outlined,
      'logout' => Icons.logout,
      'emoji_emotions' => Icons.emoji_emotions_outlined,
      'person_off' => Icons.person_off_outlined,
      'keyboard' => Icons.keyboard_outlined,
      'drive_file_rename_outline' => Icons.drive_file_rename_outline,
      'auto_awesome' => Icons.auto_awesome,
      'no_photography' => Icons.no_photography_outlined,
      'stars' => Icons.stars_outlined,
      'movie_filter' => Icons.movie_filter_outlined,
      _ => Icons.star_border_rounded,
    };

/// صفحة عضوية VIP (تصميم YoHo الداكن). المستويات والأسعار والامتيازات من الخادم فقط.
class VipScreen extends StatefulWidget {
  const VipScreen({super.key});
  @override
  State<VipScreen> createState() => _VipScreenState();
}

class _VipScreenState extends State<VipScreen> with SingleTickerProviderStateMixin {
  List<Map> levels = [];
  List<Map> perkCatalog = [];
  Map? mine;
  bool isAdmin = false, loading = true, busy = false;
  String? error;
  int sel = 1;
  final tabs = ScrollController();
  late final AnimationController pulse = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void initState() {
    super.initState();
    _load(first: true);
  }

  @override
  void dispose() {
    pulse.dispose();
    tabs.dispose();
    super.dispose();
  }

  Future<void> _load({bool first = false}) async {
    try {
      final r = await Api.i.get('/vip') as Map;
      final me = await Api.i.get('/me') as Map;
      if (!mounted) return;
      setState(() {
        levels = (r['levels'] as List).cast<Map>();
        perkCatalog = (r['perkCatalog'] as List).cast<Map>();
        mine = r['mine'] as Map?;
        isAdmin = (me['isAdmin'] ?? false) as bool;
        if (first && mine != null) sel = (mine!['level'] as num).toInt();
        loading = false;
        error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() { error = e.message; loading = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'تعذّر تحميل صفحة VIP'; loading = false; });
    }
  }

  Map get cur => levels.firstWhere((l) => l['level'] == sel, orElse: () => <String, dynamic>{});

  void _select(int l) {
    if (l < 1 || l > 12 || l == sel) return;
    setState(() => sel = l);
    if (tabs.hasClients) {
      tabs.animateTo(((l - 1) * 78.0 - 120).clamp(0, tabs.position.maxScrollExtent), duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    }
  }

  String _err(ApiException e) => switch (e.code) {
        'insufficient_funds' => 'رصيدك من العملات لا يكفي',
        'higher_vip_active' => 'لديه مستوى VIP أعلى فعّال',
        'level_unavailable' => 'هذا المستوى غير متاح للشراء بعد',
        _ => e.message,
      };

  Future<bool> _confirm(String title, String msg) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _panel,
          title: Text(title, style: kufi(17, color: Colors.white)),
          content: Text(msg, style: plex(14, color: _beige)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء', style: plex(14, color: _beige))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('تأكيد', style: plex(14, w: FontWeight.w700, color: _gold))),
          ],
        ),
      ),
    );
    return ok == true;
  }

  Future<void> _buy({String? toUid, String? toName}) async {
    final l = cur;
    final price = l['priceCoins'] as int?;
    if (busy || price == null || l['active'] != true) return;
    final days = l['durationDays'];
    final who = toUid == null ? 'لنفسك' : 'هدية إلى $toName';
    if (!await _confirm('VIP$sel', 'سيُخصم ${groupedNumber(price)} عملة مقابل VIP$sel لمدة $days يوماً ($who).')) return;
    setState(() => busy = true);
    try {
      await Api.i.post('/vip/$sel/buy', body: toUid == null ? {} : {'toUid': toUid}, idemKey: Api.newKey());
      if (mounted) toast(context, toUid == null ? 'تم تفعيل VIP$sel' : 'تم إرسال VIP$sel');
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, _err(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _send() async {
    final l = cur;
    if (l['priceCoins'] == null || l['active'] != true) {
      toast(context, 'هذا المستوى غير متاح بعد');
      return;
    }
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _panel,
          title: Text('إرسال VIP$sel', style: kufi(17, color: Colors.white)),
          content: TextField(
            controller: c,
            autofocus: true,
            style: plex(14, color: Colors.white),
            decoration: InputDecoration(hintText: 'اسم المستخدم (بدون @)', hintStyle: plex(14, color: _beige.withValues(alpha: .6))),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إلغاء', style: plex(14, color: _beige))),
            TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim().toLowerCase().replaceAll('@', '')), child: Text('التالي', style: plex(14, w: FontWeight.w700, color: _gold))),
          ],
        ),
      ),
    );
    c.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    try {
      final d = await FirebaseFirestore.instance.collection('usernames').doc(name).get();
      final uid = d.data()?['uid'];
      if (!mounted) return;
      if (uid is! String) {
        toast(context, 'لا يوجد مستخدم بهذا الاسم');
        return;
      }
      await _buy(toUid: uid, toName: '@$name');
    } catch (_) {
      if (mounted) toast(context, 'تعذّر البحث، حاول مجدداً');
    }
  }

  Future<void> _limits() async {
    final s = await Api.i.get('/admin/settings') as Map;
    final st = (s['settings'] as Map?) ?? const {};
    final f = TextEditingController(text: '${st['follow_limit'] ?? ''}');
    final fr = TextEditingController(text: '${st['friend_limit'] ?? ''}');
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _panel,
          title: Text('حدود المستخدم العادي', style: kufi(16, color: Colors.white)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: f, keyboardType: TextInputType.number, style: plex(14, color: Colors.white), decoration: InputDecoration(labelText: 'أقصى عدد متابَعين', labelStyle: plex(13, color: _beige))),
            TextField(controller: fr, keyboardType: TextInputType.number, style: plex(14, color: Colors.white), decoration: InputDecoration(labelText: 'أقصى عدد أصدقاء', labelStyle: plex(13, color: _beige))),
            const SizedBox(height: 8),
            Text('عضو VIP يضرب الحد بنسبة امتيازَي «المتابعة» و«مزيد من الأصدقاء» لمستواه (مثل 140%).', style: plex(12, color: _beige.withValues(alpha: .8))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء', style: plex(14, color: _beige))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('حفظ', style: plex(14, w: FontWeight.w700, color: _gold))),
          ],
        ),
      ),
    );
    if (ok == true) {
      try {
        await Api.i.put('/admin/settings/follow_limit', body: {'value': int.tryParse(f.text.trim()) ?? 0});
        await Api.i.put('/admin/settings/friend_limit', body: {'value': int.tryParse(fr.text.trim()) ?? 0});
        if (mounted) toast(context, 'تم الحفظ');
      } on ApiException catch (e) {
        if (mounted) toast(context, e.message);
      }
    }
    f.dispose();
    fr.dispose();
  }

  Future<void> _edit() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => Directionality(textDirection: TextDirection.rtl, child: _AdminSheet(level: sel, data: cur, catalog: perkCatalog)),
    );
    if (ok == true) _load();
  }

  Widget _tab(int l) {
    final on = l == sel;
    return GestureDetector(
      onTap: () => _select(l),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 78,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            style: plex(on ? 20 : 18, w: on ? FontWeight.w800 : FontWeight.w500, color: on ? Colors.white : Colors.white54),
            child: Text('VIP$l'),
          ),
          const SizedBox(height: 6),
          AnimatedContainer(duration: const Duration(milliseconds: 220), width: on ? 20 : 0, height: 3, decoration: BoxDecoration(color: _gold, borderRadius: BorderRadius.circular(2))),
        ]),
      ),
    );
  }

  Widget _perk(Map p) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 76, height: 76,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF2F3548), border: Border.all(color: Colors.white.withValues(alpha: .10))),
          child: (p['key'] == 'car' && cur['carUrl'] != null)
              ? Padding(padding: const EdgeInsets.all(8), child: isSvgaUrl(cur['carUrl'] as String) ? SvgaView(url: cur['carUrl'] as String) : Image.network(cur['carUrl'] as String, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Icon(_icon(p['icon'] as String), size: 34, color: _beige)))
              : Icon(_icon(p['icon'] as String), size: 34, color: _beige),
        ),
        const SizedBox(height: 10),
        Text(p['title'] as String, textAlign: TextAlign.center, maxLines: 3, style: plex(13, color: _beige.withValues(alpha: .85), height: 1.35)),
      ]);

  Widget _elite(Map p) => Container(
        margin: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 34, 16, 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _gold.withValues(alpha: .45)),
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: .04), Colors.transparent]),
            ),
            child: Column(children: [
              Container(
                width: 76, height: 76,
                decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF2F3548), border: Border.all(color: Colors.white.withValues(alpha: .10))),
                child: Icon(_icon(p['icon'] as String), size: 38, color: _beige),
              ),
              const SizedBox(height: 12),
              Text(p['title'] as String, style: plex(13.5, color: _beige.withValues(alpha: .8))),
            ]),
          ),
          PositionedDirectional(start: 12, top: 12, child: Icon(Icons.help_outline_rounded, size: 26, color: _beige.withValues(alpha: .8))),
          Positioned(
            top: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 5),
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(10)),
                gradient: LinearGradient(colors: [Color(0xFFC79A3E), Color(0xFFF6DD9C), Color(0xFFC79A3E)]),
              ),
              child: Text('امتيازات النخبة', style: kufi(14, color: const Color(0xFF3A2A0A))),
            ),
          ),
        ]),
      );

  /// معاينة إطار VIP والسيارة للمستوى المحدد (SVGA أو صورة).
  Widget _preview() {
    final l = cur;
    final frame = l['frameUrl'] as String?;
    final car = l['carUrl'] as String?;
    final missing = (l['framePath'] != null && frame == null) || (l['carPath'] != null && car == null);
    if (frame == null && car == null && !missing) return const SizedBox.shrink();
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    Widget cap(String t) => Padding(padding: const EdgeInsets.only(top: 8), child: Text(t, style: plex(12.5, color: _beige)));
    return Padding(
      key: ValueKey('prev$sel'),
      padding: const EdgeInsets.only(bottom: 14),
      child: missing
          ? Text('تعذّر بناء رابط الملفات: اضبط ASSETS_BASE_URL على الخادم', style: plex(12.5, color: Colors.redAccent))
          : Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (frame != null)
                Column(children: [
                  const SizedBox(height: 26),
                  SizedBox(width: 120, height: 100, child: Center(child: Avatar(name: Profiles.peek(uid)?.name ?? '', key2: uid, size: 56, frameUrl: frame))),
                  cap('إطار VIP$sel'),
                ]),
              if (frame != null && car != null) const SizedBox(width: 36),
              if (car != null)
                Column(children: [
                  SizedBox(width: 150, height: 100, child: isSvgaUrl(car) ? SvgaView(url: car) : Image.network(car, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
                  cap('سيارة VIP$sel'),
                ]),
            ]),
    );
  }

  Widget _panelBody() {
    final l = cur;
    final perks = ((l['perks'] ?? const []) as List).cast<Map>();
    final elite = perks.where((p) => p['key'] == 'elite_stealth').toList();
    final rest = perks.where((p) => p['key'] != 'elite_stealth').toList();
    return Container(
      key: ValueKey('panel$sel'),
      width: double.infinity,
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.vertical(top: Radius.elliptical(MediaQuery.of(context).size.width * .6, 56))),
      padding: const EdgeInsets.only(top: 22, bottom: 24),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(width: 42, height: 1, color: _gold.withValues(alpha: .5)),
          const SizedBox(width: 8),
          Transform.rotate(angle: .785, child: Container(width: 6, height: 6, color: _gold)),
          const SizedBox(width: 8),
          Container(width: 42, height: 1, color: _gold.withValues(alpha: .5)),
        ]),
        const SizedBox(height: 8),
        Text('الامتيازات', style: kufi(19, color: Colors.white)),
        if (perks.isEmpty)
          Padding(padding: const EdgeInsets.all(40), child: Text('لم تُضبط امتيازات هذا المستوى بعد', style: plex(13.5, color: _beige.withValues(alpha: .7))))
        else ...[
          if (elite.isNotEmpty) _elite(elite.first) else const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 20,
              childAspectRatio: .78,
              children: [for (final p in rest) _perk(p)],
            ),
          ),
        ],
      ]),
    );
  }

  Widget _bottom() {
    final l = cur;
    final price = l['priceCoins'] as int?;
    final available = price != null && l['active'] == true;
    final days = l['durationDays'] ?? 30;
    final myLevel = mine == null ? null : (mine!['level'] as num).toInt();
    final status = myLevel == sel
        ? 'مفعّل حتى ${(mine!['expiresAt'] as String).substring(0, 10)}'
        : (myLevel != null ? 'أنت VIP$myLevel' : 'أنت لست VIP$sel');
    return Container(
      padding: EdgeInsets.fromLTRB(18, 12, 18, 12 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(color: _bg, border: Border(top: BorderSide(color: Color(0x14FFFFFF)))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (available)
              Text.rich(TextSpan(children: [
                TextSpan(text: groupedNumber(price), style: kufi(22, color: Colors.white)),
                TextSpan(text: ' عملة/ $days يوم', style: plex(13.5, color: Colors.white70)),
              ]))
            else
              Text('السعر غير متاح بعد', style: plex(15, w: FontWeight.w700, color: Colors.white70)),
            const SizedBox(height: 2),
            Text(status, style: plex(12.5, color: Colors.white38)),
          ]),
        ),
        GestureDetector(
          onTap: available ? _send : null,
          child: Opacity(
            opacity: available ? 1 : .45,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: _beige)),
              child: Text('إرسال', style: plex(15, w: FontWeight.w600, color: _beige)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: available ? _buy : null,
          child: Opacity(
            opacity: available ? 1 : .45,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 11),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: const LinearGradient(colors: [Color(0xFFF6E3B4), Color(0xFFE6C987)])),
              child: busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF3A2A0A)))
                  : Text('شراء', style: plex(15, w: FontWeight.w800, color: const Color(0xFF3A2A0A))),
            ),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          bottom: false,
          child: loading
              ? const Center(child: CircularProgressIndicator(color: _gold))
              : error != null
                  ? ErrorBox(message: error!, onRetry: () { setState(() { loading = true; error = null; }); _load(); })
                  : Column(children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                        child: Row(children: [
                          IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.chevron_right_rounded, size: 32, color: Colors.white)),
                          Text('VIP', style: plex(20, w: FontWeight.w800, color: Colors.white)),
                          const Spacer(),
                          if (isAdmin) IconButton(onPressed: _limits, icon: const Icon(Icons.groups_2_outlined, color: _gold)),
                          if (isAdmin) IconButton(onPressed: _edit, icon: const Icon(Icons.tune_rounded, color: _gold)),
                        ]),
                      ),
                      SizedBox(
                        height: 46,
                        child: ListView.builder(
                          controller: tabs,
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          itemCount: 12,
                          itemBuilder: (_, i) => _tab(i + 1),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onHorizontalDragEnd: (d) {
                            final v = d.primaryVelocity ?? 0;
                            if (v < -250) _select(sel + 1);
                            if (v > 250) _select(sel - 1);
                          },
                          child: SingleChildScrollView(
                            child: Column(children: [
                              const SizedBox(height: 10),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 350),
                                transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .88, end: 1.0).animate(a), child: c)),
                                child: AnimatedBuilder(
                                  key: ValueKey('badge$sel'),
                                  animation: pulse,
                                  builder: (_, __) => Transform.translate(
                                    offset: Offset(0, 6 * (pulse.value < .5 ? pulse.value : 1 - pulse.value) * 2 - 6),
                                    child: SizedBox(width: 250, height: 250, child: CustomPaint(painter: VipBadgePainter(sel, shimmer: pulse.value))),
                                  ),
                                ),
                              ),
                              AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: _preview()),
                              AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: _panelBody()),
                            ]),
                          ),
                        ),
                      ),
                      _bottom(),
                    ]),
        ),
      ),
    );
  }
}

/// تعديل مستوى VIP (للمشرف): السعر والمدة والتفعيل والامتيازات.
class _AdminSheet extends StatefulWidget {
  final int level;
  final Map data;
  final List<Map> catalog;
  const _AdminSheet({required this.level, required this.data, required this.catalog});
  @override
  State<_AdminSheet> createState() => _AdminSheetState();
}

class _AdminSheetState extends State<_AdminSheet> {
  late final price = TextEditingController(text: widget.data['priceCoins']?.toString() ?? '');
  late final days = TextEditingController(text: '${widget.data['durationDays'] ?? 30}');
  late final car = TextEditingController(text: (widget.data['carPath'] ?? '') as String);
  late final frame = TextEditingController(text: (widget.data['framePath'] ?? '') as String);
  late bool active = widget.data['active'] == true;
  final Map<String, String?> on = {};
  final Map<String, TextEditingController> vals = {};
  bool saving = false;

  @override
  void initState() {
    super.initState();
    for (final p in ((widget.data['perks'] ?? const []) as List).cast<Map>()) {
      on[p['key'] as String] = p['value'] as String?;
    }
    for (final c in widget.catalog) {
      final k = c['key'] as String;
      if ((c['title'] as String).contains('{v}')) vals[k] = TextEditingController(text: on[k] ?? '');
    }
  }

  @override
  void dispose() {
    price.dispose();
    days.dispose();
    car.dispose();
    frame.dispose();
    for (final c in vals.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      final pr = price.text.trim().isEmpty ? null : int.tryParse(price.text.trim());
      await Api.i.put('/admin/vip/${widget.level}', body: {'priceCoins': pr, 'durationDays': int.tryParse(days.text.trim()) ?? 30, 'active': active, 'carPath': car.text.trim(), 'framePath': frame.text.trim()});
      await Api.i.put('/admin/vip/${widget.level}/perks', body: {
        'perks': [for (final k in on.keys) {'key': k, if (vals[k] != null && vals[k]!.text.trim().isNotEmpty) 'value': vals[k]!.text.trim()}],
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => saving = false);
        toast(context, e.code == 'price_required' ? 'حدّد السعر قبل التفعيل' : e.message);
      }
    }
  }

  InputDecoration _dec(String h) => InputDecoration(labelText: h, labelStyle: plex(13, color: _beige), enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)));

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .8,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text('إدارة VIP${widget.level}', style: kufi(18, color: Colors.white)),
          const SizedBox(height: 10),
          TextField(controller: price, keyboardType: TextInputType.number, style: plex(15, color: Colors.white), decoration: _dec('السعر بالعملات (فارغ = غير مضبوط)')),
          TextField(controller: days, keyboardType: TextInputType.number, style: plex(15, color: Colors.white), decoration: _dec('المدة بالأيام')),
          TextField(controller: car, style: plex(14, color: Colors.white), decoration: _dec('مسار السيارة (SVGA أو صورة) مثل cars/vip1.svga')),
          TextField(controller: frame, style: plex(14, color: Colors.white), decoration: _dec('مسار إطار VIP (SVGA) مثل frames/vip1.svga')),
          SwitchListTile(value: active, onChanged: (v) => setState(() => active = v), activeColor: _gold, title: Text('متاح للشراء', style: plex(14, color: Colors.white))),
          const Divider(color: Colors.white24),
          for (final c in widget.catalog)
            CheckboxListTile(
              value: on.containsKey(c['key']),
              onChanged: (v) => setState(() {
                if (v == true) {
                  on[c['key'] as String] = null;
                } else {
                  on.remove(c['key']);
                }
              }),
              activeColor: _gold,
              checkColor: Colors.black,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(c['title'] as String, style: plex(13.5, color: Colors.white)),
              subtitle: vals[c['key']] != null && on.containsKey(c['key'])
                  ? TextField(controller: vals[c['key']], style: plex(13, color: Colors.white), decoration: _dec('القيمة (مثل 140%)'))
                  : null,
            ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: saving ? null : _save,
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: const LinearGradient(colors: [Color(0xFFF6E3B4), Color(0xFFE6C987)])),
              child: saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF3A2A0A)))
                  : Text('حفظ', style: plex(15, w: FontWeight.w800, color: const Color(0xFF3A2A0A))),
            ),
          ),
        ]),
      ),
    );
  }
}
