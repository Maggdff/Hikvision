import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import 'widgets.dart';

Widget _shell(String title, Widget body, {List<Widget>? actions}) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(backgroundColor: Y.bg, elevation: 0, iconTheme: const IconThemeData(color: Y.ink), title: Text(title, style: kufi(18, color: Y.ink)), actions: actions),
        body: body,
      ),
    );

/// مركز المضيف: أرقام آخر 7 أيام للهدايا المستلمة ومخطط يومي.
class HostCenterScreen extends StatefulWidget {
  const HostCenterScreen({super.key});
  @override
  State<HostCenterScreen> createState() => _HostCenterScreenState();
}

class _HostCenterScreenState extends State<HostCenterScreen> {
  Map? d;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/me/host-center') as Map;
      if (mounted) setState(() { d = r; error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Widget _stat(String label, Object v) => Expanded(
        child: Column(children: [
          Text('$v', style: kufi(21, color: Y.ink)),
          const SizedBox(height: 2),
          Text(label, style: plex(11.5, color: Y.muted)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final x = d;
    if (error != null) return _shell('مركز المضيف', ErrorBox(message: error!, onRetry: _load));
    if (x == null) return _shell('مركز المضيف', const Loading());
    final daily = (x['daily'] as List).cast<Map>();
    final maxV = daily.fold<int>(1, (m, e) => (e['coins'] as int) > m ? e['coins'] as int : m);
    return _shell(
      'مركز المضيف',
      ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Text('هدايا مستلمة (آخر 7 أيام)', style: plex(12.5, color: Y.muted)),
            const SizedBox(height: 4),
            Text('${x['coins7d']}', style: kufi(34, color: Y.mintDark)),
            const SizedBox(height: 14),
            Row(children: [_stat('عدد الهدايا', x['gifts7d']!), _stat('الداعمون', x['supporters7d']!), _stat('المتابعون', x['followers']!), _stat('الغرف', x['rooms']!)]),
          ]),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الأيام الأخيرة', style: plex(14, w: FontWeight.w700, color: Y.ink)),
            const SizedBox(height: 14),
            SizedBox(
              height: 130,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final e in daily)
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Text('${e['coins']}', style: plex(9.5, color: Y.muted)),
                      const SizedBox(height: 3),
                      Container(
                        height: 6 + 84.0 * (e['coins'] as int) / maxV,
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(6)),
                      ),
                      const SizedBox(height: 4),
                      Text((e['day'] as String).substring(8), style: plex(10.5, color: Y.sub)),
                    ]),
                  ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        Text('إجمالي الهدايا المستلمة منذ البداية: ${x['coinsTotal']} عملة', textAlign: TextAlign.center, style: plex(12.5, color: Y.sub)),
      ]),
    );
  }
}

/// الفعاليات: الجارية والقادمة، والمشرف يضيف/يحذف.
class EventsScreen extends StatefulWidget {
  final bool isAdmin;
  const EventsScreen({super.key, this.isAdmin = false});
  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  List<Map>? events;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/events') as Map;
      if (mounted) setState(() { events = (r['events'] as List).cast<Map>(); error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  String _fmt(String iso) {
    final t = DateTime.parse(iso).toLocal();
    return '${t.day}/${t.month} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _add() async {
    final title = TextEditingController(), desc = TextEditingController(), start = TextEditingController(text: '1'), dur = TextEditingController(text: '2');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: Y.card,
          title: Text('فعالية جديدة', style: kufi(17, color: Y.ink)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, maxLength: 60, decoration: const InputDecoration(labelText: 'العنوان')),
              TextField(controller: desc, maxLength: 400, maxLines: 2, decoration: const InputDecoration(labelText: 'الوصف')),
              TextField(controller: start, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تبدأ بعد (ساعات)')),
              TextField(controller: dur, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المدة (ساعات)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نشر')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final s = double.tryParse(start.text) ?? 1, h = double.tryParse(dur.text) ?? 2;
    final st = DateTime.now().toUtc().add(Duration(minutes: (s * 60).round()));
    try {
      await Api.i.post('/admin/events', body: {
        'title': title.text.trim(), 'description': desc.text.trim(),
        'startsAt': st.toIso8601String(), 'endsAt': st.add(Duration(minutes: (h * 60).round())).toIso8601String(),
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _shell(
      'الفعاليات',
      error != null
          ? ErrorBox(message: error!, onRetry: _load)
          : events == null
              ? const Loading()
              : events!.isEmpty
                  ? Center(child: Text('لا توجد فعاليات حاليًا', style: plex(13, color: Y.muted)))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: events!.length,
                      itemBuilder: (_, i) {
                        final e = events![i];
                        final live = e['live'] == true;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Flexible(child: Text(e['title'] as String, style: plex(15, w: FontWeight.w700, color: Y.ink))),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                                    decoration: BoxDecoration(color: live ? Y.mint : Y.bg, borderRadius: BorderRadius.circular(8)),
                                    child: Text(live ? 'جارية الآن' : 'قريبًا', style: plex(10.5, w: FontWeight.w600, color: live ? Colors.white : Y.sub)),
                                  ),
                                ]),
                                if ((e['description'] as String).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(e['description'] as String, style: plex(12.5, color: Y.sub, height: 1.5))),
                                const SizedBox(height: 6),
                                Text('${_fmt(e['startsAt'] as String)}  →  ${_fmt(e['endsAt'] as String)}', style: plex(11.5, color: Y.muted)),
                              ]),
                            ),
                            if (widget.isAdmin)
                              GestureDetector(
                                onTap: () async {
                                  try {
                                    await Api.i.delete('/admin/events/${e['id']}');
                                    await _load();
                                  } on ApiException catch (x) {
                                    if (mounted) toast(context, x.message);
                                  }
                                },
                                child: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                              ),
                          ]),
                        );
                      },
                    ),
      actions: widget.isAdmin ? [IconButton(onPressed: _add, icon: const Icon(Icons.add_rounded))] : null,
    );
  }
}

/// شريط الشارات (للملف الشخصي): المكتسبة ملوّنة وغير المكتسبة باهتة مع تلميح.
class BadgesStrip extends StatefulWidget {
  final String uid;
  const BadgesStrip({super.key, required this.uid});
  @override
  State<BadgesStrip> createState() => _BadgesStripState();
}

class _BadgesStripState extends State<BadgesStrip> {
  List<Map> badges = [];

  static const _icons = {
    'first_gift': Icons.card_giftcard_rounded, 'supporter': Icons.volunteer_activism_rounded, 'star': Icons.star_rounded,
    'popular': Icons.favorite_rounded, 'social': Icons.people_alt_rounded, 'host': Icons.mic_rounded,
    'family': Icons.groups_rounded, 'inviter': Icons.person_add_rounded, 'vip': Icons.workspace_premium_rounded,
  };

  @override
  void initState() {
    super.initState();
    Api.i.get('/users/${widget.uid}/badges').then((r) {
      if (mounted) setState(() => badges = ((r as Map)['badges'] as List).cast<Map>());
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
      child: Wrap(spacing: 14, runSpacing: 12, children: [
        for (final b in badges)
          GestureDetector(
            onTap: () => toast(context, '${b['title']} — ${b['hint']}'),
            child: Opacity(
              opacity: b['earned'] == true ? 1 : .3,
              child: Column(children: [
                Container(
                  width: 46, height: 46,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Y.gold.withValues(alpha:.25)),
                  child: Icon(_icons[b['id']] ?? Icons.emoji_events_rounded, color: Y.gold),
                ),
                const SizedBox(height: 4),
                Text(b['title'] as String, style: plex(10.5, color: Y.ink)),
              ]),
            ),
          ),
      ]),
    );
  }
}
