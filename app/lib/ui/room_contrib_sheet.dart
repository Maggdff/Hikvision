import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'widgets.dart';

/// المساهمات الماسية: ترتيب أكثر من أهدى الغرفة، خلال 24 ساعة أو الإجمالي (على نمط YoHo).
class RoomContribSheet extends StatefulWidget {
  final String roomId;
  const RoomContribSheet({super.key, required this.roomId});
  @override
  State<RoomContribSheet> createState() => _RoomContribSheetState();
}

class _RoomContribSheetState extends State<RoomContribSheet> {
  bool day = true;
  bool loading = true;
  String? error;
  int total = 0;
  List<Map> rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final r = await Api.i.get('/rooms/${widget.roomId}/contributors?range=${day ? 'day' : 'all'}') as Map;
      final list = (r['rows'] as List).cast<Map>();
      await Future.wait([for (final x in list) Profiles.get(x['uid'] as String)]);
      if (!mounted) return;
      setState(() { total = (r['total'] as num).toInt(); rows = list; loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { error = e.message; loading = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'تعذّر التحميل'; loading = false; });
    }
  }

  Widget _toggle(String label, bool on, VoidCallback f) => Expanded(
        child: GestureDetector(
          onTap: f,
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(10)),
            child: Text(label, style: plex(15, w: on ? FontWeight.w800 : FontWeight.w500, color: on ? Y.ink : Y.muted)),
          ),
        ),
      );

  Widget _rank(int i) {
    const medals = [Color(0xFFF6B93B), Color(0xFF9DB4E8), Color(0xFFE08A3C)];
    if (i < 3) {
      return Container(
        width: 34, height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: medals[i]),
        child: Text('${i + 1}', style: plex(15, w: FontWeight.w800, color: Colors.white)),
      );
    }
    return SizedBox(width: 34, child: Center(child: Text('${i + 1}', style: plex(20, w: FontWeight.w800, color: Y.muted))));
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height * .72;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        height: h,
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
        child: Column(children: [
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('المساهمات الماسية', style: kufi(19, color: Y.ink)),
                const SizedBox(height: 4),
                Container(width: 22, height: 3.5, decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(2))),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(color: Y.bg, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              _toggle('24 ساعة', day, () { if (!day) { day = true; _load(); } }),
              _toggle('الإجمالي', !day, () { if (day) { day = false; _load(); } }),
            ]),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: loading
                ? const Loading()
                : error != null
                    ? ErrorBox(message: error!, onRetry: _load)
                    : rows.isEmpty
                        ? Center(child: Text('لا مساهمات بعد', style: plex(14, color: Y.muted)))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            itemCount: rows.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: Y.line),
                            itemBuilder: (_, i) {
                              final uid = rows[i]['uid'] as String;
                              final name = Profiles.peek(uid)?.name ?? '';
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Row(children: [
                                  _rank(i),
                                  const SizedBox(width: 12),
                                  Avatar(name: name, key2: uid, size: 46),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(15, w: FontWeight.w700, color: Y.ink))),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                    decoration: BoxDecoration(color: const Color(0xFFF3ECFF), borderRadius: BorderRadius.circular(14)),
                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                      const DiamondIcon(15, color: Color(0xFF29B6F6)),
                                      const SizedBox(width: 6),
                                      Text(compactNumber((rows[i]['coins'] as num).toInt()), style: plex(14, w: FontWeight.w800, color: const Color(0xFFE0399B))),
                                    ]),
                                  ),
                                ]),
                              );
                            },
                          ),
          ),
          Container(
            height: 62,
            alignment: Alignment.center,
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Y.line))),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(day ? 'حصلت الغرفة خلال 24 ساعة على: ' : 'الإجمالي في الغرفة: ', style: plex(14, color: Y.sub)),
              const DiamondIcon(15, color: Color(0xFF29B6F6)),
              const SizedBox(width: 4),
              Text(compactNumber(total), style: plex(16, w: FontWeight.w800, color: const Color(0xFFE0399B))),
            ]),
          ),
        ]),
      ),
    );
  }
}
