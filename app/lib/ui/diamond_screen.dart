import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import 'recharge_screen.dart';
import 'widgets.dart';

/// الماس: رصيد يُكتسب من الهدايا المستلمة. "سحب" يحوّله إلى عملات المحفظة، و"الشحن" يفتح شاشة الشحن.
class DiamondScreen extends StatefulWidget {
  const DiamondScreen({super.key});
  @override
  State<DiamondScreen> createState() => _DiamondScreenState();
}

class _DiamondScreenState extends State<DiamondScreen> {
  int balance = 0;
  double rate = 1, earn = .5;
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/diamonds') as Map;
      if (!mounted) return;
      setState(() {
        balance = (r['balance'] as num).toInt();
        rate = (r['coinsPerDiamond'] as num).toDouble();
        earn = (r['earnRate'] as num).toDouble();
        loading = false;
        error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() { error = e.message; loading = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'تعذّر التحميل'; loading = false; });
    }
  }

  void _info() => showDialog(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('ما فائدة الماس؟', style: kufi(17, color: Y.ink)),
            content: Text(
              'تحصل على الماس عندما تستلم هدايا في الغرف (${(earn * 100).round()}% من قيمة الهدية). '
              'يمكنك سحب الماس لتحويله إلى عملات واستخدامها في الهدايا والألعاب والمتجر. كل ماسة = ${rate % 1 == 0 ? rate.toInt() : rate} عملة.',
              style: plex(14, color: Y.ink, height: 1.7),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('حسناً', style: plex(14, w: FontWeight.w700, color: Y.mintDark)))],
          ),
        ),
      );

  Future<void> _withdraw() async {
    if (balance < 1) return toast(context, 'لا يوجد ماس للسحب');
    final c = TextEditingController(text: '$balance');
    final amount = await showDialog<int>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(builder: (ctx, set) {
          final v = int.tryParse(c.text) ?? 0;
          final ok = v >= 1 && v <= balance;
          return AlertDialog(
            title: Text('سحب الماس', style: kufi(17, color: Y.ink)),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: c,
                keyboardType: TextInputType.number,
                onChanged: (_) => set(() {}),
                decoration: InputDecoration(
                  suffixIcon: TextButton(onPressed: () { c.text = '$balance'; set(() {}); }, child: Text('الكل', style: plex(13, w: FontWeight.w700, color: Y.mintDark))),
                  hintText: 'عدد الماس',
                ),
              ),
              const SizedBox(height: 10),
              Text(ok ? 'ستحصل على ${groupedNumber((v * rate).floor())} عملة' : 'أدخل كمية بين 1 و ${groupedNumber(balance)}', style: plex(13, color: ok ? Y.mintDark : Y.muted)),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إلغاء', style: plex(14, color: Y.muted))),
              TextButton(onPressed: ok ? () => Navigator.pop(ctx, v) : null, child: Text('سحب', style: plex(14, w: FontWeight.w700, color: ok ? Y.mintDark : Y.muted))),
            ],
          );
        }),
      ),
    );
    if (amount == null) return;
    try {
      final r = await Api.i.post('/diamonds/withdraw', body: {'amount': amount}, idemKey: Api.newKey()) as Map;
      if (!mounted) return;
      setState(() => balance = (r['diamondBalance'] as num).toInt());
      toast(context, 'تم تحويل $amount ماسة إلى ${groupedNumber((r['coins'] as num).toInt())} عملة');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.code == 'insufficient_diamonds' ? 'رصيد الماس غير كافٍ' : e.message);
    }
  }

  Widget _btn(String label, Color color, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          height: 56,
          margin: const EdgeInsets.symmetric(horizontal: 30),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(28)),
          child: Text(label, style: plex(17, w: FontWeight.w700, color: Colors.white)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: const IconThemeData(color: Y.ink),
          title: Text('الماس', style: kufi(19, color: Y.ink)),
        ),
        body: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: _load)
                : Column(children: [
                    Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 10), child: Align(alignment: AlignmentDirectional.centerStart, child: Text('الماس المتوفر', style: plex(14, color: Y.muted)))),
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                      child: Row(children: [
                        Text(groupedNumber(balance), style: kufi(34, color: Y.ink)),
                        const SizedBox(width: 10),
                        const DiamondIcon(34, color: Color(0xFF29B6F6)),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: Align(alignment: AlignmentDirectional.centerStart, child: Text('في حال استلام هدية، ستحصل على الماس وفقًا للسعر', style: plex(13, color: Y.muted))),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _info,
                      behavior: HitTestBehavior.opaque,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.help_outline_rounded, color: Y.muted, size: 24),
                        const SizedBox(width: 8),
                        Text('ما فائدة الماس؟', style: plex(14.5, color: Y.muted)),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    _btn('سحب', const Color(0xFF00AEFF), _withdraw),
                    const SizedBox(height: 14),
                    _btn('الشحن', const Color(0xFFFFA800), () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const RechargeScreen()));
                    }),
                    const SizedBox(height: 28),
                  ]),
      ),
    );
  }
}
