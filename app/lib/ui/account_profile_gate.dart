import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AccountProfileGate extends StatefulWidget {
  const AccountProfileGate({super.key, required this.uid, required this.child});

  final String uid;
  final Widget child;

  @override
  State<AccountProfileGate> createState() => _AccountProfileGateState();
}

class _AccountProfileGateState extends State<AccountProfileGate> {
  late Future<DocumentSnapshot<Map<String, dynamic>>> profile = _profile.get();
  final username = TextEditingController();
  final display = TextEditingController();
  DateTime? birth;
  bool saving = false;
  String? error;

  FirebaseFirestore get store => FirebaseFirestore.instance;
  DocumentReference<Map<String, dynamic>> get _profile =>
      store.collection('users').doc(widget.uid);

  @override
  void dispose() {
    username.dispose();
    display.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
    final handle = username.text.trim().toLowerCase();
    final name = display.text.trim();
    final date = birth;
    final now = DateTime.now();
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(handle) ||
        name.isEmpty ||
        name.length > 30) {
      setState(() => error =
          'أدخل اسم عرض واسم مستخدم من 3 إلى 20 حرفًا إنجليزيًا أو رقمًا أو شرطة سفلية.');
      return;
    }
    if (date == null ||
        DateTime(date.year + 18, date.month, date.day).isAfter(now)) {
      setState(() =>
          error = 'أدخل تاريخ ميلاد صالحًا. التطبيق للبالغين 18 سنة فأكثر.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await store.runTransaction((tx) async {
        if ((await tx.get(_profile)).exists) return;
        final claim = store.collection('usernames').doc(handle);
        if ((await tx.get(claim)).exists) throw const _NameTaken();
        tx.set(claim, {'uid': widget.uid});
        tx.set(_profile, {
          'username': handle,
          'displayName': name,
          'bio': '',
          'createdAt': FieldValue.serverTimestamp(),
        });
        tx.set(_profile.collection('private').doc('profile'), {
          'birthDate':
              '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        });
      });
      if (mounted) setState(() => profile = _profile.get());
    } on _NameTaken {
      if (mounted) {
        setState(() => error = 'اسم المستخدم محجوز. اختر اسمًا آخر.');
      }
    } on FirebaseException {
      if (mounted) setState(() => error = 'تعذّر حفظ الملف. حاول مجددًا.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: profile,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
                body: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.data?.exists == true) return widget.child;
          return Scaffold(
            appBar: AppBar(title: const Text('إكمال الملف الشخصي')),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (snapshot.hasError) ...[
                    const Text('تعذّر تحميل الملف الشخصي.'),
                    FilledButton(
                      onPressed: () => setState(() => profile = _profile.get()),
                      child: const Text('إعادة المحاولة'),
                    ),
                  ] else ...[
                    TextField(
                        controller: username,
                        enabled: !saving,
                        decoration:
                            const InputDecoration(labelText: 'اسم المستخدم')),
                    TextField(
                        controller: display,
                        enabled: !saving,
                        decoration:
                            const InputDecoration(labelText: 'اسم العرض')),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: saving
                          ? null
                          : () async {
                              final now = DateTime.now();
                              final latest =
                                  DateTime(now.year - 18, now.month, now.day);
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: birth ?? latest,
                                firstDate: DateTime(1920),
                                lastDate: latest,
                              );
                              if (mounted && picked != null) {
                                setState(() => birth = picked);
                              }
                            },
                      child: Text(birth?.toIso8601String().split('T').first ??
                          'تاريخ الميلاد'),
                    ),
                    if (error != null) Text(error!),
                    FilledButton(
                        onPressed: saving ? null : save,
                        child: const Text('حفظ ومتابعة')),
                  ],
                  TextButton(
                    onPressed: saving ? null : FirebaseAuth.instance.signOut,
                    child: const Text('تسجيل الخروج'),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

class _NameTaken implements Exception {
  const _NameTaken();
}
