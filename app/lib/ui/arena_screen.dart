import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import 'game_screen.dart';
import 'widgets.dart';

class ArenaScreen extends StatefulWidget {
  const ArenaScreen({super.key});
  @override
  State<ArenaScreen> createState() => _ArenaScreenState();
}

class _ArenaScreenState extends State<ArenaScreen> {
  Map? data;
  String? failure;
  bool fetching = false;
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (fetching) return;
    fetching = true;
    try {
      final response = await Api.i.get('/games/standings') as Map;
      if (!mounted) return;
      setState(() {
        data = response;
        failure = null;
      });
      await Future.wait((response['leaders'] as List)
          .cast<Map>()
          .map((entry) => Profiles.get(entry['uid'] as String)));
      if (mounted) setState(() {});
    } on ApiException catch (e) {
      if (mounted) setState(() => failure = e.message);
    } finally {
      fetching = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xff10172c),
        appBar: AppBar(
            backgroundColor: const Color(0xff10172c),
            title: Text('سجل المنافسة', style: kufi(18))),
        body: SafeArea(
            child: data == null
                ? (failure == null
                    ? const Loading()
                    : ErrorBox(message: failure!, onRetry: _refresh))
                : RefreshIndicator(
                    onRefresh: _refresh, child: ArenaResults(data!))),
      );
}

class ArenaResults extends StatelessWidget {
  final Map data;
  const ArenaResults(this.data, {super.key});
  @override
  Widget build(BuildContext context) {
    final t = data['totals'] as Map;
    final recent = (data['recent'] as List).cast<Map>();
    final leaders = (data['leaders'] as List).cast<Map>();
    final goals = [
      ('الفوز الأول', t['wins'] as int, 1, Icons.military_tech_rounded),
      ('تجربة ثلاث ألعاب', t['variety'] as int, 3, Icons.interests_rounded),
      ('خمس مباريات في ٧ أيام', t['weekly'] as int, 5, Icons.bolt_rounded),
      ('عشرة انتصارات', t['wins'] as int, 10, Icons.emoji_events_rounded),
    ];
    Widget heading(String s) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 9),
        child: Text(s, style: kufi(16, color: Colors.white)));
    const muted = Color(0xffa5b1d1);
    return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
        children: [
          Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xff2a4471), Color(0xff26244b)]),
                  borderRadius: BorderRadius.circular(22)),
              child: Row(children: [
                const Icon(Icons.workspace_premium_rounded,
                    color: Color(0xffffcf71), size: 46),
                const SizedBox(width: 16),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('${t['wins']} انتصار',
                          style: kufi(22, color: Colors.white)),
                      Text('من ${t['played']} مباراة في الطاولات العامة',
                          style: plex(14, color: Colors.white70)),
                    ])),
              ])),
          heading('إنجازاتك'),
          for (final (label, value, goal, icon) in goals)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(children: [
                  Icon(icon, color: value >= goal ? Y.gold : muted),
                  const SizedBox(width: 14),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(label, style: plex(14, color: Colors.white)),
                        const SizedBox(height: 8),
                        ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: LinearProgressIndicator(
                                minHeight: 5,
                                value: (value / goal).clamp(0.0, 1.0),
                                backgroundColor: Colors.white12,
                                color: value >= goal ? Y.gold : Y.mint)),
                      ])),
                  const SizedBox(width: 18),
                  Text('${value.clamp(0, goal)} / $goal',
                      textDirection: TextDirection.ltr,
                      style: plex(13, color: muted)),
                ])),
          heading('الأكثر فوزًا في آخر ٧ أيام'),
          if (leaders.isEmpty)
            Text('لا توجد انتصارات على الطاولات العامة هذا الأسبوع.',
                style: plex(14, color: muted)),
          for (final (i, l) in leaders.indexed)
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                    backgroundColor: i < 3 ? Y.gold : Colors.white12,
                    child: Text('${i + 1}',
                        style: plex(16, color: i < 3 ? Y.ink : Colors.white))),
                title: Text(Profiles.peek(l['uid'] as String)?.name ?? 'لاعب',
                    style: plex(15, color: Colors.white)),
                trailing:
                    Text('${l['wins']} فوز', style: plex(14, color: Y.mint))),
          heading('آخر المباريات'),
          if (recent.isEmpty)
            Text('ستظهر نتيجتك عند انتهاء أول مباراة عامة.',
                style: plex(14, color: muted)),
          for (final row in recent)
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(gameKindNames[row['kind']] ?? 'مباراة',
                    style: plex(15, color: Colors.white)),
                subtitle: Text(
                    MaterialLocalizations.of(context).formatShortDate(
                        DateTime.parse(row['finishedAt'] as String).toLocal()),
                    style: plex(12, color: muted)),
                trailing: Text(
                    const {
                          'win': 'فوز',
                          'draw': 'تعادل',
                          'loss': 'خسارة'
                        }[row['result']] ??
                        '',
                    style: plex(14,
                        color: row['result'] == 'win' ? Y.mint : muted))),
          const Divider(color: Colors.white12),
          Text(
              'تشمل النتائج الشطرنج ولودو والكاروم والدومينو وألعاب الورق العامة. لا تُحتسب الغرف الخاصة أو الجولات الملغاة.',
              style: plex(12, color: muted)),
        ]);
  }
}
