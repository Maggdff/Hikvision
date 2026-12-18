import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import 'widgets.dart';

String _famErr(ApiException e) {
  switch (e.code) {
    case 'already_in_family':
      return 'أنت في عائلة بالفعل';
    case 'family_full':
      return 'العائلة ممتلئة';
    case 'family_name_taken':
      return 'اسم العائلة محجوز';
    case 'family_not_found':
      return 'العائلة غير موجودة';
    case 'forbidden':
      return 'لا تملك صلاحية لذلك';
    default:
      return e.message;
  }
}

Widget _famShell(String title, Widget body, {List<Widget>? actions}) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(backgroundColor: Y.bg, elevation: 0, iconTheme: const IconThemeData(color: Y.ink), title: Text(title, style: kufi(18, color: Y.ink)), actions: actions),
        body: body,
      ),
    );

/// نقطة الدخول: عائلتي إن وُجدت، وإلا البحث والإنشاء.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});
  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  Map? mine;
  List<Map> results = [];
  bool loading = true;
  String? error;
  final q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/me/family') as Map;
      mine = r['family'] as Map?;
      if (mine == null) await _search();
      if (mounted) setState(() { loading = false; error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { loading = false; error = e.message; });
    }
  }

  Future<void> _search() async {
    final r = await Api.i.get('/families?q=${Uri.encodeQueryComponent(q.text.trim())}') as Map;
    results = (r['families'] as List).cast<Map>();
    if (mounted) setState(() {});
  }

  Future<void> _create() async {
    final name = TextEditingController(), desc = TextEditingController();
    String emblem = '🦅';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, set) => AlertDialog(
            backgroundColor: Y.card,
            title: Text('إنشاء عائلة', style: kufi(17, color: Y.ink)),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Wrap(spacing: 8, children: [
                  for (final e in ['🦅', '🦁', '🐺', '🐉', '👑', '🔥', '⭐', '🌙'])
                    GestureDetector(
                      onTap: () => set(() => emblem = e),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: emblem == e ? Y.mint.withValues(alpha:.25) : Y.bg, borderRadius: BorderRadius.circular(10)),
                        child: Text(e, style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                ]),
                const SizedBox(height: 10),
                TextField(controller: name, maxLength: 24, decoration: const InputDecoration(labelText: 'اسم العائلة')),
                TextField(controller: desc, maxLength: 120, maxLines: 2, decoration: const InputDecoration(labelText: 'وصف (اختياري)')),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء', style: plex(14, color: Y.muted))),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('إنشاء', style: plex(14, w: FontWeight.w700, color: Y.mintDark))),
            ],
          ),
        ),
      ),
    );
    if (ok != true || name.text.trim().length < 2) return;
    try {
      await Api.i.post('/families', body: {'name': name.text.trim(), 'emblem': emblem, 'description': desc.text.trim()});
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, _famErr(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return _famShell('العائلة', const Loading());
    if (error != null) return _famShell('العائلة', ErrorBox(message: error!, onRetry: () { setState(() { loading = true; error = null; }); _load(); }));
    if (mine != null) return FamilyDetailScreen(id: mine!['id'] as String, onLeft: _load);
    return _famShell(
      'العائلة',
      Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(children: [
            Expanded(
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(22)),
                child: TextField(controller: q, onSubmitted: (_) => _search(), style: plex(14, color: Y.ink), decoration: InputDecoration(border: InputBorder.none, hintText: 'ابحث عن عائلة', hintStyle: plex(14, color: Y.muted))),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _create,
              child: Container(
                height: 44, padding: const EdgeInsets.symmetric(horizontal: 16), alignment: Alignment.center,
                decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(22)),
                child: Text('إنشاء', style: plex(14, w: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ]),
        ),
        Expanded(
          child: results.isEmpty
              ? Center(child: Text('لا توجد عائلات بعد — أنشئ أول عائلة', style: plex(13, color: Y.muted)))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: results.length,
                  itemBuilder: (_, i) {
                    final f = results[i];
                    return GestureDetector(
                      onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => FamilyDetailScreen(id: f['id'] as String, onLeft: _load)));
                        _load();
                      },
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
                        child: Row(children: [
                          Text(f['emblem'] as String, style: const TextStyle(fontSize: 30)),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(f['name'] as String, style: plex(15, w: FontWeight.w700, color: Y.ink)),
                            Text((f['description'] as String).isEmpty ? '—' : f['description'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(12, color: Y.muted)),
                          ])),
                          Text('${f['members']} عضو', style: plex(12, color: Y.sub)),
                        ]),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

class FamilyDetailScreen extends StatefulWidget {
  final String id;
  final VoidCallback? onLeft;
  const FamilyDetailScreen({super.key, required this.id, this.onLeft});
  @override
  State<FamilyDetailScreen> createState() => _FamilyDetailScreenState();
}

class _FamilyDetailScreenState extends State<FamilyDetailScreen> {
  Map? family;
  List<Map> members = [];
  String? error, myRole;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/families/${widget.id}') as Map;
      final ms = (r['members'] as List).cast<Map>();
      for (final m in ms) {
        if (Profiles.peek(m['uid'] as String) == null) {
          Profiles.get(m['uid'] as String).then((_) { if (mounted) setState(() {}); });
        }
      }
      final my = await Api.i.get('/me/family') as Map;
      if (mounted) setState(() { family = r['family'] as Map; members = ms; myRole = (my['family'] as Map?)?['id'] == widget.id ? (my['family'] as Map)['role'] as String : null; error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = _famErr(e));
    }
  }

  Future<void> _do(Future<void> Function() f, {bool pop = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await f();
      if (pop) {
        widget.onLeft?.call();
        if (mounted && Navigator.canPop(context)) Navigator.pop(context);
        return;
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, _famErr(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _manage(Map m) async {
    final uid = m['uid'] as String;
    final role = m['role'] as String;
    if (role == 'owner') return;
    final act = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Y.card,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (myRole == 'owner')
              ListTile(title: Text(role == 'admin' ? 'إزالة الإشراف' : 'ترقية إلى مشرف', style: plex(15, color: Y.ink)), onTap: () => Navigator.pop(ctx, 'role')),
            if (myRole == 'owner' || (myRole == 'admin' && role == 'member'))
              ListTile(title: Text('طرد من العائلة', style: plex(15, color: Colors.redAccent)), onTap: () => Navigator.pop(ctx, 'kick')),
          ]),
        ),
      ),
    );
    if (act == 'role') {
      await _do(() => Api.i.put('/me/family/members/$uid/role', body: {'role': role == 'admin' ? 'member' : 'admin'}));
    } else if (act == 'kick') {
      await _do(() => Api.i.delete('/me/family/members/$uid'));
    }
  }

  String _roleLabel(String r) => r == 'owner' ? 'المالك' : r == 'admin' ? 'مشرف' : 'عضو';

  @override
  Widget build(BuildContext context) {
    if (error != null) return _famShell('العائلة', ErrorBox(message: error!, onRetry: _load));
    final f = family;
    if (f == null) return _famShell('العائلة', const Loading());
    return _famShell(
      f['name'] as String,
      ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Text(f['emblem'] as String, style: const TextStyle(fontSize: 54)),
            const SizedBox(height: 6),
            Text(f['name'] as String, style: kufi(20, color: Y.ink)),
            if ((f['description'] as String).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(f['description'] as String, textAlign: TextAlign.center, style: plex(13, color: Y.sub))),
            const SizedBox(height: 6),
            Text('${members.length} عضو', style: plex(12.5, color: Y.muted)),
            const SizedBox(height: 12),
            if (myRole == null)
              GestureDetector(
                onTap: () => _do(() => Api.i.post('/families/${widget.id}/join'), pop: false),
                child: Container(
                  height: 42, alignment: Alignment.center, width: double.infinity,
                  decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(21)),
                  child: Text('انضمام', style: plex(14, w: FontWeight.w700, color: Colors.white)),
                ),
              )
            else
              GestureDetector(
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => Directionality(
                      textDirection: TextDirection.rtl,
                      child: AlertDialog(
                        title: Text('مغادرة العائلة؟', style: kufi(16)),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('مغادرة')),
                        ],
                      ),
                    ),
                  );
                  if (ok == true) await _do(() => Api.i.post('/me/family/leave'), pop: true);
                },
                child: Text('مغادرة العائلة', style: plex(13, color: Colors.redAccent)),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        for (final m in members)
          GestureDetector(
            onTap: (myRole == 'owner' || myRole == 'admin') && m['uid'] != null ? () => _manage(m) : null,
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Avatar(name: Profiles.peek(m['uid'] as String)?.name ?? '', key2: m['uid'] as String, size: 44),
                const SizedBox(width: 10),
                Expanded(child: Text(Profiles.peek(m['uid'] as String)?.name ?? '…', style: plex(14, w: FontWeight.w600, color: Y.ink))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: m['role'] == 'member' ? Y.bg : Y.gold.withValues(alpha:.25), borderRadius: BorderRadius.circular(10)),
                  child: Text(_roleLabel(m['role'] as String), style: plex(11.5, color: Y.sub)),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}
