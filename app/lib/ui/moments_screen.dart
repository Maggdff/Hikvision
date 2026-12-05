import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import 'widgets.dart';

class Moment {
  final int id;
  final String body, createdAt;
  final String? imageUrl;
  Moment(Map j)
      : id = (j['id'] as num).toInt(),
        body = (j['body'] ?? '') as String,
        createdAt = (j['createdAt'] ?? '') as String,
        imageUrl = j['imageUrl'] as String?;
}

/// لحظات مستخدم: نص أو صورة. صاحب الحساب يضيف ويحذف.
class MomentsList extends StatefulWidget {
  final String uid;
  const MomentsList({super.key, required this.uid});
  @override
  State<MomentsList> createState() => _MomentsListState();
}

class _MomentsListState extends State<MomentsList> {
  final me = FirebaseAuth.instance.currentUser!.uid;
  List<Moment>? items;
  String? error;
  final text = TextEditingController();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Api.i.get('/users/${widget.uid}/moments') as Map;
      if (mounted) setState(() { items = (r['moments'] as List).map((e) => Moment(e as Map)).toList(); error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _post() async {
    final t = text.text.trim();
    if (t.isEmpty || busy) return;
    setState(() => busy = true);
    try {
      await Api.i.post('/me/moments', body: {'body': t});
      text.clear();
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _postImage() async {
    if (busy) return;
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1080, maxHeight: 1080, imageQuality: 80);
    if (x == null) return;
    setState(() => busy = true);
    try {
      final bytes = await x.readAsBytes();
      final isPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      await Api.i.postBytes('/me/moments/image', bytes, contentType: isPng ? 'image/png' : 'image/jpeg');
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر رفع الصورة');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _delete(Moment m) async {
    try {
      await Api.i.delete('/me/moments/${m.id}');
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final self = widget.uid == me;
    final list = items;
    return Column(children: [
      if (self)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
          decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: text,
                maxLength: 500,
                style: plex(14, color: Y.ink),
                decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'شارك لحظة…', hintStyle: plex(14, color: Y.muted)),
              ),
            ),
            IconButton(onPressed: _postImage, icon: const Icon(Icons.image_outlined, color: Y.sub)),
            TextButton(onPressed: _post, child: Text('نشر', style: plex(14, w: FontWeight.w700, color: Y.mintDark))),
          ]),
        ),
      if (error != null)
        Text(error!, style: plex(13, color: Y.muted))
      else if (list == null)
        const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: Y.mint))
      else if (list.isEmpty)
        Padding(padding: const EdgeInsets.all(24), child: Text('لا توجد لحظات بعد', style: plex(13, color: Y.muted)))
      else
        for (final m in list)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Y.card, borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(Profiles.peek(widget.uid)?.name ?? '', style: plex(13.5, w: FontWeight.w700, color: Y.ink))),
                Text(m.createdAt.length >= 10 ? m.createdAt.substring(0, 10) : '', style: plex(11.5, color: Y.muted)),
                if (self)
                  GestureDetector(onTap: () => _delete(m), child: const Padding(padding: EdgeInsets.only(right: 10), child: Icon(Icons.delete_outline_rounded, size: 20, color: Y.muted))),
              ]),
              if (m.body.isNotEmpty) ...[const SizedBox(height: 8), Text(m.body, style: plex(14, color: Y.ink, height: 1.6))],
              if (m.imageUrl != null) ...[
                const SizedBox(height: 8),
                ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(m.imageUrl!, fit: BoxFit.cover, width: double.infinity, height: 220, cacheWidth: 900, errorBuilder: (_, __, ___) => const SizedBox(height: 40))),
              ],
            ]),
          ),
    ]);
  }
}

class MomentsScreen extends StatelessWidget {
  final String uid;
  const MomentsScreen({super.key, required this.uid});
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Y.bg,
          appBar: AppBar(backgroundColor: Y.bgTop, elevation: 0, iconTheme: const IconThemeData(color: Y.ink), title: Text('لحظات', style: kufi(18, color: Y.ink))),
          body: ListView(padding: const EdgeInsets.all(16), children: [MomentsList(uid: uid)]),
        ),
      );
}
