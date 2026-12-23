import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/config.dart';
import '../core/colors.dart';
import 'widgets.dart';

Uri? advertisementHttpsUri(String? value) {
  final uri = value == null ? null : Uri.tryParse(value.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

Uri? hostedAdvertisementUri(int id, {String apiUrl = Config.apiUrl}) {
  final base = advertisementHttpsUri(apiUrl);
  if (base == null || base.hasQuery || base.hasFragment || id < 1) return null;
  return base.replace(
      path: '${base.path.replaceFirst(RegExp(r'/+$'), '')}/ads/$id');
}

Future<void> openAdvertisementWeb(BuildContext context, Uri? address) async {
  if (address == null || WebViewPlatform.instance == null) {
    toast(context, 'تعذّر فتح صفحة الإعلان');
    return;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => _AdvertisementWebScreen(address)),
  );
}

class _AdvertisementWebScreen extends StatefulWidget {
  const _AdvertisementWebScreen(this.address);

  final Uri address;

  @override
  State<_AdvertisementWebScreen> createState() =>
      _AdvertisementWebScreenState();
}

class _AdvertisementWebScreenState extends State<_AdvertisementWebScreen> {
  WebViewController? _controller;
  bool _loading = true;
  bool _failed = false;
  Uri? _mainPage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _showError() {
    if (!mounted) return;
    setState(() {
      _failed = true;
      _loading = false;
    });
  }

  Future<void> _load() async {
    setState(() {
      _failed = false;
      _loading = true;
      _mainPage = widget.address;
    });
    try {
      final controller = _controller ??= WebViewController(
        onPermissionRequest: (request) => request.deny(),
      );
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) {
          final uri = advertisementHttpsUri(request.url);
          if (uri == null ||
              (request.isMainFrame && uri.origin != widget.address.origin)) {
            if (request.isMainFrame && _loading) _showError();
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
        onPageStarted: (url) {
          if (!mounted || _failed) return;
          setState(() {
            _mainPage = Uri.tryParse(url);
            _loading = true;
          });
        },
        onPageFinished: (_) {
          if (mounted && _loading) setState(() => _loading = false);
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame == true) _showError();
        },
        onHttpError: (error) {
          if (error.request?.uri == _mainPage) _showError();
        },
      ));
      if (!mounted) return;
      setState(() {});
      await controller.loadRequest(widget.address);
    } catch (_) {
      _showError();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Y.bg,
      appBar: AppBar(
        backgroundColor: Y.bg,
        foregroundColor: Y.ink,
        title: Text('الإعلان', style: kufi(17, color: Y.ink)),
      ),
      body: SafeArea(
        child: _failed
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('تعذّر تحميل صفحة الإعلان',
                        style: plex(15, color: Y.ink)),
                    TextButton(
                      onPressed: _load,
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  if (controller != null) WebViewWidget(controller: controller),
                  if (_loading)
                    const Align(
                      alignment: Alignment.topCenter,
                      child: LinearProgressIndicator(color: Y.mint),
                    ),
                ],
              ),
      ),
    );
  }
}
