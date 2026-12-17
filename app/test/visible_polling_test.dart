import 'package:app/ui/visible_polling.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Probe extends StatefulWidget {
  final VoidCallback onRefresh;
  const _Probe(this.onRefresh);
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with WidgetsBindingObserver, VisiblePolling<_Probe> {
  @override
  Duration get refreshInterval => const Duration(seconds: 4);
  @override
  Future<void> refreshVisible() async => widget.onRefresh();
  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('hidden tabs and background apps pause polling and refresh on return', (tester) async {
    var calls = 0;
    Widget tab(bool shown) => TickerMode(enabled: shown, child: _Probe(() => calls++));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(tab(false));
    await tester.pump(const Duration(seconds: 8));
    expect(calls, 0);
    await tester.pumpWidget(tab(true));
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 4));
    expect(calls, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 8));
    expect(calls, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(calls, 3);
    await tester.pumpWidget(tab(false));
    await tester.pump(const Duration(seconds: 8));
    expect(calls, 3);
  });
}
