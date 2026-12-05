import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import 'chat_screen.dart';
import 'widgets.dart';

class _Thread {
  final String peer, lastBody;
  final int unread;
  final DateTime? at;
  _Thread(Map j)
      : peer = j['peerUid'] as String,
        lastBody = j['lastBody'] as String,
        unread = (j['unread'] as num).toInt(),
        at = DateTime.tryParse((j['lastAt'] ?? '') as String)?.toLocal();
}

/// قائمة المحادثات الخاصة. تُحدَّث كل 8 ثوانٍ وعند العودة من محادثة.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  List<_Thread>? threads;
  String? error;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    _load();
    timer = Timer.periodic(const Duration(seconds: 8), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final r = await Api.i.get('/dm') as Map;
      final list = (r['threads'] as List).map((e) => _Thread(e as Map)).toList();
      for (final t in list) {
        if (Profiles.peek(t.peer) == null) {
          Profiles.get(t.peer).then((_) { if (mounted) setState(() {}); });
        }
      }
      if (mounted) setState(() { threads = list; error = null; });
    } on ApiException catch (e) {
      if (mounted && !silent) setState(() => error = e.message);
    }
  }

  String _time(DateTime? t) {
    if (t == null) return '';
    final n = DateTime.now();
    if (n.difference(t).inHours < 24 && n.day == t.day) {
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }
    return '${t.day}/${t.month}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: Y.pageGradient),
      child: SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 8), child: Text('الرسائل', style: kufi(24, color: Y.ink))),
        Expanded(
          child: error != null && threads == null
              ? ErrorBox(message: error!, onRetry: () { setState(() => error = null); _load(); })
              : threads == null
                  ? const Loading()
                  : threads!.isEmpty
                      ? Center(child: Text('لا توجد محادثات بعد', style: plex(13, color: Y.muted)))
                      : RefreshIndicator(
                          color: Y.mint,
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                            itemCount: threads!.length,
                            itemBuilder: (_, i) {
                              final t = threads![i];
                              final name = Profiles.peek(t.peer)?.name ?? '';
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () async {
                                  await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(peerUid: t.peer, peerName: name)));
                                  _load(silent: true);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: Row(children: [
                                    Avatar(name: name, key2: t.peer, size: 54),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(name, style: plex(15, w: FontWeight.w700, color: Y.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                                        const SizedBox(height: 3),
                                        Text(t.lastBody, style: plex(12.5, color: Y.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                      ]),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                      Text(_time(t.at), style: plex(11, color: Y.muted)),
                                      if (t.unread > 0) ...[
                                        const SizedBox(height: 5),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                          decoration: BoxDecoration(color: Y.pink, borderRadius: BorderRadius.circular(9)),
                                          child: Text('${t.unread}', style: plex(11, w: FontWeight.w600, color: Colors.white)),
                                        ),
                                      ],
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
