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
  String? country, birth;
  List<String> interests = [];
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

  Widget _photoSlot(int slot, {double size = 92}) {
    final url = photos[slot];
    final busy = busySlot == slot;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 10),
      child: SizedBox(
        width: size, height: size,
        child: GestureDetector(
          onTap: () => _pickPhoto(slot),
          child: Stack(fit: StackFit.expand, children: [
            Container(
              decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(14)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: url == null
                    ? const Center(child: Icon(Icons.add_rounded, size: 34, color: Y.ink))
                    : Image.network(url, fit: BoxFit.cover, cacheWidth: 360, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              ),
            ),
            if (busy) Container(decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(14)), child: const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Y.mint)))),
            if (url != null && !busy)
              PositionedDirectional(
                top: 4, end: 4,
                child: GestureDetector(
                  onTap: () => _removePhoto(slot),
                  child: Container(
                    width: 22, height: 22,
                    decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                    child: const Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
          ]),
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
      birth = m?['birthDate'] as String?;
      interests = ((m?['interests'] ?? const []) as List).whereType<String>().toList();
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
        if (birth != null) 'birthDate': birth,
        'interests': interests,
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

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(birth ?? '') ?? DateTime(now.year - 20, 1, 1),
      firstDate: DateTime(1940),
      lastDate: DateTime(now.year - 13, now.month, now.day),
    );
    if (d != null) setState(() => birth = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
  }

  Future<void> _addInterest() async {
    if (interests.length >= 8) {
      toast(context, 'الحد الأقصى 8 علامات');
      return;
    }
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: Colors.white,
          title: Text('علامة اهتمام', style: kufi(16, color: Y.ink)),
          content: TextField(controller: c, maxLength: 16, autofocus: true, style: plex(14, color: Y.ink)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إلغاء', style: plex(14, color: Y.muted))),
            TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text('إضافة', style: plex(14, w: FontWeight.w700, color: Y.mintDark))),
          ],
        ),
      ),
    );
    c.dispose();
    if (v != null && v.isNotEmpty && !interests.contains(v)) setState(() => interests.add(v));
  }

  Widget _box(Widget child, {double? h}) => Container(
        height: h,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        color: Colors.white,
        child: child,
      );

  Widget _label(String t, {String? trailing}) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
        child: Row(children: [
          Expanded(child: Text(t, style: plex(13.5, color: Y.muted))),
          if (trailing != null) Text(trailing, style: plex(13.5, color: Y.muted)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: Y.ink),
          title: Text('تعديل البيانات الشخصية', style: kufi(18, color: Y.ink)),
          actions: [
            GestureDetector(
              onTap: saving ? null : _save,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Center(
                  child: saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Y.mint))
                      : Text('حفظ', style: plex(16, w: FontWeight.w700, color: Y.mintDark)),
                ),
              ),
            ),
          ],
        ),
        body: loading
            ? const Loading()
            : error != null
                ? ErrorBox(message: error!, onRetry: () { setState(() { loading = true; error = null; }); _load(); })
                : ListView(padding: const EdgeInsets.only(bottom: 30), children: [
                    _label('الصورة الرمزية'),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Row(children: [_photoSlot(0, size: 130)])),
                    _label('ألبوم'),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Row(children: [for (var i = 1; i < 4; i++) _photoSlot(i)]),
                    ),
                    _label('الكنية', trailing: '${name.text.length}/30'),
                    _box(TextField(
                      controller: name,
                      maxLength: 30,
                      onChanged: (_) => setState(() {}),
                      style: plex(16, w: FontWeight.w600, color: Y.ink),
                      decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
                    ), h: 58),
                    _label('تاريخ الميلاد'),
                    GestureDetector(
                      onTap: _pickBirth,
                      child: _box(Row(children: [
                        Expanded(child: Text(birth ?? 'اختر التاريخ', style: plex(16, w: FontWeight.w600, color: birth == null ? Y.muted : Y.ink))),
                        const Icon(Icons.chevron_left_rounded, color: Y.ink),
                      ]), h: 58),
                    ),
                    _label('الدولة/المنطقة'),
                    _box(Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final e in kCountries.entries)
                          GestureDetector(
                            onTap: () => setState(() => country = e.key),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: country == e.key ? Y.mint : Y.bg,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Text(e.value, style: plex(13, w: FontWeight.w600, color: country == e.key ? Colors.white : Y.ink)),
                            ),
                          ),
                      ]),
                    )),
                    _label('علامات الاهتمام'),
                    _box(Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final t in interests)
                          GestureDetector(
                            onTap: () => setState(() => interests.remove(t)),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(color: Y.bg, borderRadius: BorderRadius.circular(16)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text(t, style: plex(13, color: Y.ink)),
                                const SizedBox(width: 6),
                                const Icon(Icons.close, size: 14, color: Y.muted),
                              ]),
                            ),
                          ),
                        GestureDetector(
                          onTap: _addInterest,
                          child: Text(interests.isEmpty ? 'انقر لإضافة بطاقة!' : '+ إضافة', style: plex(14, color: Y.muted)),
                        ),
                      ]),
                    )),
                    _label('توقيع شخصية', trailing: '${bio.text.length}/160'),
                    _box(TextField(
                      controller: bio,
                      maxLength: 160,
                      maxLines: 4,
                      onChanged: (_) => setState(() {}),
                      style: plex(15, color: Y.ink),
                      decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'كسلان، لا توقيع الآن', hintStyle: plex(15, color: Y.muted)),
                    )),
                  ]),
      ),
    );
  }
}
