import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/models.dart';
import '../core/sfx.dart';
import '../core/vip_styles.dart';
import 'store_screen.dart';
import 'edit_profile_screen.dart';
import 'vip_screen.dart';
import 'vip_effects.dart';
import 'widgets.dart';

/// مظهري: الإطارات التي أملكها (تفعيل/إزالة)، اختصار VIP والمتجر، ومفتاح المؤثرات الصوتية.
class MyLookScreen extends StatefulWidget {
  const MyLookScreen({super.key});
  @override
  State<MyLookScreen> createState() => _MyLookScreenState();
}

class _MyLookScreenState extends State<MyLookScreen> {
  List<FrameItem>? frames;
  List<Map> perkCatalog = [];
  List<Map> myPerks = [];
  String? carUrl, vipFrameUrl;
  int? vipLevel;
  String? error, busyId;
  int tab = 0;

  /// امتيازات لها إعداد يضبطه المستخدم من شاشة VIP.
  static const _manage = {'elite_stealth', 'invisible', 'colored_name', 'colored_nick', 'color_id'};

  @override
  void initState() {
    super.initState();
    Sfx.load().then((_) { if (mounted) setState(() {}); });
    _load();
  }

  Future<void> _load() async {
    try {
      final f = await Api.i.get('/store/catalog') as Map;
      final v = await Api.i.get('/vip') as Map;
      if (!mounted) return;
      final mine = v['mine'] as Map?;
      final lvl = mine == null ? null : (mine['level'] as num).toInt();
      Map? row;
      for (final l in (v['levels'] as List).cast<Map>()) {
        if (l['level'] == lvl) row = l;
      }
      setState(() {
        frames = (f['items'] as List).map((e) => FrameItem.fromJson(e as Map)).where((x) => x.owned).toList();
        perkCatalog = (v['perkCatalog'] as List).cast<Map>();
        vipLevel = lvl;
        myPerks = row == null ? [] : (row['perks'] as List).cast<Map>();
        carUrl = vipCarUrl(row);
        vipFrameUrl = vipFrameUrlForLevel(row);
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
      if (f.kind == 'avatar') {
        await Api.i.put('/me/frame', body: {'frameId': f.equipped ? null : f.id});
      } else {
        await Api.i.put('/me/store-effects/${f.kind}', body: {'itemId': f.equipped ? null : f.id});
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
    if (mounted) setState(() => busyId = null);
  }

  Future<void> _goVip() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const VipScreen()));
    _load();
  }

  Future<void> _goStore() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const StoreScreen()));
    _load();
  }

  Map? _mine(String key) {
    for (final p in myPerks) {
      if (p['key'] == key) return p;
    }
    return null;
  }

  Widget _empty(String msg, String btn, VoidCallback f) => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.shopping_bag_outlined, size: 96, color: Color(0xFFAAB2C5)),
        const SizedBox(height: 16),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 36), child: Text(msg, textAlign: TextAlign.center, style: plex(14, color: Y.muted, height: 1.6))),
        const SizedBox(height: 22),
        GestureDetector(
          onTap: f,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 36),
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFF00C853), borderRadius: BorderRadius.circular(10)),
            child: Text(btn, style: plex(16, w: FontWeight.w700, color: Colors.white)),
          ),
        ),
      ]);

  Widget _framesTab() {
    final fr = frames!;
    final auto = vipFrameUrl != null && _mine('premium_profile') != null;
    if (fr.isEmpty && !auto) return _empty('لا تملك منتجات بعد. اشترِ من المتجر أو فعّل VIP.', 'اذهب إلى المتجر', _goStore);
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (auto) ...[
        Text('إطار VIP (تلقائي)', style: plex(15, w: FontWeight.w700, color: Y.ink)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: Y.mint, width: 2)),
          child: Row(children: [
            Avatar(name: '', key2: 'vip', size: 56, frameUrl: vipFrameUrl),
            const SizedBox(width: 16),
            Expanded(child: Text('إطار مستوى VIP $vipLevel — يظهر في الغرفة وفي صفحتك', style: plex(13, color: Y.ink))),
            Text('مفعّل ✓', style: plex(12, w: FontWeight.w700, color: Y.mintDark)),
          ]),
        ),
        const SizedBox(height: 18),
      ],
      if (fr.isNotEmpty) ...[
        Text('مقتنياتي', style: plex(15, w: FontWeight.w700, color: Y.ink)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final f in fr)
            Container(
              width: 108,
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
              decoration: BoxDecoration(
                color: Y.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: f.equipped ? Y.mint : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Column(children: [
                Avatar(name: '', key2: f.id, size: 56, frameUrl: f.assetUrl),
                const SizedBox(height: 8),
                Text(f.nameAr, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: plex(12, color: Y.ink)),
                Text(storeEffectNames[f.kind] ?? '', maxLines: 1,
                    overflow: TextOverflow.ellipsis, style: plex(10, color: Y.muted)),
                TextButton(
                  onPressed: busyId == null ? () => _toggle(f) : null,
                  child: busyId == f.id
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(f.equipped ? 'إزالة' : 'تفعيل',
                          style: plex(12, w: FontWeight.w700, color: Y.mintDark)),
                ),
              ]),
            ),
        ]),
      ],
    ]);
  }

  Widget _perkTab(Map perk) {
    final key = perk['key'] as String;
    final title = (perk['title'] as String).replaceAll('{v}', '').trim();
    final mine = _mine(key);
    if (mine == null) {
      return _empty('لا يوجد حالياً "$title" متاح. فعّل VIP بمستوى يتضمنه ليظهر هنا.', 'اذهب إلى VIP', _goVip);
    }
    final value = mine['value'] as String?;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          if (key == 'car' && carUrl != null)
            SizedBox(height: 150, child: VipRidePreview(url: carUrl!))
          else
            const Icon(Icons.check_circle_rounded, size: 64, color: Y.mint),
          const SizedBox(height: 12),
          Text((mine['title'] as String?) ?? title, textAlign: TextAlign.center, style: plex(15, w: FontWeight.w700, color: Y.ink)),
          if (value != null && value.isNotEmpty && !value.startsWith('https://')) ...[const SizedBox(height: 4), Text(value, style: plex(13, color: Y.muted))],
          const SizedBox(height: 8),
          Text('مفعّل ضمن VIP$vipLevel ✓', style: plex(12.5, w: FontWeight.w700, color: Y.mintDark)),
          if (_manage.contains(key)) ...[
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const EditProfileScreen()));
                if (mounted) _load();
              },
              child: Container(
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(12)),
                child: Text('ضبط الإعداد', style: plex(14.5, w: FontWeight.w700, color: Colors.white)),
              ),
            ),
          ],
        ]),
      ),
    ]);
  }

  Widget _sfxTab() => ListView(padding: const EdgeInsets.all(16), children: [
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
      ]);

  @override
  Widget build(BuildContext context) {
    final tabs = <String>['مقتنياتي', for (final p in perkCatalog) (p['title'] as String).replaceAll('{v}', '').replaceAll('*', '').trim(), 'المؤثرات الصوتية'];
    final n = tabs.length;
    if (tab >= n) tab = 0;
    Widget content() {
      if (tab == 0) return _framesTab();
      if (tab == n - 1) return _sfxTab();
      return _perkTab(perkCatalog[tab - 1]);
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: const IconThemeData(color: Y.ink),
          title: Text('مظهري', style: kufi(18, color: Y.ink)),
          actions: [IconButton(onPressed: _goStore, icon: const Icon(Icons.storefront_outlined, color: Y.ink))],
        ),
        body: error != null
            ? ErrorBox(message: error!, onRetry: _load)
            : frames == null
                ? const Loading()
                : Column(children: [
                    Container(
                      color: Colors.white,
                      height: 52,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        itemCount: n,
                        itemBuilder: (_, i) => GestureDetector(
                          onTap: () => setState(() => tab = i),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(tabs[i], style: plex(15.5, w: tab == i ? FontWeight.w800 : FontWeight.w500, color: tab == i ? Y.ink : const Color(0xFF9AA3C0))),
                              const SizedBox(height: 4),
                              Container(width: 18, height: 3.5, decoration: BoxDecoration(color: tab == i ? Y.mint : Colors.transparent, borderRadius: BorderRadius.circular(2))),
                            ]),
                          ),
                        ),
                      ),
                    ),
                    Expanded(child: content()),
                  ]),
      ),
    );
  }
}
