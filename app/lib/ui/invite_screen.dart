import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/colors.dart';
import 'widgets.dart';

/// مركز الدعوات: رمزي، نسخه، إدخال رمز دعوة، وإحصاءات المكافآت.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key});
  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  Map? info;
  String? error;
  final code = TextEditingController();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/me/invite') as Map;
      if (mounted) setState(() { info = r; error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _redeem() async {
    final c = code.text.trim().toUpperCase();
    if (c.length < 4 || busy) return;
    setState(() => busy = true);
    try {
      final r = await Api.i.post('/me/invite/redeem', body: {'code': c}) as Map;
      if (mounted) {
        toast(context, 'حصلت على ${r['reward']} عملة');
        code.clear();
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        toast(context, e.code == 'already_redeemed' ? 'استخدمت رمز دعوة من قبل' : e.code == 'inviter_limit' ? 'وصل صاحب الرمز للحد الأقصى' : e.status == 404 ? 'رمز غير صحيح' : e.code == 'cannot_invite_self' ? 'لا يمكنك استخدام رمزك' : e.message);
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _stat(String label, String v) => Expanded(
        child: Column(children: [
          Text(v, style: kufi(22, color: Y.ink)),
          const SizedBox(height: 2),
          Text(label, style: plex(12, color: Y.muted)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final i = info;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(backgroundColor: Y.bg, elevation: 0, iconTheme: const IconThemeData(color: Y.ink), title: Text('مركز الدعوات', style: kufi(18, color: Y.ink))),
        body: error != null
            ? ErrorBox(message: error!, onRetry: _load)
            : i == null
                ? const Loading()
                : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
                      child: Column(children: [
                        Text('رمز دعوتك', style: plex(13, color: Y.muted)),
                        const SizedBox(height: 8),
                        Text(i['code'] as String, style: kufi(32, color: Y.mintDark)),
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: i['code'] as String));
                            toast(context, 'تم النسخ');
                          },
                          child: Container(
                            height: 42, width: double.infinity, alignment: Alignment.center,
                            decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(21)),
                            child: Text('نسخ الرمز', style: plex(14, w: FontWeight.w700, color: Colors.white)),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text('تحصل على ${i['rewardInviter']} عملة عن كل صديق يستخدم رمزك، ويحصل هو على ${i['rewardInvitee']} عملة.', textAlign: TextAlign.center, style: plex(12.5, color: Y.sub, height: 1.6)),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
                      child: Row(children: [_stat('المدعوون', '${i['invited']}'), _stat('عملات مكتسبة', '${i['earned']}')]),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(18)),
                      child: i['redeemed'] == true
                          ? Text('لقد استخدمت رمز دعوة من قبل ✓', style: plex(13, color: Y.sub))
                          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('هل لديك رمز دعوة؟', style: plex(14, w: FontWeight.w700, color: Y.ink)),
                              const SizedBox(height: 10),
                              Row(children: [
                                Expanded(
                                  child: Container(
                                    height: 44,
                                    padding: const EdgeInsets.symmetric(horizontal: 14),
                                    decoration: BoxDecoration(color: Y.bg, borderRadius: BorderRadius.circular(22)),
                                    child: TextField(controller: code, maxLength: 10, textCapitalization: TextCapitalization.characters, style: plex(14, color: Y.ink), decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'أدخل الرمز', hintStyle: plex(14, color: Y.muted))),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: _redeem,
                                  child: Container(
                                    height: 44, padding: const EdgeInsets.symmetric(horizontal: 18), alignment: Alignment.center,
                                    decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(22)),
                                    child: Text('تفعيل', style: plex(14, w: FontWeight.w700, color: Colors.white)),
                                  ),
                                ),
                              ]),
                            ]),
                    ),
                  ]),
      ),
    );
  }
}
