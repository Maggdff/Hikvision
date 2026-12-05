import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import 'widgets.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<Map>? tasks;
  String? error, busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/me/tasks') as Map;
      if (mounted) setState(() { tasks = (r['tasks'] as List).cast<Map>(); error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _claim(Map t) async {
    if (busyId != null) return;
    setState(() => busyId = t['id'] as String);
    try {
      final r = await Api.i.post('/me/tasks/${t['id']}/claim') as Map;
      if (mounted) toast(context, 'حصلت على ${r['reward']} عملة');
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.code == 'already_claimed' ? 'استلمتها مسبقاً' : e.message);
    }
    if (mounted) setState(() => busyId = null);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(backgroundColor: Y.bgTop, elevation: 0, iconTheme: const IconThemeData(color: Y.ink), title: Text('المهام اليومية', style: kufi(18, color: Y.ink))),
        body: error != null
            ? ErrorBox(message: error!, onRetry: _load)
            : tasks == null
                ? const Loading()
                : ListView(padding: const EdgeInsets.all(16), children: [
                    for (final t in tasks!)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(t['title'] as String, style: plex(14.5, w: FontWeight.w700, color: Y.ink)),
                              const SizedBox(height: 6),
                              Row(children: [
                                const CoinIcon(14),
                                const SizedBox(width: 5),
                                Text('${t['reward']}  ·  ${t['progress']}/${t['target']}', style: plex(12.5, color: Y.muted)),
                              ]),
                            ]),
                          ),
                          GestureDetector(
                            onTap: (t['done'] == true && t['claimed'] != true) ? () => _claim(t) : null,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                              decoration: BoxDecoration(
                                color: t['claimed'] == true ? Y.bg : (t['done'] == true ? Y.mint : Y.bg),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Text(
                                t['claimed'] == true ? 'تم' : (t['done'] == true ? 'استلام' : 'غير مكتملة'),
                                style: plex(13, w: FontWeight.w700, color: (t['done'] == true && t['claimed'] != true) ? Colors.white : Y.muted),
                              ),
                            ),
                          ),
                        ]),
                      ),
                  ]),
      ),
    );
  }
}
