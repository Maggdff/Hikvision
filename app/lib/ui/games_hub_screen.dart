import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import 'cat/art.dart';
import 'carrom_screen.dart';
import 'cat_table_screen.dart';
import 'game_screen.dart';
import 'widgets.dart';

const _kindNames = <String, String>{'uno': 'UNO', 'chess': 'الشطرنج', 'wheel': 'عجلة الحظ'};

/// ركن الألعاب العام: القط الجشع (طاولة عالمية) وطاولات مفتوحة لأي مستخدم، بلا حاجة لدخول غرفة.
class GamesHubScreen extends StatefulWidget {
  final bool embedded; // داخل تبويب الشريط السفلي: بلا سهم رجوع
  const GamesHubScreen({super.key, this.embedded = false});
  @override
  State<GamesHubScreen> createState() => _GamesHubScreenState();
}

class _GamesHubScreenState extends State<GamesHubScreen> {
  final me = FirebaseAuth.instance.currentUser!.uid;
  List<Map> tables = const [];
  bool loading = true;
  String? error;
  Timer? poll;

  @override
  void initState() {
    super.initState();
    _load();
    poll = Timer.periodic(const Duration(seconds: 4), (_) => _load());
  }

  @override
  void dispose() {
    poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/games') as Map;
      final list = (r['games'] as List).cast<Map>();
      for (final g in list) {
        final h = g['hostUid'] as String;
        if (Profiles.peek(h) == null) Profiles.get(h).then((_) { if (mounted) setState(() {}); });
      }
      if (mounted) setState(() { tables = list; loading = false; error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { loading = false; if (tables.isEmpty) error = e.message; });
    }
  }

  Future<void> _open(String id) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(initialGameId: id)));
    _load();
  }

  Future<void> _create(String kind) async {
    try {
      final r = await Api.i.post('/games', body: {'kind': kind}) as Map;
      await _open(r['id'] as String);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'game_active') {
        final mine = tables.where((g) => g['hostUid'] == me);
        if (mine.isNotEmpty) return _open(mine.first['id'] as String);
        toast(context, 'لديك طاولة مفتوحة بالفعل');
      } else {
        toast(context, e.message);
      }
    }
  }

  Future<void> _join(Map g) async {
    try {
      if (g['status'] == 'lobby') await Api.i.post('/games/${g['id']}/join');
      await _open(g['id'] as String);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.code == 'game_full' ? 'الطاولة ممتلئة' : e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: C.ink,
        appBar: AppBar(automaticallyImplyLeading: !widget.embedded, backgroundColor: C.ink, elevation: 0, iconTheme: const IconThemeData(color: C.cream), title: Text('الألعاب', style: kufi(18))),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          _catCard(),
          const SizedBox(height: 12),
          _carromCard(),
          const SizedBox(height: 22),
          Text('ابدأ طاولة جديدة', style: kufi(15)),
          const SizedBox(height: 4),
          Text('يراها ويدخلها أي مستخدم من قائمة الطاولات المفتوحة', style: plex(12, color: C.muted)),
          const SizedBox(height: 12),
          Row(children: [
            for (final k in _kindNames.entries) ...[
              Expanded(child: _kindTile(k.key, k.value)),
              if (k.key != _kindNames.keys.last) const SizedBox(width: 10),
            ],
          ]),
          const SizedBox(height: 24),
          Text('طاولات مفتوحة', style: kufi(15)),
          const SizedBox(height: 10),
          if (loading)
            const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: C.amber)))
          else if (error != null)
            Text(error!, style: plex(13, color: C.muted))
          else if (tables.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('لا توجد طاولات الآن — ابدأ واحدة وادعُ أصدقاءك', style: plex(13, color: C.muted))))
          else
            for (final g in tables) _tableRow(g),
        ]),
      ),
    );
  }

  Widget _carromCard() => GestureDetector(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => CarromScreen(humanName: Profiles.peek(me)?.name ?? 'أنت')),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [C.surface2, C.surface]),
            border: Border.all(color: C.line, width: 1.5),
          ),
          child: Row(children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0xFFFF7B6E), Color(0xFF8A1010)])),
              child: const Icon(Icons.circle_outlined, color: Colors.white70, size: 30),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('الكاروم', style: kufi(19, color: C.amber)),
                const SizedBox(height: 4),
                Text('العب ضد الخصم: أدخل أقراصك التسعة والملكة في الجيوب أولاً.', style: plex(12.5, color: C.muted, height: 1.5)),
              ]),
            ),
          ]),
        ),
      );

  Widget _catCard() => GestureDetector(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CatTableScreen())),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [C.surface2, C.surface]),
            border: Border.all(color: C.amber, width: 1.5),
          ),
          child: Row(children: [
            SizedBox(width: 88, height: 88, child: CustomPaint(painter: CatHeroPainter(excited: false, blink: false))),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('القط الجشع', style: kufi(19, color: C.amber)),
                const SizedBox(height: 4),
                Text('طاولة عالمية: جولة كل 30 ثانية يراهن فيها الجميع على الطبق نفسه بعملاتك.', style: plex(12.5, color: C.muted, height: 1.5)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
                  decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(14)),
                  child: Text('ادخل الآن', style: plex(13.5, w: FontWeight.w700, color: C.onAmber)),
                ),
              ]),
            ),
          ]),
        ),
      );

  Widget _kindTile(String kind, String label) => GestureDetector(
        onTap: () => _create(kind),
        child: Container(
          height: 74,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(label, style: kufi(14)),
            const SizedBox(height: 4),
            Text('طاولة جديدة', style: plex(11, color: C.amber)),
          ]),
        ),
      );

  Widget _tableRow(Map g) {
    final host = g['hostUid'] as String;
    final lobby = g['status'] == 'lobby';
    final full = (g['players'] as int) >= (g['max'] as int);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
      child: Row(children: [
        Avatar(name: Profiles.peek(host)?.name ?? '', key2: host, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_kindNames[g['kind']] ?? '${g['kind']}', style: plex(14.5, w: FontWeight.w600)),
            Text('${host == me ? 'أنت' : (Profiles.peek(host)?.name ?? '...')} · ${g['players']}/${g['max']} · ${lobby ? 'بانتظار لاعبين' : 'جارية'}', style: plex(11.5, color: C.muted)),
          ]),
        ),
        GestureDetector(
          onTap: lobby && full && host != me ? null : () => host == me ? _open(g['id'] as String) : _join(g),
          child: Opacity(
            opacity: lobby && full && host != me ? .45 : 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: lobby ? C.amber : C.surface2, borderRadius: BorderRadius.circular(12)),
              child: Text(host == me ? 'فتح' : (lobby ? 'انضمام' : 'مشاهدة'), style: plex(13, w: FontWeight.w600, color: lobby ? C.onAmber : C.cream)),
            ),
          ),
        ),
      ]),
    );
  }
}
