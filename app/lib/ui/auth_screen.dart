import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'login_methods.dart';
import 'widgets.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static const mint = Color(0xFF087E67);
  static const muted = Color(0xFF496761);
  bool agreed = false;
  bool busy = false;
  String? error;

  Future<void> _start(Future<void> Function() action) async {
    if (busy) return;
    if (!agreed) {
      setState(() => error = 'وافق على الشروط وسياسة الخصوصية للمتابعة.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => error = loginError(e));
    } on PlatformException catch (e) {
      if (mounted) setState(() => error = loginError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _phone() async {
    await verifyPhone(context, (credential) async {
      await FirebaseAuth.instance.signInWithCredential(credential);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFD9FAEE), Color(0xFFF8FCFA), Colors.white],
              stops: [0, .58, .86],
            ),
          ),
          child: SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 440),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 26, vertical: 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 78,
                              height: 78,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE0F6EE),
                                border:
                                    Border.all(color: const Color(0xFFB2E5D4)),
                                borderRadius: BorderRadius.circular(26),
                              ),
                              child: const Icon(Icons.graphic_eq_rounded,
                                  size: 43, color: mint),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text('VoiceUp',
                              textAlign: TextAlign.center,
                              style: kufi(31,
                                  w: FontWeight.w700,
                                  color: const Color(0xFF152D29))),
                          const SizedBox(height: 30),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: mint,
                              foregroundColor: Colors.white,
                              iconColor: Colors.white,
                              disabledBackgroundColor: const Color(0xFFE7F0EC),
                              disabledForegroundColor: muted,
                              minimumSize: const Size(0, 54),
                              textStyle: plex(16, w: FontWeight.w700),
                            ),
                            icon: const Icon(Icons.account_circle_outlined),
                            onPressed: !busy && googleAvailable
                                ? () => _start(useGoogle)
                                : null,
                            label: const Text('المتابعة عبر Google'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF152D29),
                              iconColor: mint,
                              disabledForegroundColor: muted,
                              side: const BorderSide(color: Color(0xFFA9C8BE)),
                              minimumSize: const Size(0, 54),
                              textStyle: plex(16, w: FontWeight.w600),
                            ),
                            icon: const Icon(Icons.phone_iphone_rounded),
                            onPressed: !busy && phoneAvailable
                                ? () => _start(_phone)
                                : null,
                            label: const Text('المتابعة برقم الجوال'),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              for (final name in [
                                'فيسبوك',
                                'تيك توك',
                                'سناب شات'
                              ])
                                Chip(
                                  label:
                                      Text(name, style: plex(13, color: muted)),
                                  backgroundColor: const Color(0xFFF0F6F3),
                                  side: const BorderSide(
                                      color: Color(0xFFD8E6E0)),
                                ),
                            ],
                          ),
                          Text('هذه الطرق بانتظار التفعيل',
                              textAlign: TextAlign.center,
                              style: plex(12, color: muted)),
                          const SizedBox(height: 14),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            activeColor: mint,
                            checkColor: Colors.white,
                            side: const BorderSide(color: muted, width: 1.5),
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text('أوافق على شروط الخدمة وسياسة الخصوصية',
                                style: plex(13, color: muted)),
                            value: agreed,
                            onChanged: busy
                                ? null
                                : (value) => setState(() {
                                      agreed = value ?? false;
                                      if (agreed) error = null;
                                    }),
                          ),
                          if (error != null)
                            Text(error!,
                                textAlign: TextAlign.center,
                                style:
                                    plex(13, color: const Color(0xFFA12C3E))),
                          if (busy) const LinearProgressIndicator(color: mint),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
