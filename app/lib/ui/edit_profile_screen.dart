import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/countries.dart';
import '../core/profiles.dart';
import 'widgets.dart';

/// تعديل الاسم والنبذة والدولة. يكتب على users/{uid} بالحقول المسموحة في قواعد Firestore فقط.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final name = TextEditingController();
  final bio = TextEditingController();
  String? country;
  bool loading = true, saving = false;
  String? error;
  final picker = ImagePicker();
  final Map<int, String> photos = {};
  int? busySlot;

  @override
  void initState() {
    super.initState();
    _load();
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    try {
      final r = await Api.i.get('/users/$uid/photos') as Map;
      if (!mounted) return;
      setState(() {
        photos.clear();
        for (final p in (r['photos'] as List).cast<Map>()) {
          photos[(p['slot'] as num).toInt()] = p['url'] as String;
        }
      });
    } catch (_) {}
  }

  /// الصورة الرمزية = الخانة 0؛ رابطها يُحفظ في Firestore (القواعد تسمح برابط مجلدك فقط).
  Future<void> _syncAvatar(String url) async {
    await FirebaseFirestore.instance.collection('users').doc(uid).update({'photoUrl': url});
    Profiles.invalidate(uid);
    await Profiles.get(uid);
  }

  Future<void> _pickPhoto(int slot) async {
    if (busySlot != null) return;
    final x = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1080, maxHeight: 1080, imageQuality: 80);
    if (x == null) return;
    setState(() => busySlot = slot);
    try {
      final bytes = await x.readAsBytes();
      final isPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final isWebp = bytes.length > 12 && bytes[8] == 0x57 && bytes[9] == 0x45;
      final r = await Api.i.postBytes('/me/photos/$slot', bytes, contentType: isPng ? 'image/png' : (isWebp ? 'image/webp' : 'image/jpeg')) as Map;
      if (slot == 0) await _syncAvatar(r['url'] as String);
      await _loadPhotos();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر رفع الصورة');
    }
    if (mounted) setState(() => busySlot = null);
  }

  Future<void> _removePhoto(int slot) async {
    if (busySlot != null) return;
    setState(() => busySlot = slot);
    try {
      await Api.i.delete('/me/photos/$slot');
      if (slot == 0) await _syncAvatar('');
      await _loadPhotos();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر حذف الصورة');
    }
    if (mounted) setState(() => busySlot = null);
  }

  Widget _photoSlot(int slot) {
    final url = photos[slot];
    final busy = busySlot == slot;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: AspectRatio(
          aspectRatio: 1,
          child: GestureDetector(
            onTap: () => _pickPhoto(slot),
            child: Stack(fit: StackFit.expand, children: [
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: slot == 0 && url != null ? C.amber : C.paperLine, width: slot == 0 && url != null ? 2 : 1)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: url == null
                      ? Center(child: Text(slot == 0 ? 'الرمزية +' : '+', style: plex(slot == 0 ? 11.5 : 20, color: C.paperMuted)))
                      : Image.network(url, fit: BoxFit.cover, cacheWidth: 360, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                ),
              ),
              if (busy) Container(decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(14)), child: const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: C.ink)))),
              if (url != null && !busy)
                Positioned(
                  top: 4, left: 4,
                  child: GestureDetector(
                    onTap: () => _removePhoto(slot),
                    child: Container(
                      width: 22, height: 22,
                      decoration: const BoxDecoration(color: C.ink, shape: BoxShape.circle),
                      child: const Icon(Icons.close, size: 14, color: C.cream),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    name.dispose();
    bio.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final m = d.data();
      name.text = (m?['displayName'] ?? '') as String;
      bio.text = (m?['bio'] ?? '') as String;
      final c = m?['country'];
      country = c is String && kCountries.containsKey(c) ? c : null;
    } catch (_) {
      error = 'تعذّر تحميل بياناتك';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    final n = name.text.trim();
    if (n.isEmpty || n.length > 30) {
      toast(context, 'الاسم مطلوب (حتى 30 حرفاً)');
      return;
    }
    setState(() => saving = true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'displayName': n,
        'bio': bio.text.trim(),
        if (country != null) 'country': country,
      });
      Profiles.invalidate(uid);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => saving = false);
        toast(context, 'تعذّر الحفظ، حاول مجدداً');
      }
    }
  }

  Widget _box(Widget child, {double? h}) => Container(
        height: h,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.paperLine)),
        child: child,
      );

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6, right: 2),
        child: Text(t, style: plex(12, color: C.paperMuted)),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: C.paper,
        appBar: AppBar(
          backgroundColor: C.paper,
          elevation: 0,
          iconTheme: const IconThemeData(color: C.ink),
          title: Text('تعديل البيانات', style: kufi(18, color: C.ink)),
        ),
        body: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: () { setState(() { loading = true; error = null; }); _load(); })
                : ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 24), children: [
                    _label('الصور (الأولى هي صورتك الرمزية)'),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Row(children: [for (var i = 0; i < 4; i++) _photoSlot(i)]),
                    ),
                    _label('الاسم'),
                    _box(TextField(
                      controller: name,
                      maxLength: 30,
                      style: plex(14, color: C.ink),
                      decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
                    ), h: 46),
                    _label('النبذة'),
                    _box(TextField(
                      controller: bio,
                      maxLength: 160,
                      maxLines: 4,
                      style: plex(14, color: C.ink),
                      decoration: const InputDecoration(border: InputBorder.none),
                    )),
                    _label('الدولة'),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final e in kCountries.entries)
                        GestureDetector(
                          onTap: () => setState(() => country = e.key),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: country == e.key ? C.ink : Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: country == e.key ? C.ink : C.paperLine),
                            ),
                            child: Text(e.value, style: plex(13, w: FontWeight.w500, color: country == e.key ? C.amber : C.ink)),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 24),
                    GestureDetector(
                      onTap: saving ? null : _save,
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(16)),
                        child: saving
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: C.onAmber))
                            : Text('حفظ', style: plex(15, w: FontWeight.w600, color: C.onAmber)),
                      ),
                    ),
                  ]),
      ),
    );
  }
}
