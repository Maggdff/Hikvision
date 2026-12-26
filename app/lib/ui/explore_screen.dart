import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'games_hub_screen.dart';
import 'public_profile_screen.dart';
import 'widgets.dart';

class _Entry {
  final String uid;
  final int points, level;
  _Entry(Map j)
      : uid = j['uid'] as String,
        points = (j['points'] as num).toInt(),
        level = (j['level'] as num).toInt();
}

/// الاستكشاف: بحث باسم المستخدم + لوحة صدارة حقيقية (الثروة = ما أرسله، الجاذبية = ما استلمه).
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final search = TextEditingController();
  int kind = 0; // 0 الجاذبية، 1 الثروة
  List<_Entry>? entries;
  String? error;
  bool searching = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { entries = null; error = null; });
    try {
      final r = await Api.i.get('/leaderboard?kind=${kind == 0 ? 'charm' : 'wealth'}') as Map;
      final list = (r['entries'] as List).map((e) => _Entry(e as Map)).toList();
      for (final e in list) {
        Profiles.get(e.uid).then((_) { if (mounted) setState(() {}); });
      }
      if (mounted) setState(() => entries = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _find() async {
    final u = search.text.trim().toLowerCase().replaceAll('@', '');
    if (u.isEmpty || searching) return;
    setState(() => searching = true);
    try {
      final d = await FirebaseFirestore.instance.collection('usernames').doc(u).get();
      final uid = d.data()?['uid'];
      if (!mounted) return;
      if (uid is String) {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => PublicProfileScreen(uid: uid)));
      } else {
        toast(context, 'لا يوجد مستخدم بهذا الاسم');
      }
    } catch (_) {
      if (mounted) toast(context, 'تعذّر البحث، حاول مجدداً');
    }
    if (mounted) setState(() => searching = false);
  }

  Widget _tab(String label, int i) {
    final on = kind == i;
    return GestureDetector(
      onTap: () { if (kind != i) { setState(() => kind = i); _load(); } },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        margin: const EdgeInsetsDirectional.only(end: 8),
        decoration: BoxDecoration(
          gradient: on ? const LinearGradient(colors: [Y.mint, Y.teal]) : null,
          color: on ? null : Y.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? Colors.transparent : Y.line),
          boxShadow: on ? [BoxShadow(color: Y.mint.withValues(alpha: .35), blurRadius: 10, offset: const Offset(0, 3))] : null,
        ),
        child: Text(label, style: plex(13, w: FontWeight.w600, color: on ? Colors.white : Y.sub)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: Y.pageGradient),
      child: SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 10), child: Text('استكشف', style: kufi(24, color: Y.ink))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Y.card,
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: Y.line),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .04), blurRadius: 10, offset: const Offset(0, 3))],
            ),
            child: Row(children: [
              const Icn(Ic.search, size: 18, color: Y.muted),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: search,
                  style: plex(14, color: Y.ink),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _find(),
                  decoration: InputDecoration(border: InputBorder.none, hintText: 'ابحث باسم المستخدم', hintStyle: plex(14, color: Y.muted)),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GamesHubScreen())),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF0E9F78), Color(0xFF1DB9C3)]),
                boxShadow: [BoxShadow(color: Y.mint.withValues(alpha: .32), blurRadius: 14, offset: const Offset(0, 5))],
              ),
              child: Row(children: [
                Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), borderRadius: BorderRadius.circular(13)),
                  child: const Center(child: Icn(Ic.game, size: 22, color: Colors.white)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('صالة الألعاب', style: kufi(16.5, color: Colors.white)),
                    const SizedBox(height: 2),
                    Text('القط الجشع وUNO والشطرنج وعجلة الحظ — للجميع', style: plex(12, color: Colors.white.withValues(alpha: .88))),
                  ]),
                ),
                const Icon(Icons.chevron_left_rounded, color: Colors.white),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [Text('الأوائل', style: kufi(16, color: Y.ink)), const SizedBox(width: 14), _tab('الجاذبية', 0), _tab('الثروة', 1)]),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: error != null
              ? ErrorBox(message: error!, onRetry: _load)
              : entries == null
                  ? const Loading()
                  : entries!.isEmpty
                      ? Center(child: Text('لا توجد بيانات بعد، تظهر عند إرسال الهدايا', style: plex(13, color: Y.muted)))
                      : RefreshIndicator(
                          color: Y.mint,
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                            itemCount: entries!.length,
                            itemBuilder: (_, i) {
                              final e = entries![i];
                              final name = Profiles.peek(e.uid)?.name ?? '';
                              final rankColor = i == 0 ? Y.gold : i == 1 ? const Color(0xFF94A3B8) : i == 2 ? const Color(0xFFD97706) : Y.muted;
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PublicProfileScreen(uid: e.uid))),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(vertical: 5),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: Y.card,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: i < 3 ? rankColor.withValues(alpha: .35) : Y.line),
                                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: i < 3 ? .05 : .02), blurRadius: 8, offset: const Offset(0, 2))],
                                  ),
                                  child: Row(children: [
                                    SizedBox(
                                      width: 28,
                                      child: i == 0
                                          ? const Center(child: Icn(Ic.crown, size: 18, color: Y.gold))
                                          : Center(child: Text('${i + 1}', style: kufi(15.5, color: rankColor))),
                                    ),
                                    const SizedBox(width: 4),
                                    Avatar(name: name, key2: e.uid, size: 44),
                                    const SizedBox(width: 12),
                                    Expanded(child: Text(name, style: plex(14.5, w: FontWeight.w600, color: Y.ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                      Text(groupedNumber(e.points), style: plex(13, w: FontWeight.w700, color: Y.ink)),
                                      const SizedBox(height: 2),
                                      Text('مستوى ${e.level}', style: plex(11, color: Y.muted)),
                                    ]),
                                  ]),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ]),
    ));
  }
}
