import 'dart:async';

import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/icons.dart';
import '../core/models.dart';
import 'widgets.dart';

/// إعادة الشحن: باقات العملات بسعر الدولار، والدفع عبر Google Play. الخادم يتحقق من الشراء قبل إضافة العملات.
class RechargeScreen extends StatefulWidget {
  const RechargeScreen(
      {super.key, this.compact = false, this.shortage = false});
  final bool compact, shortage;
  static final creditedBalance = ValueNotifier<int?>(null);
  static bool _open = false;
  static Future<void> showQuick(BuildContext context,
      {bool shortage = false}) async {
    if (_open || !context.mounted) return;
    _open = true;
    try {
      await showModalBottomSheet<void>(
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.white,
          clipBehavior: Clip.antiAlias,
          enableDrag: false,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          builder: (_) => FractionallySizedBox(
              heightFactor: .68,
              child: RechargeScreen(compact: true, shortage: shortage)));
    } finally {
      _open = false;
    }
  }

  @override
  State<RechargeScreen> createState() => _RechargeScreenState();
}

class _RechargeScreenState extends State<RechargeScreen> {
  final iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? sub;
  List<Map> packages = [];
  Map<String, ProductDetails> products = {};
  int? balance;
  int sel = 0;
  bool billing = false;
  bool loading = true, store = false, busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    sub = iap.purchaseStream.listen(_onPurchases, onError: (_) {});
    _load();
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await Api.i.get('/recharge/packages') as Map;
      final w = await Api.i.get('/wallet') as Map;
      final list = (p['packages'] as List).cast<Map>();
      var ok = false;
      final found = <String, ProductDetails>{};
      try {
        ok = p['billingEnabled'] == true && await iap.isAvailable();
        if (ok) {
          final r = await iap.queryProductDetails(
              {for (final x in list) x['productId'] as String});
          for (final d in r.productDetails) {
            found[d.id] = d;
          }
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        packages = list;
        products = found;
        billing = p['billingEnabled'] == true;
        store = ok;
        balance = (w['balance'] as num).toInt();
        loading = false;
        error = null;
        if (sel >= list.length) sel = 0;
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
          error = 'تعذّر التحميل';
          loading = false;
        });
      }
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.status == PurchaseStatus.pending) {
        if (mounted) toast(context, 'الدفع قيد المعالجة…');
      } else if (p.status == PurchaseStatus.error) {
        if (mounted) {
          setState(() => busy = false);
          toast(context, 'تعذّر إتمام الدفع');
        }
      } else if (p.status == PurchaseStatus.canceled) {
        if (mounted) setState(() => busy = false);
      } else if (p.status == PurchaseStatus.purchased ||
          p.status == PurchaseStatus.restored) {
        try {
          final r = await Api.i.post('/recharge/google', body: {
            'productId': p.productID,
            'purchaseToken': p.verificationData.serverVerificationData
          }) as Map;
          RechargeScreen.creditedBalance.value = (r['balance'] as num).toInt();
          if (p.pendingCompletePurchase) await iap.completePurchase(p);
          if (mounted) {
            setState(() {
              balance = (r['balance'] as num).toInt();
              busy = false;
            });
            toast(context,
                'تمت إضافة ${groupedNumber((r['coins'] as num).toInt())} عملة');
          }
        } on ApiException catch (e) {
          if (mounted) {
            setState(() => busy = false);
            toast(
                context,
                e.code == 'billing_not_configured'
                    ? 'الشحن غير مفعّل على الخادم بعد'
                    : e.message);
          }
        }
      }
    }
  }

  Future<void> _buy() async {
    if (busy || packages.isEmpty) return;
    final pk = packages[sel];
    final pd = products[pk['productId'] as String];
    if (!billing) {
      toast(context,'الشحن غير مفعّل على الخادم بعد');
      return;
    }
    if (!store || pd == null) {
      toast(context, 'متجر Google Play غير متاح أو المنتج غير مضاف بعد');
      return;
    }
    setState(() => busy = true);
    try {
      final started = await iap.buyConsumable(
          purchaseParam: PurchaseParam(productDetails: pd));
      if (!started && mounted) setState(() => busy = false);
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, 'تعذّر بدء الدفع');
      }
    }
  }

  String _usd(Map p) {
    final local = products[p['productId']]?.price;
    if (local != null) return local;
    final c = (p['usdCents'] as num).toInt();
    return 'USD ${c % 100 == 0 ? c ~/ 100 : (c / 100).toStringAsFixed(2)}';
  }

  Widget _card(int i) {
    final p = packages[i];
    final on = i == sel;
    return GestureDetector(
      onTap: () => setState(() => sel = i),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: on ? const Color(0xFF00C853) : Colors.transparent,
              width: 2),
          gradient: on
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFD7F8DF), Colors.white])
              : null,
          color: on ? null : Colors.white,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(groupedNumber((p['coins'] as num).toInt()),
                        style: kufi(22, color: const Color(0xFF3A4150))),
                    const SizedBox(width: 4),
                    const CoinIcon(28),
                  ]),
                ),
              ),
            ),
          ),
          Container(
            height: 46,
            alignment: Alignment.center,
            color: on ? const Color(0xFF00C853) : const Color(0xFFE9EBEF),
            child: Text(_usd(p),
                style: plex(19,
                    w: FontWeight.w800, color: on ? Colors.white : Y.ink)),
          ),
        ]),
      ),
    );
  }

  Widget _compact(BuildContext context) {
    final picked = packages.isEmpty ? null : packages[sel];
    const dark = Color(0xff493408);
    const gold = Color(0xffffd768);
    return PopScope(
      canPop: !busy,
      child: SafeArea(
          top: false,
          child: Column(children: [
            const SizedBox(height: 8),
            Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                    color: const Color(0xffdedede),
                    borderRadius: BorderRadius.circular(8))),
            Row(children: [
              IconButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Y.ink)),
              Expanded(
                  child: Text('شحن العملات', style: kufi(18, color: Y.ink))),
              const CoinIcon(19),
              const SizedBox(width: 5),
              Text(balance == null ? '…' : groupedNumber(balance!),
                  style: plex(16, w: FontWeight.bold, color: Y.ink)),
              const SizedBox(width: 18),
            ]),
            Text(
                widget.shortage
                    ? 'رصيدك غير كافٍ، اختر باقة للشحن عبر Google Play'
                    : 'اختر باقة للشحن عبر Google Play',
                style: plex(13, color: Y.muted),
                textAlign: TextAlign.center),
            Expanded(
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : error != null
                        ? ErrorBox(message: error!, onRetry: _load)
                        : packages.isEmpty
                            ? Center(
                                child: Text('لا توجد باقات متاحة حاليًا',
                                    style: plex(15, color: Y.ink)))
                            : GridView.builder(
                                padding: const EdgeInsets.all(14),
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 3,
                                        crossAxisSpacing: 9,
                                        mainAxisSpacing: 10,
                                        mainAxisExtent: 119),
                                itemCount: packages.length,
                                itemBuilder: (context, i) {
                                  final on = i == sel;
                                  final p = packages[i];
                                  return Semantics(
                                      selected: on,
                                      button: true,
                                      child: InkWell(
                                          onTap: busy
                                              ? null
                                              : () => setState(() => sel = i),
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                                milliseconds: 150),
                                            clipBehavior: Clip.antiAlias,
                                            decoration: BoxDecoration(
                                                color: const Color(0xfffff8e4),
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                border: Border.all(
                                                    color: on
                                                        ? const Color(
                                                            0xff976013)
                                                        : const Color(
                                                            0xffffefc4),
                                                    width: 2)),
                                            child: Column(children: [
                                              Expanded(
                                                  child: Center(
                                                      child: Stack(
                                                          alignment: Alignment
                                                              .bottomCenter,
                                                          children: [
                                                    if (i > 0)
                                                      const Padding(
                                                          padding:
                                                              EdgeInsets.only(
                                                                  right: 27),
                                                          child: CoinIcon(28)),
                                                    if (i > 1)
                                                      const Padding(
                                                          padding:
                                                              EdgeInsets.only(
                                                                  left: 28),
                                                          child: CoinIcon(27)),
                                                    const Padding(
                                                        padding:
                                                            EdgeInsets.only(
                                                                bottom: 5),
                                                        child: CoinIcon(36)),
                                                  ]))),
                                              FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                      groupedNumber(
                                                          p['coins'] as int),
                                                      style: plex(17,
                                                          w: FontWeight.w800,
                                                          color: dark))),
                                              Container(
                                                  height: 31,
                                                  alignment: Alignment.center,
                                                  color: gold,
                                                  child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(_usd(p),
                                                          style: plex(15,
                                                              w: FontWeight
                                                                  .bold,
                                                              color: dark)))),
                                            ]),
                                          )));
                                })),
            Padding(
                padding: const EdgeInsets.fromLTRB(18, 7, 18, 14),
                child: Row(children: [
                  Expanded(
                      child: Text(
                          picked == null
                              ? ''
                              : products.containsKey(picked['productId'])
                                  ? _usd(picked)
                                  : billing ? 'غير متاح في Google Play' : 'الشحن غير مفعّل حاليًا',
                          style: plex(14, color: Y.ink))),
                  FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: dark,
                          foregroundColor: gold,
                          disabledBackgroundColor: Colors.grey.shade300,
                          disabledForegroundColor: Y.muted,
                          minimumSize: const Size(120, 46)),
                      onPressed: busy ||
                              picked == null ||
                              !products.containsKey(picked['productId'])
                          ? null
                          : _buy,
                      child: busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Text('شحن',
                              style: kufi(16,
                                  color: busy ||
                                          picked == null ||
                                          !products
                                              .containsKey(picked['productId'])
                                      ? Y.muted
                                      : gold))),
                ])),
          ])),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) return _compact(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: const IconThemeData(color: Y.ink),
          title: Text('إعادة الشحن', style: kufi(19, color: Y.ink)),
        ),
        body: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: _load)
                : Column(children: [
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                      alignment: AlignmentDirectional.centerStart,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('عملات ذهبية',
                            style: plex(18, w: FontWeight.w800, color: Y.ink)),
                        const SizedBox(height: 4),
                        Container(
                            width: 22,
                            height: 3.5,
                            decoration: BoxDecoration(
                                color: Y.mint,
                                borderRadius: BorderRadius.circular(2))),
                      ]),
                    ),
                    Expanded(
                      child: ListView(padding: EdgeInsets.zero, children: [
                        Padding(
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                            child: Text('التوازن',
                                style: plex(14, color: Y.muted))),
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 18),
                          child: Row(children: [
                            Text(groupedNumber(balance ?? 0),
                                style: kufi(34, color: Y.ink)),
                            const SizedBox(width: 10),
                            const CoinIcon(38),
                          ]),
                        ),
                        Padding(
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                            child:
                                Text('شحن', style: plex(14, color: Y.muted))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            height: 64,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                                color: const Color(0xFFE6F9EA),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                    color: const Color(0xFF00C853), width: 2)),
                            child: Row(children: [
                              Text('Google Play',
                                  style: plex(18,
                                      w: FontWeight.w700, color: Y.ink)),
                              const Spacer(),
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Y.line)),
                                child: const Icon(Icons.play_arrow_rounded,
                                    color: Color(0xFF34A853), size: 30),
                              ),
                            ]),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: LayoutBuilder(builder: (_, c) {
                            final w = (c.maxWidth - 20) / 3;
                            return Wrap(spacing: 10, runSpacing: 10, children: [
                              for (var i = 0; i < packages.length; i++)
                                SizedBox(
                                    width: w, height: 112, child: _card(i)),
                            ]);
                          }),
                        ),
                        if (!store)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
                            child: Text(
                                !billing ? 'الشحن غير مفعّل على الخادم بعد' : 'متجر Google Play غير متاح على هذا الجهاز. جرّب من هاتف أندرويد مثبّت عليه التطبيق من Play.',
                                textAlign: TextAlign.center,
                                style: plex(12.5, color: Y.muted, height: 1.6)),
                          ),
                        const SizedBox(height: 24),
                      ]),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                        child: GestureDetector(
                          onTap: _buy,
                          child: Container(
                            height: 54,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                color: const Color(0xFF00C853),
                                borderRadius: BorderRadius.circular(27)),
                            child: busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2.2, color: Colors.white))
                                : Text(
                                    packages.isEmpty
                                        ? 'شحن'
                                        : 'شحن ${_usd(packages[sel])}',
                                    style: plex(17,
                                        w: FontWeight.w800,
                                        color: Colors.white)),
                          ),
                        ),
                      ),
                    ),
                  ]),
      ),
    );
  }
}
