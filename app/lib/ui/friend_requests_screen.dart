import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import 'widgets.dart';

/// طلبات الصداقة = من يتابعني ولا أتابعه؛ المتابعة المتبادلة تجعلنا أصدقاء.
class FriendRequestsScreen extends StatefulWidget {
  const FriendRequestsScreen({super.key});
  @override
  State<FriendRequestsScreen> createState() => _FriendRequestsScreenState();
}

class _FriendRequestsScreenState extends State<FriendRequestsScreen> {
  List<String>? uids;
  String? error;
  final Set<String> busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/me/friend-requests') as Map;
      final l = (r['uids'] as List).cast<String>();
      for (final u in l) {
        if (Profiles.peek(u) == null) Profiles.get(u).then((_) { if (mounted) setState(() {}); });
      }
      if (mounted) setState(() { uids = l; error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _accept(String u) async {
    if (busy.contains(u)) return;
    setState(() => busy.add(u));
    try {
      await Api.i.put('/follows/$u');
      if (mounted) setState(() => uids!.remove(u));
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
    if (mounted) setState(() => busy.remove(u));
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(backgroundColor: Y.bg, elevation: 0, iconTheme: const IconThemeData(color: Y.ink), title: Text('طلبات الصداقة', style: kufi(18, color: Y.ink))),
        body: error != null
            ? ErrorBox(message: error!, onRetry: _load)
            : uids == null
                ? const Loading()
                : uids!.isEmpty
                    ? Center(child: Text('لا توجد طلبات', style: plex(13, color: Y.muted)))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        itemCount: uids!.length,
                        itemBuilder: (_, i) {
                          final u = uids![i];
                          final name = Profiles.peek(u)?.name ?? '';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(14)),
                            child: Row(children: [
                              Avatar(name: name, key2: u, size: 46),
                              const SizedBox(width: 10),
                              Expanded(child: Text(name.isEmpty ? '…' : name, style: plex(14, w: FontWeight.w600, color: Y.ink))),
                              GestureDetector(
                                onTap: () => _accept(u),
                                child: Container(
                                  height: 34, padding: const EdgeInsets.symmetric(horizontal: 16), alignment: Alignment.center,
                                  decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(17)),
                                  child: Text('متابعة بالمثل', style: plex(12.5, w: FontWeight.w700, color: Colors.white)),
                                ),
                              ),
                            ]),
                          );
                        },
                      ),
      ),
    );
  }
}
