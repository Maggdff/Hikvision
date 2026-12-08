import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import 'cat/art.dart';
import 'cat_table_screen.dart';
import 'game_screen.dart';
import 'widgets.dart';

const _kindNames = <String, String>{'uno': 'UNO', 'chess': 'الشطرنج', 'wheel': 'عجلة الحظ', 'carrom': 'الكاروم', 'ludo': 'لودو'};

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
        backgroundColor: Y.bg,
        appBar: AppBar(
          automaticallyImplyLeading: !widget.embedded,
          backgroundColor: const Color(0xFFF1EEFF),
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: const IconThemeData(color: Y.ink),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('لعبة', style: kufi(24, color: Y.ink)),
            const SizedBox(height: 2),
            Container(width: 18, height: 4, decoration: BoxDecoration(color: Y.ink, borderRadius: BorderRadius.circular(2))),
          ]),
          actions: const [Padding(padding: EdgeInsetsDirectional.only(end: 16), child: Icon(Icons.emoji_events_rounded, color: Color(0xFFF6A623), size: 30))],
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          _catCard(),
          const SizedBox(height: 12),
          const SizedBox(height: 22),
          Text('ابدأ طاولة جديدة', style: kufi(16, color: Y.ink)),
          const SizedBox(height: 4),
          Text('يراها ويدخلها أي مستخدم من قائمة الطاولات المفتوحة', style: plex(12, color: Y.muted)),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, c) {
            final tw = (c.maxWidth - 20) / 3; // ثلاثة في الصف مثل YoHo
            return Wrap(spacing: 10, runSpacing: 14, children: [
              for (final k in const ['ludo', 'carrom', 'chess', 'uno', 'wheel']) SizedBox(width: tw, child: _kindTile(k, _kindNames[k]!)),
            ]);
          }),
          const SizedBox(height: 24),
          Text('طاولات مفتوحة', style: kufi(16, color: Y.ink)),
          const SizedBox(height: 10),
          if (loading)
            const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: Y.mint)))
          else if (error != null)
            Text(error!, style: plex(13, color: Y.muted))
          else if (tables.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('لا توجد طاولات الآن — ابدأ واحدة وادعُ أصدقاءك', style: plex(13, color: Y.muted))))
          else
            for (final g in tables) _tableRow(g),
        ]),
      ),
    );
  }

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

  static const _kindColors = <String, List<Color>>{
    'ludo': [Color(0xFF3D8BFF), Color(0xFF1B3FA8)],
    'carrom': [Color(0xFFC03A86), Color(0xFF7A1457)],
    'chess': [Color(0xFF7A5238), Color(0xFF2D1B12)],
    'uno': [Color(0xFF9B4DEB), Color(0xFF5222A6)],
    'wheel': [Color(0xFFFF9A44), Color(0xFFC2410C)],
  };

  /// رسم اللعبة (يبرز فوق البطاقة كما في YoHo).
  Widget _art(String kind) {
    switch (kind) {
      case 'ludo':
        return Stack(alignment: Alignment.center, children: [
          Image.asset('assets/ludo/board.webp', width: 84, height: 84, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.casino_rounded, size: 60, color: Colors.white)),
          Positioned(left: 0, bottom: 6, child: Image.asset('assets/ludo/dice_5.png', width: 34, height: 34, errorBuilder: (_, __, ___) => const SizedBox())),
        ]);
      case 'chess':
        return const Text('♞', style: TextStyle(fontSize: 72, height: 1, color: Colors.white, shadows: [Shadow(color: Color(0x88000000), blurRadius: 10, offset: Offset(0, 4))]));
      case 'uno':
        Widget card(Color c, double r) => Transform.rotate(
              angle: r,
              child: Container(width: 40, height: 58, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white, width: 2.5), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 3))])),
            );
        return SizedBox(width: 84, height: 70, child: Stack(alignment: Alignment.center, children: [
          Positioned(left: 6, child: card(const Color(0xFF35B34A), -.35)),
          Positioned(right: 6, child: card(const Color(0xFFE5392F), .35)),
          card(const Color(0xFFFFC21A), 0),
        ]));
      case 'carrom':
        return Container(
          width: 74, height: 74,
          decoration: BoxDecoration(color: const Color(0xFFE8B777), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFB9783A), width: 5), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 4))]),
          child: Center(child: Container(width: 30, height: 30, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFB9783A), width: 2.5)), child: Center(child: Container(width: 10, height: 10, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white))))),
        );
      default: // wheel
        return Container(
          width: 74, height: 74,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 4),
            gradient: const SweepGradient(colors: [Color(0xFFE5392F), Color(0xFFFFC21A), Color(0xFF35B34A), Color(0xFF3D8BFF), Color(0xFF9B4DEB), Color(0xFFE5392F)]),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 4))],
          ),
          child: Center(child: Container(width: 18, height: 18, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white))),
        );
    }
  }

  Widget _kindTile(String kind, String label) {
    final cols = _kindColors[kind]!;
    return GestureDetector(
      onTap: () => _create(kind),
      child: SizedBox(
        height: 140,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0, right: 0, bottom: 0, height: 96,
            child: Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: cols)),
              alignment: Alignment.bottomCenter,
              child: Container(
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: .22), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18))),
                child: Text(label, style: kufi(15, color: Colors.white)),
              ),
            ),
          ),
          Positioned(top: 0, left: 0, right: 0, height: 100, child: Center(child: _art(kind))),
        ]),
      ),
    );
  }

  Widget _tableRow(Map g) {
    final host = g['hostUid'] as String;
    final lobby = g['status'] == 'lobby';
    final full = (g['players'] as int) >= (g['max'] as int);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        Avatar(name: Profiles.peek(host)?.name ?? '', key2: host, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_kindNames[g['kind']] ?? '${g['kind']}', style: plex(14.5, w: FontWeight.w700, color: Y.ink)),
            Text('${host == me ? 'أنت' : (Profiles.peek(host)?.name ?? '...')} · ${g['players']}/${g['max']} · ${lobby ? 'بانتظار لاعبين' : 'جارية'}', style: plex(11.5, color: Y.muted)),
          ]),
        ),
        GestureDetector(
          onTap: lobby && full && host != me ? null : () => host == me ? _open(g['id'] as String) : _join(g),
          child: Opacity(
            opacity: lobby && full && host != me ? .45 : 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: lobby ? Y.mint : Y.bg, borderRadius: BorderRadius.circular(14)),
              child: Text(host == me ? 'فتح' : (lobby ? 'انضمام' : 'مشاهدة'), style: plex(13, w: FontWeight.w600, color: lobby ? Colors.white : Y.ink)),
            ),
          ),
        ),
      ]),
    );
  }
}
