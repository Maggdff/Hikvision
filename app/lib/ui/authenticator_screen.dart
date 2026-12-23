import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'widgets.dart';

Future<void> resolveAuthenticatorSignIn(
  BuildContext context,
  MultiFactorResolver resolver,
) async {
  final factors =
      resolver.hints.where((hint) => hint.factorId == 'totp').toList();
  if (factors.isEmpty) {
    throw FirebaseAuthException(code: 'unsupported-second-factor');
  }
  final factor = factors.length == 1
      ? factors.single
      : await showDialog<MultiFactorInfo>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('اختر تطبيق المصادقة'),
            children: [
              for (final (index, hint) in factors.indexed)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, hint),
                  child:
                      Text(hint.displayName ?? 'تطبيق المصادقة ${index + 1}'),
                ),
            ],
          ),
        );
  if (!context.mounted || factor == null) return;
  await Navigator.of(context).push<bool>(MaterialPageRoute(
    builder: (_) => AuthenticatorScreen(
      onVerify: (code) async {
        final assertion = await TotpMultiFactorGenerator.getAssertionForSignIn(
            factor.uid, code);
        await resolver.resolveSignIn(assertion);
      },
    ),
  ));
}

Future<void> setUpAuthenticator(BuildContext context) async {
  final auth = FirebaseAuth.instance;
  final user = auth.currentUser;
  final email = user?.email;
  if (user == null || email == null) return;

  void notify(String message) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  try {
    await user.reload();
    final current = auth.currentUser;
    if (!context.mounted || current == null || current.uid != user.uid) return;
    if (!current.emailVerified) {
      await current.sendEmailVerification();
      notify(
          'أرسلنا رابط تأكيد البريد. افتحه ثم أعد اختيار تفعيل التحقق الثنائي.');
      return;
    }
    final factors = await current.multiFactor.getEnrolledFactors();
    if (!context.mounted) return;
    if (factors.any((factor) => factor.factorId == 'totp')) {
      notify(
          'التحقق الثنائي مفعّل. سجّل الخروج ثم ادخل باستخدام رمز تطبيق المصادقة.');
      return;
    }
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _ConfirmPasswordDialog(),
    );
    if (!context.mounted ||
        password == null ||
        auth.currentUser?.uid != current.uid) {
      return;
    }
    await current.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
    final session = await current.multiFactor.getSession();
    final secret = await TotpMultiFactorGenerator.generateSecret(session);
    if (!context.mounted) return;
    final enabled = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => AuthenticatorScreen(
        setupKey: secret.secretKey,
        codeLength: secret.codeLength ?? 6,
        onVerify: (code) async {
          if (auth.currentUser?.uid != current.uid) {
            throw FirebaseAuthException(code: 'user-mismatch');
          }
          final assertion =
              await TotpMultiFactorGenerator.getAssertionForEnrollment(
                  secret, code);
          await current.multiFactor.enroll(assertion, displayName: 'VoiceUp');
        },
      ),
    ));
    if (enabled == true && auth.currentUser?.uid == current.uid) {
      await auth.signOut();
    }
  } on FirebaseAuthMultiFactorException {
    notify('سجّل الخروج وأكمل التحقق الثنائي عند الدخول أولًا.');
  } on FirebaseAuthException catch (e) {
    notify(switch (e.code) {
      'wrong-password' || 'invalid-credential' => 'كلمة المرور غير صحيحة.',
      'network-request-failed' => 'تعذّر الاتصال. حاول مجددًا.',
      'operation-not-allowed' =>
        'إعداد تطبيق المصادقة غير متاح حاليًا لهذا الحساب.',
      _ => 'تعذّر إعداد التحقق الثنائي. حاول مجددًا.',
    });
  }
}

class _ConfirmPasswordDialog extends StatefulWidget {
  const _ConfirmPasswordDialog();

  @override
  State<_ConfirmPasswordDialog> createState() => _ConfirmPasswordDialogState();
}

class _ConfirmPasswordDialogState extends State<_ConfirmPasswordDialog> {
  final password = TextEditingController();

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  void confirm() {
    if (password.text.isNotEmpty) Navigator.pop(context, password.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('أكد كلمة المرور'),
        content: TextField(
          controller: password,
          autofocus: true,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => confirm(),
          decoration: const InputDecoration(labelText: 'كلمة المرور'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(onPressed: confirm, child: const Text('متابعة')),
        ],
      );
}

class AuthenticatorScreen extends StatefulWidget {
  const AuthenticatorScreen({
    super.key,
    required this.onVerify,
    this.setupKey,
    this.codeLength = 6,
  });

  final Future<void> Function(String code) onVerify;
  final String? setupKey;
  final int codeLength;

  @override
  State<AuthenticatorScreen> createState() => _AuthenticatorScreenState();
}

class _AuthenticatorScreenState extends State<AuthenticatorScreen> {
  static const mint = Color(0xFF69EBD3);
  static const secondary = Color(0xFFB7C9D9);
  static const border = Color(0xFF375367);

  final code = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> verify() async {
    if (busy || code.text.length != widget.codeLength) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onVerify(code.text);
      if (mounted) Navigator.pop(context, true);
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => error = switch (e.code) {
              'invalid-verification-code' ||
              'invalid-otp' ||
              'code-expired' =>
                'الرمز غير صحيح أو انتهت صلاحيته. أدخل الرمز الحالي.',
              'session-expired' ||
              'invalid-multi-factor-session' ||
              'invalid-multi-factor-enrollment-id' ||
              'missing-multi-factor-session' =>
                'انتهت جلسة التحقق. ارجع وأعد المحاولة.',
              'network-request-failed' =>
                'تعذّر الاتصال بالإنترنت. حاول مجددًا.',
              'too-many-requests' =>
                'محاولات كثيرة. انتظر قليلًا قبل المحاولة مجددًا.',
              _ => 'تعذّر التحقق. راجع الرمز أو أعد المحاولة.',
            });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _codeField() {
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: border),
    );
    return TextField(
      controller: code,
      enabled: !busy,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => verify(),
      onChanged: (_) => setState(() => error = null),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      cursorColor: mint,
      style: plex(22, color: Colors.white).copyWith(letterSpacing: 9),
      inputFormatters: [
        TextInputFormatter.withFunction((_, value) {
          final ascii = String.fromCharCodes(value.text.codeUnits.map((digit) {
            if (digit >= 0x0660 && digit <= 0x0669) {
              return digit - 0x0660 + 0x30;
            }
            if (digit >= 0x06F0 && digit <= 0x06F9) {
              return digit - 0x06F0 + 0x30;
            }
            return digit;
          }));
          return value.copyWith(text: ascii);
        }),
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(widget.codeLength),
      ],
      decoration: InputDecoration(
        hintText: List.filled(widget.codeLength, '–').join(),
        hintStyle: plex(22, color: secondary).copyWith(letterSpacing: 9),
        filled: true,
        fillColor: const Color(0xFF101D2F),
        border: outline,
        enabledBorder: outline,
        focusedBorder: outline.copyWith(
          borderSide: const BorderSide(color: mint, width: 1.5),
        ),
      ),
    );
  }

  Widget _card(String? setupKey) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF142438),
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(26),
      ),
      padding: const EdgeInsets.fromLTRB(22, 25, 22, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                color: const Color(0xFF1C454B),
                border: Border.all(color: const Color(0xFF377D78)),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(Icons.verified_user_outlined,
                  color: mint, size: 33),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            setupKey == null ? 'التحقق الثنائي' : 'تفعيل التحقق الثنائي',
            textAlign: TextAlign.center,
            style: kufi(20, w: FontWeight.w700, color: Colors.white),
          ),
          const SizedBox(height: 10),
          Text(
            setupKey == null
                ? 'أدخل الرمز الحالي من تطبيق المصادقة لإكمال تسجيل الدخول.'
                : 'أضف المفتاح إلى تطبيق المصادقة ثم أدخل الرمز الذي يظهر فيه.',
            textAlign: TextAlign.center,
            style: plex(15, color: secondary),
          ),
          if (setupKey != null) ...[
            const SizedBox(height: 16),
            SelectableText(
              setupKey,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              style: plex(15, w: FontWeight.w700, color: mint),
            ),
          ],
          const SizedBox(height: 24),
          Text('رمز التحقق',
              style: plex(15, w: FontWeight.w600, color: Colors.white)),
          const SizedBox(height: 8),
          _codeField(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Semantics(
                liveRegion: true,
                child: Text(error!,
                    style: plex(13, color: const Color(0xFFFFABB7))),
              ),
            ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 52),
              backgroundColor: mint,
              foregroundColor: const Color(0xFF102F31),
              disabledBackgroundColor: const Color(0xFF285453),
              disabledForegroundColor: const Color(0xFFD2E7E4),
              textStyle: plex(16, w: FontWeight.w700),
            ),
            onPressed:
                !busy && code.text.length == widget.codeLength ? verify : null,
            child: busy
                ? const SizedBox.square(
                    dimension: 20,
                    child:
                        CircularProgressIndicator(strokeWidth: 2, color: mint),
                  )
                : Text(setupKey == null
                    ? 'تأكيد الدخول'
                    : 'تفعيل وتسجيل الدخول مجددًا'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final setupKey = widget.setupKey;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !busy,
        child: Scaffold(
          backgroundColor: const Color(0xFF0C1729),
          body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(.55, -.72),
                radius: 1.13,
                colors: [Color(0xFF194655), Color(0xFF0C1729)],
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
                        padding: const EdgeInsets.fromLTRB(22, 24, 22, 30),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('VoiceUp',
                                textAlign: TextAlign.center,
                                style: kufi(21,
                                    w: FontWeight.w700, color: Colors.white)),
                            const SizedBox(height: 30),
                            _card(setupKey),
                            const SizedBox(height: 14),
                            TextButton(
                              onPressed:
                                  busy ? null : () => Navigator.pop(context),
                              child: Text(
                                setupKey == null
                                    ? 'العودة إلى تسجيل الدخول'
                                    : 'إلغاء الإعداد',
                                style: plex(14,
                                    w: FontWeight.w600, color: secondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
