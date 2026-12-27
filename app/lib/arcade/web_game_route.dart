import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../core/api.dart';
import '../core/config.dart';
import 'game_sdk.dart';
import 'web_launch.dart';

bool canOpenWebTable(Object? kind) =>
    webTableKinds.contains(kind) && arcadeHostEnabled &&
    kind != 'wheel' && configuredArcadeZone!.supports(kind);

bool get arcadeHostEnabled =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    configuredArcadeZone != null &&
    Uri.tryParse(Config.apiUrl)?.scheme == 'https';

/// Push into the existing Navigator, leaving room ownership with its original
/// route. The presenting table is restored when Android or toolbar Back pops.
Future<void> pushArcadePresentation(
    BuildContext context, WidgetBuilder builder) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(maintainState: true, builder: builder),
  );
}

/// Alternate presentation of an existing table; does not create, join or
/// charge for a table. Installed native boards always remain available.
class ArcadeTableButton extends StatefulWidget {
  const ArcadeTableButton(
      {super.key, required this.slug, required this.matchId, this.label, this.child, this.autoOpen = false});
  final String slug;
  final String matchId;
  final String? label;
  final Widget? child;
  final bool autoOpen;
  @override
  State<ArcadeTableButton> createState() => _ArcadeTableButtonState();
}

class _ArcadeTableButtonState extends State<ArcadeTableButton> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_open());
      });
    }
  }

  Future<void> _open() async {
    final zone = configuredArcadeZone;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final matchId = widget.matchId;
    final slug = widget.slug;
    if (_busy ||
        !(matchId == arcadeCoinContext
            ? arcadeHostEnabled && arcadeCoinTitles.containsKey(slug)
            : canOpenWebTable(slug)) ||
        zone == null ||
        uid == null ||
        !isArcadeMatchId(matchId)) {
      return;
    }
    setState(() => _busy = true);
    bool current() =>
        mounted &&
        uid == FirebaseAuth.instance.currentUser?.uid &&
        widget.matchId == matchId &&
        widget.slug == slug &&
        ModalRoute.of(context)?.isCurrent == true;
    try {
      final catalog = ArcadeCatalog.fromJson(await Api.i
          .get('/arcade/catalog')
          .timeout(const Duration(seconds: 12)));
      if (!current()) return;
      final game = catalog.games.where((g) => g.slug == slug).firstOrNull;
      if (game == null) throw const FormatException('Game unavailable');
      final grant = await Api.i.post('/arcade/launch', body: {
        'slug': slug,
        'version': game.version,
        'contextId': matchId
      }).timeout(const Duration(seconds: 12));
      if (!current()) return;
      final launch = ArcadeLaunch.parse(grant, game, zone);
      // Push, never replace: do not dispose RoomScreen or its LiveKit room.
      await pushArcadePresentation(
          context, (_) => _ArcadeWebGame(launch: launch, uid: uid));
    } catch (_) {
      if (current()) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'اللعبة غير متاحة الآن. حاول مرة أخرى.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child != null
      ? Semantics(
          button: true,
          label: widget.label,
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: _busy ? null : _open,
            child: widget.child,
          ),
        )
      : widget.label != null
      ? FilledButton(
          onPressed: _busy ? null : _open,
          child: Text(_busy ? 'جارٍ الفتح' : widget.label!),
        )
      : IconButton(
      tooltip: 'فتح نسخة الويب',
      icon: const Icon(Icons.open_in_browser),
      onPressed: _busy ? null : _open);
}

class _ArcadeWebGame extends StatefulWidget {
  const _ArcadeWebGame({required this.launch, required this.uid});
  final ArcadeLaunch launch;
  final String uid;
  @override
  State<_ArcadeWebGame> createState() => _ArcadeWebGameState();
}

class _ArcadeWebGameState extends State<_ArcadeWebGame> {
  WebViewController? _web;
  Timer? _timer;
  StreamSubscription<User?>? _user;
  bool _failed = false, _ready = false, _closing = false;
  bool get _active =>
      mounted &&
      !_closing &&
      !_failed &&
      FirebaseAuth.instance.currentUser?.uid == widget.uid;
  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 20), _fail);
    _user = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user?.uid != widget.uid) _fail();
    }, onError: (Object _) => _fail());
    unawaited(_start());
  }

  void _fail() {
    if (!mounted || _closing || _failed) return;
    _timer?.cancel();
    final web = _web;
    setState(() {
      _failed = true;
      _web = null;
    });
    if (web != null) unawaited(_discardDocument(web));
  }

  Future<void> _discardDocument(WebViewController web) async {
    // Unload the old document so that timers, playback and WebSocket connections
    // stop even when WebView's native object is retained until a later GC.
    try {
      await web.setJavaScriptMode(JavaScriptMode.disabled);
      await web.loadHtmlString('<!doctype html><title></title>');
    } catch (_) {
      // A platform view already destroyed by Android requires no more cleanup.
    }
  }

  Future<void> _start() async {
    try {
      if (!_active || !arcadeHostEnabled) {
        _fail();
        return;
      }
      final launch = widget.launch;
      final web = WebViewController(onPermissionRequest: (r) {
        unawaited(r.deny());
      });
      final android = web.platform;
      final cookies = WebViewCookieManager().platform;
      if (android is! AndroidWebViewController ||
          cookies is! AndroidWebViewCookieManager) {
        _fail();
        return;
      }
      await android.setAllowContentAccess(false);
      await android.setAllowFileAccess(false);
      await android.setMediaPlaybackRequiresUserGesture(true);
      await android.setOnShowFileSelector((_) async => <String>[]);
      await android.setGeolocationPermissionsPromptCallbacks(
          onShowPrompt: (_) async => const GeolocationPermissionsResponse(
              allow: false, retain: false));
      await cookies.setAcceptThirdPartyCookies(android, false);
      await web.setNavigationDelegate(NavigationDelegate(
        // Only the native method below may POST the grant. The 303 destination
        // and any subsequent top-level navigation must match the pinned entry.
        onNavigationRequest: (r) =>
            _active && r.isMainFrame && launch.isEntry(r.url)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent,
        onPageStarted: (url) {
          if (!launch.isEntry(url) &&
              (_ready || url != launch.redeemUri.toString())) {
            _fail();
          }
        },
        onPageFinished: (url) {
          if (!_active || !launch.isEntry(url)) return;
          _timer?.cancel();
          if (!_ready) setState(() => _ready = true);
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame == true) _fail();
        },
        onHttpError: (error) {
          final url = error.request?.uri.toString();
          if (url == launch.entryUrl || url == launch.redeemUri.toString()) {
            _fail();
          }
        },
        onHttpAuthRequest: (request) {
          request.onCancel();
        },
      ));
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      if (!_active) return;
      setState(() => _web = web);
      // No query string, JavaScript channel, JavaScript injection, persistent
      // client credential, Firebase bearer or microphone bridge.
      await web.loadRequest(launch.redeemUri,
          method: LoadRequestMethod.post,
          body: Uint8List.fromList(utf8.encode(launch.form)));
    } catch (_) {
      _fail();
    }
  }

  @override
  void dispose() {
    _closing = true;
    _timer?.cancel();
    _user?.cancel();
    final web = _web;
    _web = null;
    if (web != null) unawaited(_discardDocument(web));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    return Scaffold(
        backgroundColor: const Color(0xff17141c),
        body: SafeArea(
            child: _failed
                ? Center(
                    child: TextButton.icon(
                        icon: const Icon(Icons.arrow_back),
                        label: const Text(
                            'تعذّر فتح اللعبة. اضغط للرجوع'),
                        onPressed: () => Navigator.of(context).pop()))
                : Stack(fit: StackFit.expand, children: [
                    if (web != null) WebViewWidget(controller: web),
                    if (_ready)
                      PositionedDirectional(
                        start: 8, top: 6,
                        child: IconButton.filled(
                          tooltip: 'رجوع',
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                    if (!_ready)
                      const ColoredBox(
                          color: Color(0xff17141c),
                          child: Center(child: CircularProgressIndicator())),
                  ])));
  }
}
