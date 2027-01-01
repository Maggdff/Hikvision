import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../core/sfx.dart';
import 'widgets.dart';
import 'android_update.dart';

/// الإعدادات بنمط YoHo: قائمة أيقونات ملونة بفواصل. كل صف هنا يعمل فعلاً.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final user = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    Sfx.load().then((_) { if (mounted) setState(() {}); });
  }

  Widget _row(IconData icon, Color color, String title, {String? value, Widget? trailing, VoidCallback? onTap, Color? titleColor}) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Y.line))),
          child: Row(children: [
            Icon(icon, size: 30, color: color),
            const SizedBox(width: 16),
            Expanded(child: Text(title, style: plex(16, w: FontWeight.w600, color: titleColor ?? Y.ink))),
            if (value != null) Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: Text(value, style: plex(14, color: Y.muted))),
            if (trailing != null) trailing else if (onTap != null) const Icon(Icons.chevron_left_rounded, size: 24, color: Y.muted),
          ]),
        ),
      );

  Widget _gap() => Container(height: 12, color: Y.bg);

  Future<void> _resetPassword() async {
    final mail = user?.email;
    if (mail == null) return toast(context, 'لا يوجد بريد مرتبط بالحساب');
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: mail);
      if (mounted) toast(context, 'أُرسل رابط تغيير كلمة المرور إلى $mail');
    } on FirebaseAuthException catch (_) {
      if (mounted) toast(context, 'تعذّر إرسال الرابط الآن');
    }
  }

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('تسجيل الخروج', style: kufi(17, color: Y.ink)),
          content: Text('هل تريد تسجيل الخروج؟', style: plex(14, color: Y.ink)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء', style: plex(14, color: Y.muted))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('خروج', style: plex(14, w: FontWeight.w700, color: const Color(0xFFE5393F)))),
          ],
        ),
      ),
    );
    if (ok == true) {
      await FirebaseAuth.instance.signOut();
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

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
          title: Text('الإعدادات', style: kufi(19, color: Y.ink)),
        ),
        body: ListView(children: [
          _gap(),
          Container(color: Colors.white, child: Column(children: [
            _row(Icons.shield_outlined, const Color(0xFF1DA1F2), 'الحساب والحماية', value: user?.email, onTap: _resetPassword),
            _row(Icons.language_rounded, const Color(0xFF00C853), 'اللغة', value: 'العربية', onTap: () => toast(context, 'العربية هي اللغة المتاحة حالياً')),
            _row(Icons.volume_up_outlined, const Color(0xFFF59E0B), 'المؤثرات الصوتية',
                trailing: Switch(
                  value: Sfx.enabled,
                  activeColor: Y.mint,
                  onChanged: (v) async {
                    await Sfx.setEnabled(v);
                    if (v) Sfx.play('tap');
                    if (mounted) setState(() {});
                  },
                )),
          ])),
          _gap(),
          Container(color: Colors.white, child: Column(children: [
            if (installedBuild > 0)
              _row(Icons.system_update, Y.mint, 'التحقق من التحديثات',
                value: '1.0.$installedBuild', onTap: () => checkAndroidUpdate(context)),
            _row(Icons.sentiment_satisfied_alt_rounded, const Color(0xFF00C853), 'حول التطبيق', onTap: () => showAboutDialog(context: context, applicationName: 'VoiceUp', applicationLegalese: 'غرف صوتية وألعاب اجتماعية')),
          ])),
          _gap(),
          Container(color: Colors.white, child: _row(Icons.logout_rounded, const Color(0xFFFF4D8D), 'تسجيل الخروج', titleColor: const Color(0xFFFF2E7E), onTap: _signOut)),
        ]),
      ),
    );
  }
}
