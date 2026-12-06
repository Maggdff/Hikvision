import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/colors.dart';
import 'widgets.dart';

/// شريط يطلب إذن الإشعارات ويحفظ رمز الجهاز في الخادم. يختفي عند الموافقة أو الإغلاق.
class NotifyBanner extends StatefulWidget {
  const NotifyBanner({super.key});
  @override
  State<NotifyBanner> createState() => _NotifyBannerState();
}

class _NotifyBannerState extends State<NotifyBanner> {
  bool show = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _register() async {
    try {
      final t = await FirebaseMessaging.instance.getToken();
      if (t != null) await Api.i.put('/me/push-token', body: {'token': t});
    } catch (_) {}
  }

  Future<void> _check() async {
    try {
      final st = (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus;
      if (st == AuthorizationStatus.authorized || st == AuthorizationStatus.provisional) {
        _register();
        return;
      }
      final dismissed = (await SharedPreferences.getInstance()).getBool('notify_banner_off') ?? false;
      if (!dismissed && mounted) setState(() => show = true);
    } catch (_) {}
  }

  Future<void> _enable() async {
    try {
      final r = await FirebaseMessaging.instance.requestPermission();
      if (r.authorizationStatus == AuthorizationStatus.authorized || r.authorizationStatus == AuthorizationStatus.provisional) {
        await _register();
      }
    } catch (_) {}
    if (mounted) setState(() => show = false);
  }

  Future<void> _close() async {
    try {
      await (await SharedPreferences.getInstance()).setBool('notify_banner_off', true);
    } catch (_) {}
    if (mounted) setState(() => show = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!show) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(color: const Color(0xFFFFF4D6), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        const Icon(Icons.notifications_active_rounded, color: Color(0xFFF59E0B)),
        const SizedBox(width: 10),
        Expanded(child: Text('فعّل الإشعارات لتصلك الرسائل والدعوات', style: plex(12.5, color: Y.ink))),
        GestureDetector(
          onTap: _enable,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(14)),
            child: Text('تفعيل', style: plex(12, w: FontWeight.w700, color: Colors.white)),
          ),
        ),
        IconButton(onPressed: _close, icon: const Icon(Icons.close_rounded, size: 18, color: Y.muted)),
      ]),
    );
  }
}
