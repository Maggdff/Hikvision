import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/models.dart';
import '../core/sfx.dart';
import 'store_screen.dart';
import 'vip_screen.dart';
import 'widgets.dart';

/// مظهري: الإطارات التي أملكها (تفعيل/إزالة)، اختصار VIP والمتجر، ومفتاح المؤثرات الصوتية.
class MyLookScreen extends StatefulWidget {
  const MyLookScreen({super.key});
  @override
  State<MyLookScreen> createState() => _MyLookScreenState();
}

class _MyLookScreenState extends State<MyLookScreen> {
  List<FrameItem>? frames;
  Map? vip;
  String? error, busyId;

  @override
  void initState() {
    super.initState();
    Sfx.load().then((_) { if (mounted) setState(() {}); });
    _load();
  }

  Future<void> _load() async {
    try {
      final f = await Api.i.get('/store/frames') as Map;
      final me = await Api.i.get('/me') as Map;
      if (!mounted) return;
      setState(() {
        frames = (f['frames'] as List).map((e) => FrameItem.fromJson(e as Map)).where((x) => x.owned).toList();
        vip = {'level': me['vip']};
        error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _toggle(FrameItem f) async {
    if (busyId != null) return;
    setState(() => busyId = f.id);
    try {
      await Api.i.put('/me/frame', body: {'frameId': f.equipped ? null : f.id});
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
    if (mounted) setState(() => busyId = null);
  }

  Widget _link(IconData i, String t, String sub, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Icon(i, color: Y.mintDark),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: plex(14.5, w: FontWeight.w700, color: Y.ink)),
              Text(sub, style: plex(12, color: Y.muted)),
            ])),
            const Icon(Icons.chevron_left_rounded, color: Y.muted),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final fr = frames;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(backgroundColor: Y.bg, elevation: 0, iconTheme: const IconThemeData(color: Y.ink), title: Text('مظهري', style: kufi(18, color: Y.ink))),
        body: error != null
            ? ErrorBox(message: error!, onRetry: _load)
            : fr == null
                ? const Loading()
                : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                    Text('إطاراتي', style: plex(15, w: FontWeight.w700, color: Y.ink)),
                    const SizedBox(height: 10),
                    if (fr.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
                        child: Text('لا تملك إطارات بعد — اشترِ من المتجر', style: plex(13, color: Y.muted)),
                      )
                    else
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        for (final f in fr)
                          GestureDetector(
                            onTap: () => _toggle(f),
                            child: Container(
                              width: 100,
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                              decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: f.equipped ? Y.mint : Colors.transparent, width: 2)),
                              child: Column(children: [
                                Avatar(name: '', key2: f.id, size: 56, frameUrl: f.assetUrl),
                                const SizedBox(height: 8),
                                Text(f.nameAr, maxLines: 1, overflow: TextOverflow.ellipsis, style: plex(12, color: Y.ink)),
                                Text(busyId == f.id ? '…' : f.equipped ? 'مفعّل ✓' : 'تفعيل', style: plex(11, w: FontWeight.w600, color: f.equipped ? Y.mintDark : Y.sub)),
                              ]),
                            ),
                          ),
                      ]),
                    const SizedBox(height: 18),
                    _link(Icons.storefront_rounded, 'المتجر', 'إطارات جديدة', () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const StoreScreen()));
                      _load();
                    }),
                    _link(Icons.workspace_premium_rounded, 'VIP', vip?['level'] == null ? 'غير مشترك' : 'المستوى ${vip!['level']} — السيارة واللون ووضع الدخول', () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const VipScreen()));
                      _load();
                    }),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeColor: Y.mint,
                        title: Text('المؤثرات الصوتية', style: plex(14.5, w: FontWeight.w700, color: Y.ink)),
                        value: Sfx.enabled,
                        onChanged: (v) async {
                          await Sfx.setEnabled(v);
                          if (v) Sfx.play('tap');
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                  ]),
      ),
    );
  }
}
