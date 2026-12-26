import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import '../core/vip_styles.dart';
import 'vip_gallery.dart';
import 'recharge_screen.dart';
import 'widgets.dart';

const _bg = Color(0xff100c09);
const _panel = Color(0xff2b2017);
const _gold = Color(0xFFE9C97A);
const _beige = Color(0xFFD8CBB0);

class VipScreen extends StatefulWidget {
  const VipScreen({super.key});
  @override
  State<VipScreen> createState() => _VipScreenState();
}

class _VipScreenState extends State<VipScreen> {
  List<Map> levels = [];
  Map? mine;
  bool loading = true, busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/vip') as Map;
      if (!mounted) return;
      setState(() {
        levels = (r['levels'] as List).cast<Map>();
        mine = r['mine'] as Map?;
        loading = false;
        error = null;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          error = e.message;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'تعذّر تحميل صفحة VIP';
          loading = false;
        });
      }
    }
  }

  String _err(ApiException e) => switch (e.code) {
        'insufficient_funds' => 'رصيدك من العملات لا يكفي',
        'higher_vip_active' => 'لديه مستوى VIP أعلى فعّال',
        'level_unavailable' => 'هذا المستوى غير متاح للشراء بعد',
        _ => e.message,
      };

  Future<bool> _confirm(String title, String msg) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _panel,
          title: Text(title, style: kufi(17, color: Colors.white)),
          content: Text(msg, style: plex(14, color: _beige)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('إلغاء', style: plex(14, color: _beige))),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('تأكيد',
                    style: plex(14, w: FontWeight.w700, color: _gold))),
          ],
        ),
      ),
    );
    return ok == true;
  }

  Future<void> _buy(int sel, {String? toUid, String? toName}) async {
    final l = levels.firstWhere((l) => l['level'] == sel);
    final price = l['priceCoins'] as int?;
    if (busy || price == null || l['active'] != true) return;
    final days = l['durationDays'];
    final who = toUid == null ? 'لنفسك' : 'هدية إلى $toName';
    if (!await _confirm('VIP$sel',
        'سيُخصم ${groupedNumber(price)} عملة مقابل VIP$sel لمدة $days يوماً ($who).')) {
      return;
    }
    if (!mounted || busy) return;
    setState(() => busy = true);
    try {
      await Api.i.post('/vip/$sel/buy',
          body: toUid == null ? {} : {'toUid': toUid}, idemKey: Api.newKey());
      VipStyles.invalidate(toUid ?? FirebaseAuth.instance.currentUser?.uid ?? '');
      if (mounted) {
        toast(context, toUid == null ? 'تم تفعيل VIP$sel' : 'تم إرسال VIP$sel');
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted && e.code != 'insufficient_funds') toast(context, _err(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _send(int sel) async {
    final l = levels.firstWhere((l) => l['level'] == sel);
    if (l['priceCoins'] == null || l['active'] != true) {
      toast(context, 'هذا المستوى غير متاح بعد');
      return;
    }
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _panel,
          title: Text('إرسال VIP$sel', style: kufi(17, color: Colors.white)),
          content: TextField(
            controller: c,
            autofocus: true,
            style: plex(14, color: Colors.white),
            decoration: InputDecoration(
                hintText: 'اسم المستخدم (بدون @)',
                hintStyle: plex(14, color: _beige.withValues(alpha: .6))),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('إلغاء', style: plex(14, color: _beige))),
            TextButton(
                onPressed: () => Navigator.pop(
                    ctx, c.text.trim().toLowerCase().replaceAll('@', '')),
                child: Text('التالي',
                    style: plex(14, w: FontWeight.w700, color: _gold))),
          ],
        ),
      ),
    );
    c.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    try {
      final d = await FirebaseFirestore.instance
          .collection('usernames')
          .doc(name)
          .get();
      final uid = d.data()?['uid'];
      if (!mounted) return;
      if (uid is! String) {
        toast(context, 'لا يوجد مستخدم بهذا الاسم');
        return;
      }
      await _buy(sel, toUid: uid, toName: '@$name');
    } catch (_) {
      if (mounted) toast(context, 'تعذّر البحث، حاول مجدداً');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading || error != null || levels.isEmpty) {
      return Scaffold(
          backgroundColor: _bg,
          body: SafeArea(
              child: Column(children: [
            const Align(
                alignment: AlignmentDirectional.centerStart,
                child: BackButton(color: _gold)),
            Expanded(
                child: Center(
                    child: loading
                        ? const CircularProgressIndicator(color: _gold)
                        : ErrorBox(
                            message: error ?? 'لا توجد مستويات متاحة',
                            onRetry: () {
                              setState(() {
                                loading = true;
                                error = null;
                              });
                              _load();
                            }))),
          ])));
    }
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid ?? '';
    return VipGallery(
        levels: levels,
        mine: mine,
        uid: uid,
        busy: busy,
        name: Profiles.peek(uid)?.name ?? user?.displayName ?? 'عضو',
        buy: (level) => _buy(level),
        gift: _send,
        charge: () => RechargeScreen.showQuick(context));
  }
}
