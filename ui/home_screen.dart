import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'room_screen.dart';
import 'widgets.dart';

const _countries = <MapEntry<String, String>>[
  MapEntry('YE', 'اليمن'),
  MapEntry('EG', 'مصر'),
  MapEntry('IQ', 'العراق'),
  MapEntry('AE', 'الإمارات'),
];

/// الرئيسية بأسلوب YoHo: خلفية فاتحة، تبويبات علوية (متعلق | شعبي | المجاورون) بمؤشر نعناعي،
/// وشبكة غرف من عمودين ببطاقات مربعة.
class HomeScreen extends StatefulWidget {
  /// يُستدعى عند الضغط على أيقونة الكأس (لوحة الصدارة)؛ يمرّره `Shell` للانتقال إلى تبويب الاستكشاف.
  final VoidCallback? onOpenRanking;
  const HomeScreen({super.key, this.onOpenRanking});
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
    setState(() { loading = true; error = null; });
    try {
      String path = '/rooms';
      if (tab == 1) {
        path = '/rooms?scope=following';
      } else if (tab == 2) {
        final uid = FirebaseAuth.instance.currentUser!.uid;
        final me = await Profiles.get(uid);
        if (me.country == null) throw ApiException(0, 'no_country');
        path = '/rooms?country=${me.country}';
      } else if (chip != null) {
        path = '/rooms?country=$chip';
      }
      final r = await Api.i.get(path) as Map;
      final list = (r['rooms'] as List).map((e) => RoomSummary.fromJson(e as Map)).toList();
      List<PromoBanner> bs = banners;
      if (tab == 0 && chip == null) {
        try {
          final b = await Api.i.get('/banners') as Map;
          bs = (b['banners'] as List).map((e) => PromoBanner.fromJson(e as Map)).toList();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() { rooms = list; banners = bs; loading = false; });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.code == 'no_country' ? 'حدّد دولتك في ملفك الشخصي لعرض غرف المجاورين' : e.message;
        loading = false;
      });
    }
  }

  // ───────────────────────── الشريط العلوي ─────────────────────────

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
        padding: const EdgeInsetsDirectional.only(end: 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 160),
            style: kufi(on ? 21 : 16, w: on ? FontWeight.w700 : FontWeight.w500, color: on ? C.textDark : C.textSub, height: 1.3),
            child: Text(label),
          ),
          const SizedBox(height: 3),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: on ? 20 : 0,
            height: 4,
            decoration: BoxDecoration(color: C.mint, borderRadius: BorderRadius.circular(2)),
          ),
        ]),
      ),
    );
  }

  Widget _action({required String label, required VoidCallback onTap, required Widget child}) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(width: 38, height: 40, child: Center(child: child)),
        ),
      );

  Widget _header() {
    if (searching) {
      return Row(children: [
        Expanded(
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: C.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: C.hairline),
            ),
            child: Row(children: [
              const Icn(Ic.search, size: 18, color: C.textSub),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: searchCtl,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  style: plex(14, color: C.textDark),
                  cursorColor: C.mintDeep,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'ابحث عن غرفة',
                    hintStyle: plex(14, color: C.textSub),
                  ),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 12),
        GestureDetector(
          onTap: () => setState(() { searching = false; searchCtl.clear(); }),
          child: Text('إلغاء', style: plex(14, w: FontWeight.w500, color: C.textSub)),
        ),
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      // FittedBox يصغّر التبويبات تلقائياً على الشاشات الضيقة بدل تجاوز العرض
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _topTab(1, 'متعلق'),
            _topTab(0, 'شعبي'),
            _topTab(2, 'المجاورون'),
          ]),
        ),
      ),
      if (widget.onOpenRanking != null)
        _action(
          label: 'لوحة الصدارة',
          onTap: widget.onOpenRanking!,
          child: const Icn(Ic.trophy, size: 27, color: C.goldDeep, sw: 1.8),
        ),
      _action(
        label: 'بحث',
        onTap: () => setState(() => searching = true),
        child: const Icn(Ic.search, size: 26, color: C.textDark, sw: 1.9),
      ),
      _action(
        label: 'غرفة جديدة',
        onTap: _create,
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(gradient: C.mintGradient, borderRadius: BorderRadius.circular(11)),
          child: const Icn(Ic.plus, size: 19, color: Colors.white, sw: 2.6),
        ),
      ),
    ]);
  }

  Widget _chip(String label, bool on, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsetsDirectional.only(end: 8),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? C.textDark : C.card,
            borderRadius: BorderRadius.circular(17),
            border: on ? null : Border.all(color: C.hairline),
          ),
          child: Text(label, style: plex(13, w: FontWeight.w600, color: on ? Colors.white : C.textSub)),
        ),
      );

  Future<void> _create() async {
    final title = TextEditingController();
    final pass = TextEditingController();
    final ok = await _askDialog(
      context,
      title: 'غرفة جديدة',
      okLabel: 'إنشاء',
      fields: [
        _field(title, 'اسم الغرفة', maxLength: 40),
        const SizedBox(height: 10),
        _field(pass, 'كلمة مرور (اختياري)', obscure: true),
      ],
    );
    if (ok != true || title.text.trim().length < 2) return;
    try {
      final r = await Api.i.post('/rooms', body: {
        'title': title.text.trim(),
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

  // ───────────────────────── الجسم ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final q = searchCtl.text.trim();
    final shown = (rooms ?? const <RoomSummary>[]).where((r) => q.isEmpty || r.title.contains(q)).toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: C.lightBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
              child: SizedBox(height: 52, child: _header()),
            ),
            Expanded(
              child: RefreshIndicator(
                color: C.mintDeep,
                backgroundColor: C.card,
                onRefresh: _load,
                child: _body(shown),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  static const _gap = 12.0;
  static const _side = 16.0;
  static const _titleH = 34.0; // مساحة عنوان الغرفة تحت البطاقة

  SliverGridDelegate _gridDelegate(double maxWidth) {
    final cell = (maxWidth - _side * 2 - _gap) / 2;
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 2,
      crossAxisSpacing: _gap,
      mainAxisSpacing: 6,
      mainAxisExtent: cell + _titleH, // البطاقة مربعة (AspectRatio 1) + العنوان
    );
  }

  Widget _body(List<RoomSummary> shown) {
    if (loading && rooms == null) {
      return LayoutBuilder(
        builder: (_, c) => GridView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(_side, 14, _side, 16),
          gridDelegate: _gridDelegate(c.maxWidth),
          itemCount: 6,
          itemBuilder: (_, __) => const _SkeletonCard(),
        ),
      );
    }
    if (error != null) {
      return ListView(children: [SizedBox(height: 320, child: _ErrorView(message: error!, onRetry: _load))]);
    }
    return LayoutBuilder(builder: (context, c) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(_side, 12, _side, 16),
        children: [
          if (tab == 0 && banners.isNotEmpty && !searching) _banner(banners.first),
          if (tab == 0 && !searching) ...[
            SizedBox(
              height: 34,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                _chip('رائج', chip == null, () { setState(() => chip = null); _load(); }),
                for (final k in _countries) _chip(k.value, chip == k.key, () { setState(() => chip = k.key); _load(); }),
              ]),
            ),
            const SizedBox(height: 14),
          ],
          if (shown.isEmpty)
            _EmptyView(text: tab == 1 ? 'لا توجد غرف لمن تتابعهم الآن' : 'لا توجد غرف مفتوحة الآن')
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: _gridDelegate(c.maxWidth),
              itemCount: shown.length,
              itemBuilder: (_, i) => _RoomCard(room: shown[i], onClose: _load),
            ),
        ],
      );
    });
  }

  Widget _banner(PromoBanner b) => Container(
        height: 116,
        margin: const EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        decoration: BoxDecoration(
          gradient: C.mintGradient,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [BoxShadow(color: C.mint.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Stack(clipBehavior: Clip.none, children: [
          PositionedDirectional(
            bottom: -36,
            end: -30,
            child: Icn(Ic.crown, size: 118, color: Colors.white.withValues(alpha: 0.35), sw: 1.2),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: kufi(21, w: FontWeight.w700, color: C.textDark, height: 1.35)),
            if (b.subtitle != null) ...[
              const SizedBox(height: 6),
              Text(b.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(12.5, w: FontWeight.w500, color: C.textDark.withValues(alpha: 0.75))),
            ],
          ]),
        ]),
      );
}

// ───────────────────────── مكوّنات مساعدة ─────────────────────────

Widget _field(TextEditingController c, String hint, {int? maxLength, bool obscure = false}) => TextField(
      controller: c,
      maxLength: maxLength,
      obscureText: obscure,
      style: plex(14, color: C.textDark),
      cursorColor: C.mintDeep,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: plex(14, color: C.textSub),
        counterStyle: plex(11, color: C.textFaint),
        filled: true,
        fillColor: C.cardSoft,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.mint, width: 1.4)),
      ),
    );

Future<bool?> _askDialog(
  BuildContext context, {
  required String title,
  required String okLabel,
  required List<Widget> fields,
}) =>
    showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: C.card,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(title, style: kufi(17, color: C.textDark)),
          content: Column(mainAxisSize: MainAxisSize.min, children: fields),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء', style: plex(14, color: C.textSub))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(okLabel, style: plex(14, w: FontWeight.w700, color: C.mintDeep))),
          ],
        ),
      ),
    );

class _EmptyView extends StatelessWidget {
  final String text;
  const _EmptyView({required this.text});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Column(children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: C.mintSoft, shape: BoxShape.circle),
            child: const Icn(Ic.mic, size: 32, color: C.mintDeep, sw: 1.7),
          ),
          const SizedBox(height: 14),
          Text(text, style: plex(14, color: C.textSub)),
        ]),
      );
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(message, textAlign: TextAlign.center, style: plex(14, color: C.textSub, height: 1.6)),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: onRetry,
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              alignment: Alignment.center,
              decoration: BoxDecoration(gradient: C.mintGradient, borderRadius: BorderRadius.circular(19)),
              child: Text('إعادة المحاولة', style: plex(13, w: FontWeight.w700, color: C.textDark)),
            ),
          ),
        ]),
      );
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(decoration: BoxDecoration(color: C.cardSoft, borderRadius: BorderRadius.circular(20))),
        ),
        const SizedBox(height: 10),
        Container(height: 12, width: 90, decoration: BoxDecoration(color: C.cardSoft, borderRadius: BorderRadius.circular(6))),
      ]);
}

/// شريط المقاعد المصغّر داخل البطاقة: «+» ثم دوائر متراكبة (مقعد مشغول بلون نعناعي، فارغ رمادي فاتح) ثم «...».
class _SeatStrip extends StatelessWidget {
  final int seated, slots;
  const _SeatStrip({required this.seated, required this.slots});

  static const _d = 26.0;

  Widget _dot(int i, int total) {
    BoxDecoration deco;
    Widget? child;
    if (i == 0) {
      deco = const BoxDecoration(color: Colors.white, shape: BoxShape.circle);
      child = const Icn(Ic.plus, size: 15, color: C.textDark, sw: 2.4);
    } else if (i == total - 1) {
      deco = BoxDecoration(color: const Color(0xFF6B7280).withValues(alpha: 0.92), shape: BoxShape.circle);
      child = const Icn(Ic.more, size: 16, color: Colors.white, sw: 3);
    } else if (i - 1 < seated) {
      deco = const BoxDecoration(gradient: C.mintGradient, shape: BoxShape.circle);
      child = const Icn(Ic.user, size: 14, color: Colors.white, sw: 2);
    } else {
      deco = const BoxDecoration(color: Color(0xFFE6E9EE), shape: BoxShape.circle);
    }
    return Container(
      width: _d,
      height: _d,
      alignment: Alignment.center,
      decoration: deco.copyWith(border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 1.2)),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = slots + 2;
    return SizedBox(
      height: _d,
      child: LayoutBuilder(builder: (_, c) {
        final step = ((c.maxWidth - _d) / (total - 1)).clamp(10.0, _d * 0.74).toDouble();
        return Stack(clipBehavior: Clip.none, children: [
          for (var i = 0; i < total; i++) PositionedDirectional(start: i * step, top: 0, child: _dot(i, total)),
        ]);
      }),
    );
  }
}

class _RoomCard extends StatelessWidget {
  final RoomSummary room;
  final VoidCallback onClose;
  const _RoomCard({required this.room, required this.onClose});

  Future<void> _open(BuildContext context) async {
    String? pw;
    if (room.isPrivate) {
      final c = TextEditingController();
      final ok = await _askDialog(
        context,
        title: 'غرفة خاصة',
        okLabel: 'دخول',
        fields: [_field(c, 'كلمة المرور', obscure: true)],
      );
      if (ok != true) return;
      pw = c.text;
    }
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(roomId: room.id, title: room.title, password: pw)));
    onClose();
  }

  @override
  Widget build(BuildContext context) {
    final cover = C.coverFor(room.id);
    final tag = room.isPrivate ? 'خاصة' : (room.topic?.isNotEmpty == true ? room.topic! : 'مباشر');
    final letter = String.fromCharCode(room.title.trim().isEmpty ? 0x645 : room.title.trim().runes.first);
    final slots = room.maxSeats <= 0 ? 7 : (room.maxSeats < 7 ? room.maxSeats : 7);
    final seated = room.seatedCount < 0 ? 0 : (room.seatedCount > slots ? slots : room.seatedCount);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: cover),
              boxShadow: [BoxShadow(color: cover[0].withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 5))],
            ),
            child: Stack(fit: StackFit.expand, children: [
              PositionedDirectional(
                top: -34,
                end: -34,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.10)),
                ),
              ),
              Center(child: Text(letter, style: kufi(58, w: FontWeight.w800, color: Colors.white.withValues(alpha: 0.30)))),
              // شريط سفلي شفاف متدرّج يحمل المقاعد والعدّاد والتصنيف
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 22, 8, 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black.withValues(alpha: 0.58)],
                    ),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    _SeatStrip(seated: seated, slots: slots),
                    const SizedBox(height: 7),
                    Row(children: [
                      Container(
                        height: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: C.tagColor(tag), borderRadius: BorderRadius.circular(9)),
                        child: Text(tag, style: plex(12, w: FontWeight.w700, color: Colors.white, height: 1.2)),
                      ),
                      const Spacer(),
                      Row(textDirection: TextDirection.ltr, mainAxisSize: MainAxisSize.min, children: [
                        Text(
                          '${room.seatedCount}',
                          style: plex(20, w: FontWeight.w800, color: Colors.white, height: 1.1).copyWith(
                            shadows: const [Shadow(color: Color(0x66000000), blurRadius: 4)],
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icn(Ic.bars, size: 15, color: C.mint, sw: 2.6),
                      ]),
                    ]),
                  ]),
                ),
              ),
              if (room.isPrivate)
                PositionedDirectional(
                  top: 8,
                  end: 8,
                  child: Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: C.glassDark, shape: BoxShape.circle),
                    child: const Icn(Ic.lock, size: 14, color: Colors.white, sw: 2),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 9),
        Text(
          room.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.start,
          style: plex(14, w: FontWeight.w600, color: C.textDark),
        ),
      ]),
    );
  }
}
