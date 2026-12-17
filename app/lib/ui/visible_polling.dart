import 'dart:async';

import 'package:flutter/widgets.dart';

/// Refresh on activation and periodically while the tab and its route are visible.
mixin VisiblePolling<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  Duration get refreshInterval;
  Future<void> refreshVisible();
  Timer? _refreshTimer;
  bool _visible = false;
  bool _inFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.of(context);
    _schedule(WidgetsBinding.instance.lifecycleState);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _schedule(state);

  void _schedule(AppLifecycleState? state) {
    if (!_visible || (state != null && state != AppLifecycleState.resumed)) {
      _refreshTimer?.cancel();
      _refreshTimer = null;
    } else if (_refreshTimer == null) {
      _refreshTimer = Timer.periodic(refreshInterval, (_) => _refresh());
      _refresh();
    }
  }

  Future<void> _refresh() async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      await refreshVisible();
    } finally {
      _inFlight = false;
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
