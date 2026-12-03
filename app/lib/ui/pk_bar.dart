import 'dart:async';
import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/colors.dart';
import '../core/models.dart';
import 'widgets.dart';

/// شريط تحدّي PK أعلى الغرفة: النقاط والعدّ التنازلي، وقبول/رفض الدعوة لمالك الغرفة المدعوّة.
class PkBar extends StatefulWidget {
  final String roomId;
  final PkInfo pk;
  final bool isOwner;
  final VoidCallback onChanged;
  const PkBar({super.key, required this.roomId, required this.pk, required this.isOwner, required this.onChanged});
  @override
  State<PkBar> createState() => _PkBarState();
}

class _PkBarState extends State<PkBar> {
  Timer? t;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  int _left() {
    final e = widget.pk.endsAt;
    if (e == null) return 0;
    // يُقاس من لحظة وصول الحالة لتجنب فرق ساعة الجهاز
    final remainAtReceipt = e.difference(widget.pk.receivedAt).inSeconds;
    final passed = DateTime.now().difference(widget.pk.receivedAt).inSeconds;
    return (remainAtReceipt - passed).clamp(0, 99999);
  }

  String _mmss(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  Future<void> _act(String action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await Api.i.post('/rooms/${widget.roomId}/pk/${widget.pk.id}/$action');
      widget.onChanged();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _btn(String label, VoidCallback onTap, {bool filled = true}) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(color: filled ? C.amber : Colors.white.withValues(alpha: .15), borderRadius: BorderRadius.circular(14)),
          child: Text(label, style: plex(12.5, w: FontWeight.w700, color: filled ? C.onAmber : Colors.white)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.pk;
    Widget body;
    if (p.status == 'pending') {
      final incoming = p.side == 'b';
      body = Row(children: [
        Expanded(
          child: Text(incoming ? 'غرفة «${p.otherTitle}» تتحداك في PK (${p.durationS ~/ 60} د)' : 'بانتظار رد «${p.otherTitle}» على تحدي PK…',
              maxLines: 2, overflow: TextOverflow.ellipsis, style: plex(12.5, w: FontWeight.w600, color: Colors.white)),
        ),
        if (incoming && widget.isOwner) ...[
          const SizedBox(width: 8),
          _btn('قبول', () => _act('accept')),
          const SizedBox(width: 6),
          _btn('رفض', () => _act('decline'), filled: false),
        ] else if (!incoming && widget.isOwner) ...[
          const SizedBox(width: 8),
          _btn('إلغاء', () => _act('cancel'), filled: false),
        ],
      ]);
    } else {
      final total = (p.mine + p.theirs).clamp(1, 1 << 30);
      final frac = p.mine == 0 && p.theirs == 0 ? .5 : p.mine / total;
      final ended = p.status == 'ended';
      final label = ended
          ? (p.result == 'win' ? 'فزتم في التحدي' : p.result == 'lose' ? 'خسرتم التحدي' : 'تعادل')
          : _mmss(_left());
      body = Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Text(groupedNumber(p.mine), style: plex(13, w: FontWeight.w800, color: Colors.white)),
          Expanded(child: Center(child: Text('PK  $label', style: plex(12.5, w: FontWeight.w800, color: ended ? C.amber : Colors.white)))),
          Text(groupedNumber(p.theirs), style: plex(13, w: FontWeight.w800, color: Colors.white)),
        ]),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 8,
            child: Row(children: [
              Expanded(flex: (frac * 1000).round().clamp(1, 999), child: Container(color: const Color(0xFF2FB7C9))),
              Expanded(flex: ((1 - frac) * 1000).round().clamp(1, 999), child: Container(color: const Color(0xFFE0457B))),
            ]),
          ),
        ),
        const SizedBox(height: 3),
        Row(children: [
          Text('غرفتنا', style: plex(10.5, color: Colors.white70)),
          const Spacer(),
          if (!ended && widget.isOwner) GestureDetector(onTap: () => _act('cancel'), child: Text('إنهاء', style: plex(10.5, color: Colors.white70))),
          if (!ended && widget.isOwner) const Spacer(),
          Flexible(child: Text(p.otherTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(10.5, color: Colors.white70))),
        ]),
      ]);
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: .5), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white24)),
      child: body,
    );
  }
}

/// اختيار غرفة وتحديد المدة لإرسال تحدّي PK.
class PkPicker extends StatefulWidget {
  final String roomId;
  const PkPicker({super.key, required this.roomId});
  @override
  State<PkPicker> createState() => _PkPickerState();
}

class _PkPickerState extends State<PkPicker> {
  List<Map>? rooms;
  int minutes = 5;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/rooms') as Map;
      final list = (r['rooms'] as List).cast<Map>().where((x) => x['id'] != widget.roomId && x['isPrivate'] != true).toList();
      if (mounted) setState(() => rooms = list);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر تحميل الغرف');
    }
  }

  Future<void> _send(Map room) async {
    try {
      await Api.i.post('/rooms/${widget.roomId}/pk', body: {'targetRoomId': room['id'], 'minutes': minutes});
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('تحدّي PK', style: kufi(17)),
          const SizedBox(height: 4),
          Text('يُحسب الفوز بقيمة الهدايا المستلمة في كل غرفة خلال المدة.', style: plex(12, color: C.muted)),
          const SizedBox(height: 12),
          Row(children: [
            for (final m in const [3, 5, 10])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: GestureDetector(
                  onTap: () => setState(() => minutes = m),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(color: minutes == m ? C.amber : C.surface2, borderRadius: BorderRadius.circular(14)),
                    child: Text('$m د', style: plex(13, w: FontWeight.w700, color: minutes == m ? C.onAmber : C.cream)),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          if (error != null) Text(error!, style: plex(13, color: C.muted))
          else if (rooms == null) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(color: C.amber)))
          else if (rooms!.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text('لا توجد غرف عامة أخرى مفتوحة الآن', style: plex(13, color: C.muted)))
          else
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .4),
              child: ListView(shrinkWrap: true, children: [
                for (final r in rooms!)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(r['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(14)),
                    trailing: Text('تحدّي', style: plex(13, w: FontWeight.w700, color: C.amber)),
                    onTap: () => _send(r),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}
