import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/colors.dart';
import 'widgets.dart';

/// دخول/تسجيل بالبريد. التسجيل يكتب نفس بنية Firestore الحالية:
/// users/{uid} + users/{uid}/private/profile + usernames/{name} (18+ إلزامي).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool signUp = false, busy = false;
  final email = TextEditingController(), pass = TextEditingController();
  final username = TextEditingController(), display = TextEditingController();
  DateTime? birth;
  String? error;
  bool agreed = false;

  @override
  void dispose() {
    for (final c in [email, pass, username, display]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _is18 {
    if (birth == null) return false;
    final n = DateTime.now();
    var age = n.year - birth!.year;
    if (n.month < birth!.month || (n.month == birth!.month && n.day < birth!.day)) age--;
    return age >= 18;
  }

  String _map(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email': return 'البريد الإلكتروني غير صالح';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential': return 'البريد أو كلمة المرور غير صحيحة';
      case 'email-already-in-use': return 'هذا البريد مسجّل مسبقاً';
      case 'weak-password': return 'كلمة المرور ضعيفة (6 أحرف على الأقل)';
      case 'operation-not-allowed': return 'تسجيل الدخول بالبريد غير مفعّل في Firebase';
      case 'network-request-failed': return 'تعذّر الاتصال بالإنترنت';
      default: return 'تعذّر الدخول (${e.code})';
    }
  }

  Future<void> _submit() async {
    if (!agreed) {
      setState(() => error = 'يجب الموافقة على شروط الخدمة وسياسة الخصوصية');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final auth = FirebaseAuth.instance;
      if (!signUp) {
        await auth.signInWithEmailAndPassword(email: email.text.trim(), password: pass.text);
      } else {
        final u = username.text.trim().toLowerCase();
        if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(u)) throw 'اسم المستخدم: 3-20 حرفاً إنجليزياً صغيراً أو أرقاماً أو _';
        if (display.text.trim().isEmpty || display.text.trim().length > 30) throw 'اسم العرض مطلوب (حتى 30 حرفاً)';
        if (birth == null) throw 'أدخل تاريخ ميلادك';
        if (!_is18) throw 'التطبيق للبالغين 18 سنة فأكثر فقط';
        final cred = await auth.createUserWithEmailAndPassword(email: email.text.trim(), password: pass.text);
        final uid = cred.user!.uid;
        final db = FirebaseFirestore.instance;
        final userRef = db.collection('users').doc(uid);
        final nameRef = db.collection('usernames').doc(u);
        try {
          await db.runTransaction((tx) async {
            if ((await tx.get(nameRef)).exists) throw 'taken';
            tx.set(nameRef, {'uid': uid});
            tx.set(userRef, {
              'username': u,
              'displayName': display.text.trim(),
              'bio': '',
              'createdAt': FieldValue.serverTimestamp(),
            });
            final b = birth!;
            tx.set(userRef.collection('private').doc('profile'), {
              'birthDate': '${b.year.toString().padLeft(4, '0')}-${b.month.toString().padLeft(2, '0')}-${b.day.toString().padLeft(2, '0')}',
            });
          });
        } catch (e) {
          await cred.user!.delete();
          throw e == 'taken' ? 'اسم المستخدم محجوز، اختر غيره' : 'تعذّر إنشاء الملف الشخصي';
        }
      }
    } on FirebaseAuthException catch (e) {
      error = _map(e);
    } catch (e) {
      error = e is String ? e : 'حدث خطأ غير متوقع';
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _field(TextEditingController c, String hint, {bool obscure = false, TextInputType? type}) => Container(
        height: 52,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0xFFD9E2F2), width: 1.5)),
        child: TextField(
          controller: c,
          obscureText: obscure,
          keyboardType: type,
          style: plex(14.5, color: Y.ink),
          cursorColor: Y.mint,
          decoration: InputDecoration(border: InputBorder.none, hintText: hint, hintStyle: plex(14, color: Y.muted)),
        ),
      );

  Widget _bubble(double size, Color bg, IconData icon, Color fg, {double angle = 0}) => Transform.rotate(
        angle: angle,
        child: Container(
          width: size, height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
          child: Icon(icon, size: size * .52, color: fg),
        ),
      );

  /// رسم ترحيبي بسيط بنمط YoHo: فقاعات وأيقونات لعب على خلفية زرقاء فاتحة.
  Widget _hero() => SizedBox(
        height: 250,
        child: Stack(alignment: Alignment.center, children: [
          PositionedDirectional(start: -30, top: 30, child: Container(width: 130, height: 70, decoration: BoxDecoration(color: const Color(0xFFB9D8FF), borderRadius: BorderRadius.circular(30)))),
          PositionedDirectional(end: -40, top: 10, child: Container(width: 190, height: 80, decoration: BoxDecoration(color: const Color(0xFFB9D8FF), borderRadius: BorderRadius.circular(40)))),
          PositionedDirectional(start: 40, bottom: 20, child: _bubble(56, const Color(0xFFFFB3D1), Icons.thumb_up_alt_rounded, Colors.white, angle: -.2)),
          PositionedDirectional(end: 40, top: 40, child: _bubble(60, const Color(0xFF7FA6FF), Icons.emoji_events_rounded, Colors.white, angle: .15)),
          PositionedDirectional(end: 80, bottom: 16, child: _bubble(50, const Color(0xFFA8CBFF), Icons.extension_rounded, Colors.white)),
          Container(
            width: 150, height: 150,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFFFFE85C), Color(0xFFFFB800)])),
            child: const Icon(Icons.mic_rounded, size: 78, color: Color(0xFF3A3A3A)),
          ),
          PositionedDirectional(start: 70, top: 20, child: _bubble(44, const Color(0xFF00E0BE), Icons.sports_esports_rounded, Colors.white, angle: -.3)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Container(
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFC6E0FF), Color(0xFFE6F0FF), Colors.white], stops: [0, .35, .6])),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(26, 16, 26, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Icon(Icons.language_rounded, color: Y.sub, size: 24),
                  const SizedBox(width: 6),
                  Text('العربية', style: plex(14, color: Y.sub)),
                ]),
                _hero(),
                Text('VoiceUp', textAlign: TextAlign.center, style: kufi(32, w: FontWeight.w700, color: Y.ink)),
                const SizedBox(height: 22),
                _field(email, 'البريد الإلكتروني', type: TextInputType.emailAddress),
                _field(pass, 'كلمة المرور', obscure: true),
                if (signUp) ...[
                  _field(username, 'اسم المستخدم (a-z و 0-9 و _)'),
                  _field(display, 'اسم العرض'),
                  GestureDetector(
                    onTap: () async {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                        context: context,
                        initialDate: birth ?? DateTime(now.year - 18, now.month, now.day),
                        firstDate: DateTime(1920),
                        lastDate: now,
                      );
                      if (d != null) setState(() => birth = d);
                    },
                    child: Container(
                      height: 52,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      alignment: AlignmentDirectional.centerStart,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0xFFD9E2F2), width: 1.5)),
                      child: Text(
                        birth == null ? 'تاريخ الميلاد (18+)' : '${birth!.year}-${birth!.month.toString().padLeft(2, '0')}-${birth!.day.toString().padLeft(2, '0')}',
                        style: plex(14, color: birth == null ? Y.muted : Y.ink),
                      ),
                    ),
                  ),
                ],
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(error!, textAlign: TextAlign.center, style: plex(12.5, color: const Color(0xFFE5393F))),
                  ),
                GestureDetector(
                  onTap: busy ? null : _submit,
                  child: Container(
                    height: 54,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(27)),
                    child: busy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                        : Text(signUp ? 'إنشاء حساب' : 'تسجيل الدخول', style: plex(16.5, w: FontWeight.w700, color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () => setState(() { signUp = !signUp; error = null; }),
                  child: Container(
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0xFFD9E2F2), width: 1.5)),
                    child: Text(signUp ? 'لدي حساب بالفعل' : 'إنشاء حساب جديد', style: plex(15, w: FontWeight.w600, color: Y.ink)),
                  ),
                ),
                const SizedBox(height: 22),
                GestureDetector(
                  onTap: () => setState(() => agreed = !agreed),
                  behavior: HitTestBehavior.opaque,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(agreed ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: agreed ? Y.mint : Y.muted, size: 24),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text.rich(
                        TextSpan(style: plex(12.5, color: Y.muted), children: [
                          const TextSpan(text: 'لقد قرأت ووافقت على '),
                          TextSpan(text: 'شروط الخدمة', style: plex(12.5, w: FontWeight.w700, color: Y.ink)),
                          const TextSpan(text: ' و'),
                          TextSpan(text: 'سياسة الخصوصية', style: plex(12.5, w: FontWeight.w700, color: Y.ink)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
