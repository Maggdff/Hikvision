import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/config.dart';

bool get googleAvailable => kIsWeb || Config.googleServerClientId.isNotEmpty;
bool get phoneAvailable => !kIsWeb && Config.phoneSignInEnabled;

String loginError(Object error) {
  final code = error is FirebaseAuthException
      ? error.code
      : error is PlatformException
          ? error.code
          : '';
  // Only surface known status numbers. Platform messages may contain private details.
  if (error is PlatformException && code == 'sign_in_failed') {
    final status = RegExp(r'ApiException:\s*(\d{1,5})\b')
        .firstMatch(error.message ?? '')
        ?.group(1);
    return switch (status) {
      '10' => 'إعدادات Google لا تطابق هذه النسخة. تواصل مع الدعم للتحقق من توقيع التطبيق (Google 10).',
      '7' => 'تعذّر الاتصال بخدمات Google. تحقق من اتصال الإنترنت.',
      '12501' => 'أُلغيت عملية الدخول إلى Google.',
      '12502' => 'هناك محاولة دخول جارية. انتظر حتى تنتهي.',
      null => 'تعذّر الدخول إلى Google. تأكد من تحديث خدمات Google Play.',
      _ => 'تعذّر تسجيل الدخول. أرسل للدعم رمز الخطأ Google $status.',
    };
  }
  return switch (code) {
    'sign_in_canceled' || 'popup-closed-by-user' => 'أُلغيت عملية الدخول.',
    'invalid-google-token' => 'لم يصل رمز تسجيل الدخول من Google. تواصل مع الدعم للتحقق من إعدادات التطبيق.',
    'user-disabled' => 'هذا الحساب معطّل. تواصل مع الدعم.',
    'invalid-api-key' || 'configuration-not-found' => 'إعدادات الدخول غير مكتملة في هذه النسخة. تواصل مع الدعم.',
    'network-request-failed' ||
    'network_error' =>
      'تعذّر الاتصال. حاول مجددًا.',
    'account-exists-with-different-credential' ||
    'credential-already-in-use' ||
    'email-already-in-use' =>
      'هذه الطريقة مرتبطة بحساب آخر. ادخل إلى حسابك الأصلي أولًا.',
    'provider-already-linked' => 'هذه الطريقة مرتبطة بحسابك بالفعل.',
    'invalid-credential' ||
    'user-not-found' =>
      'بيانات تسجيل الدخول غير صحيحة.',
    'invalid-verification-code' => 'رمز الرسالة غير صحيح.',
    'session-expired' ||
    'invalid-verification-id' =>
      'انتهت صلاحية الرمز. ارجع واطلب رمزًا جديدًا.',
    'too-many-requests' ||
    'quota-exceeded' =>
      'تعذّر إرسال رمز آخر الآن. حاول لاحقًا.',
    'operation-not-allowed' ||
    'app-not-authorized' =>
      'طريقة الدخول غير مفعّلة لهذا الإصدار.',
    'requires-recent-login' => 'أعد تسجيل الدخول قبل ربط طريقة جديدة.',
    _ => 'تعذّر إكمال العملية. حاول مجددًا.',
  };
}

Future<void> useGoogle({User? linkTo}) async {
  final auth = FirebaseAuth.instance;
  if (kIsWeb) {
    final provider = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
    if (linkTo == null) {
      await auth.signInWithPopup(provider);
    } else if (auth.currentUser?.uid == linkTo.uid) {
      await linkTo.linkWithPopup(provider);
    }
    return;
  }
  final google = GoogleSignIn(serverClientId: Config.googleServerClientId);
  await google.signOut();
  final account = await google.signIn();
  if (account == null) return;
  final tokens = await account.authentication;
  final token = tokens.idToken;
  if (token == null || token.isEmpty) {
    throw FirebaseAuthException(code: 'invalid-google-token');
  }
  final credential = GoogleAuthProvider.credential(idToken: token);
  if (linkTo == null) {
    await auth.signInWithCredential(credential);
  } else if (auth.currentUser?.uid == linkTo.uid) {
    await linkTo.linkWithCredential(credential);
  }
}

Future<void> verifyPhone(
  BuildContext context,
  Future<void> Function(PhoneAuthCredential) apply,
) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => _PhoneVerificationScreen(apply: apply)),
    );

class _PhoneVerificationScreen extends StatefulWidget {
  const _PhoneVerificationScreen({required this.apply});
  final Future<void> Function(PhoneAuthCredential) apply;

  @override
  State<_PhoneVerificationScreen> createState() =>
      _PhoneVerificationScreenState();
}

class _PhoneVerificationScreenState extends State<_PhoneVerificationScreen> {
  final input = TextEditingController();
  String? verificationId;
  String? error;
  bool sending = false;
  bool verifying = false;
  bool finished = false;
  int attempt = 0;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void complete(PhoneAuthCredential credential) {
    if (!mounted ||
        finished ||
        verifying ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    unawaited(_apply(credential));
  }

  Future<void> _apply(PhoneAuthCredential credential) async {
    setState(() {
      verifying = true;
      error = null;
    });
    try {
      await widget.apply(credential);
      finished = true;
      if (mounted) Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      failed(e);
    } on PlatformException catch (e) {
      failed(e);
    } finally {
      if (mounted) setState(() => verifying = false);
    }
  }

  Future<void> submit() async {
    if (sending || verifying || finished) return;
    final value = input.text.trim().replaceAll(' ', '').replaceAllMapped(
      RegExp('[٠-٩۰-۹]'),
      (match) {
        final digit = match[0]!.codeUnitAt(0);
        return (digit >= 0x06F0 ? digit - 0x06F0 : digit - 0x0660).toString();
      },
    );
    final id = verificationId;
    if (id != null) {
      if (!RegExp(r'^\d{6}$').hasMatch(value)) {
        setState(() => error = 'أدخل رمز الرسالة من 6 أرقام.');
        return;
      }
      complete(
          PhoneAuthProvider.credential(verificationId: id, smsCode: value));
      return;
    }
    if (!RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(value)) {
      setState(() => error = 'أدخل رقم الجوال مع مفتاح الدولة.');
      return;
    }
    setState(() {
      sending = true;
      error = null;
    });
    final pending = ++attempt;
    bool active() => mounted && !finished && pending == attempt;
    void smsReady(String id) {
      if (!active() || verificationId != null) return;
      input.clear();
      setState(() {
        verificationId = id;
        sending = false;
      });
    }

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: value,
        verificationCompleted: (credential) {
          if (active()) complete(credential);
        },
        verificationFailed: (error) {
          if (active()) failed(error);
        },
        codeSent: (id, _) => smsReady(id),
        codeAutoRetrievalTimeout: smsReady,
      );
    } on FirebaseAuthException catch (e) {
      failed(e);
    } on PlatformException catch (e) {
      failed(e);
    }
  }

  void failed(Object e) {
    if (!mounted || finished) return;
    setState(() {
      sending = false;
      error = loginError(e);
    });
  }

  @override
  Widget build(BuildContext context) {
    final code = verificationId != null;
    return PopScope(
      canPop: !verifying,
      child: Scaffold(
        appBar: AppBar(title: Text(code ? 'رمز الرسالة' : 'رقم الجوال')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(code
                  ? 'أدخل الرمز المرسل برسالة SMS.'
                  : 'أرسل رمز التحقق إلى جوالك.'),
              const SizedBox(height: 16),
              TextField(
                controller: input,
                enabled: !sending && !verifying,
                textDirection: TextDirection.ltr,
                keyboardType: code ? TextInputType.number : TextInputType.phone,
                autofillHints: code
                    ? const [AutofillHints.oneTimeCode]
                    : const [AutofillHints.telephoneNumber],
                onSubmitted: (_) => unawaited(submit()),
                decoration: InputDecoration(
                  labelText: code ? 'رمز التحقق' : 'الرقم مع مفتاح الدولة',
                  hintText: code ? '000000' : '+967…',
                  errorText: error,
                  errorMaxLines: 2,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: sending || verifying ? null : submit,
                child: Text(verifying
                    ? 'جارٍ التحقق…'
                    : sending
                        ? 'جارٍ الإرسال…'
                        : code
                            ? 'تحقق'
                            : 'إرسال الرمز'),
              ),
              if (code)
                TextButton(
                  onPressed: verifying
                      ? null
                      : () {
                          input.clear();
                          setState(() {
                            attempt++;
                            verificationId = null;
                            error = null;
                          });
                        },
                  child: const Text('تغيير الرقم أو طلب رمز جديد'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class LinkedLoginMethodsScreen extends StatefulWidget {
  const LinkedLoginMethodsScreen({super.key});

  @override
  State<LinkedLoginMethodsScreen> createState() =>
      _LinkedLoginMethodsScreenState();
}

class _LinkedLoginMethodsScreenState extends State<LinkedLoginMethodsScreen> {
  bool busy = false;
  String? message;

  Future<void> link(bool google) async {
    if (busy) return;
    final auth = FirebaseAuth.instance;
    final current = auth.currentUser;
    if (current == null) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      if (google) {
        await useGoogle(linkTo: current);
      } else {
        await verifyPhone(context, (credential) async {
          if (auth.currentUser?.uid != current.uid) {
            throw FirebaseAuthException(code: 'user-mismatch');
          }
          await current.linkWithCredential(credential);
        });
      }
      if (auth.currentUser?.uid == current.uid) await current.reload();
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => message = loginError(e));
    } on PlatformException catch (e) {
      if (mounted) setState(() => message = loginError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final providers =
        user?.providerData.map((provider) => provider.providerId).toSet() ?? {};
    return Scaffold(
      appBar: AppBar(title: const Text('طرق تسجيل الدخول')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const ListTile(
              title: Text('اربط طريقة أخرى للدخول إلى حساب VoiceUp نفسه.')),
          for (final method in [
            (
              name: 'Google',
              id: 'google.com',
              icon: Icons.account_circle_outlined,
              enabled: googleAvailable
            ),
            (
              name: 'رقم الجوال',
              id: 'phone',
              icon: Icons.phone_iphone,
              enabled: phoneAvailable
            ),
          ])
            ListTile(
              leading: Icon(method.icon),
              title: Text(method.name),
              trailing: providers.contains(method.id)
                  ? const Text('مرتبط')
                  : TextButton(
                      onPressed: busy || !method.enabled
                          ? null
                          : () => link(method.id == 'google.com'),
                      child: Text(method.enabled ? 'ربط' : 'غير متاح'),
                    ),
            ),
          if (message != null) ListTile(title: Text(message!)),
        ],
      ),
    );
  }
}
