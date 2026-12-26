import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../core/api.dart';
import '../core/colors.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'widgets.dart';
import 'room_reports.dart';

/// صورة الغرفة المربعة: رابط الصورة إن وُجد وإلا حرف أول على لون ثابت.
class RoomImage extends StatelessWidget {
  final String? url;
  final String title, id;
  final double size;
  final double radius;
  const RoomImage({super.key, required this.url, required this.title, required this.id, required this.size, this.radius = 12});

  @override
  Widget build(BuildContext context) {
    final p = C.paletteFor(id);
    final letter = title.trim().isEmpty ? '؟' : String.fromCharCode(title.trim().runes.first);
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p[0], borderRadius: BorderRadius.circular(radius)),
      child: Text(letter, style: kufi(size * .42, color: p[1])),
    );
    if (url == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(url!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
    );
  }
}

/// ورقة معلومات الغرفة (بيضاء كالمرجع): الصورة وتغييرها، الاسم وتعديله، ومسؤولو الغرفة.
class RoomInfoSheet extends StatefulWidget {
  final RoomState state;
  final bool isOwner;
  final VoidCallback onChanged;
  const RoomInfoSheet({super.key, required this.state, required this.isOwner, required this.onChanged});
  @override
  State<RoomInfoSheet> createState() => _RoomInfoSheetState();
}

class _RoomInfoSheetState extends State<RoomInfoSheet> {
  late String title = widget.state.title;
  late String? imageUrl = widget.state.imageUrl;
  late List<String> mods = [...widget.state.moderators];
  bool busy = false;
  static const maxMods = 12;

  @override
  void initState() {
    super.initState();
    for (final u in [widget.state.ownerUid, ...mods]) {
      Profiles.get(u).then((_) { if (mounted) setState(() {}); });
    }
  }

  Future<void> _pickImage() async {
    if (busy) return;
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1080, maxHeight: 1080, imageQuality: 80);
    if (x == null) return;
    setState(() => busy = true);
    try {
      final bytes = await x.readAsBytes();
      final isPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final isWebp = bytes.length > 12 && bytes[8] == 0x57 && bytes[9] == 0x45;
      final r = await Api.i.postBytes('/rooms/${widget.state.id}/image', bytes, contentType: isPng ? 'image/png' : (isWebp ? 'image/webp' : 'image/jpeg')) as Map;
      if (mounted) setState(() => imageUrl = r['url'] as String);
      widget.onChanged();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.code == 'storage_not_configured' ? 'التخزين غير مفعّل على الخادم' : e.message);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر رفع الصورة');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _editTitle() async {
    final ctl = TextEditingController(text: title);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('اسم الغرفة', style: kufi(17, color: Colors.black87)),
          content: TextField(controller: ctl, maxLength: 60, autofocus: true, decoration: const InputDecoration(hintText: 'اسم الغرفة')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (v == null || v == title) return;
    try {
      final r = await Api.i.put('/rooms/${widget.state.id}/title', body: {'title': v}) as Map;
      if (mounted) setState(() => title = r['title'] as String);
      widget.onChanged();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.code == 'invalid_title' ? 'الاسم من 3 إلى 60 حرفاً' : e.message);
    }
  }

  Future<void> _removeMod(String uid) async {
    try {
      await Api.i.delete('/rooms/${widget.state.id}/moderators/$uid');
      if (mounted) setState(() => mods.remove(uid));
      widget.onChanged();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Widget _adminRow(String uid, {required bool owner}) {
    final name = Profiles.peek(uid)?.name ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Avatar(name: name, key2: uid, size: 52),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name.isEmpty ? '…' : name, maxLines: 1, overflow: TextOverflow.ellipsis, style: kufi(15, color: Colors.black87)),
            const SizedBox(height: 3),
            Text(owner ? 'مالك الغرفة' : 'مشرف', style: plex(11.5, color: owner ? C.amber : Colors.black45)),
          ]),
        ),
        if (!owner && widget.isOwner)
          GestureDetector(
            onTap: () => _removeMod(uid),
            child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.delete_outline_rounded, size: 26, color: Colors.black38)),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    const ink = Colors.black87;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        height: MediaQuery.of(context).size.height * .86,
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
        child: SafeArea(
          top: false,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 24), children: [
            Row(children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 38, height: 38,
                  decoration: const BoxDecoration(color: Colors.black38, shape: BoxShape.circle),
                  child: const Icon(Icons.close_rounded, color: Colors.white, size: 22),
                ),
              ),
              const Spacer(),
              Stack(clipBehavior: Clip.none, children: [
                RoomImage(url: imageUrl, title: title, id: widget.state.id, size: 120, radius: 16),
                if (widget.isOwner)
                  Positioned(
                    bottom: -8, left: -8,
                    child: GestureDetector(
                      onTap: _pickImage,
                      child: Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(color: const Color(0xFF16C860), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                        child: busy
                            ? const Padding(padding: EdgeInsets.all(9), child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                            : const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 19),
                      ),
                    ),
                  ),
              ]),
            ]),
            const SizedBox(height: 22),
            GestureDetector(
              onTap: widget.isOwner ? _editTitle : null,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                decoration: BoxDecoration(color: const Color(0xFFF3F4F8), borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: kufi(18, color: ink))),
                  if (widget.isOwner) const Icon(Icons.edit_note_rounded, size: 26, color: Colors.black45),
                ]),
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: InkWell(
                onTap: widget.state.publicId == null ? null : () {
                  Clipboard.setData(ClipboardData(text: widget.state.publicId.toString()));
                  toast(context, 'تم نسخ رقم الغرفة');
                },
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('ID ${widget.state.publicId ?? '—'}', textDirection: TextDirection.ltr, style: plex(12, color: Colors.black45)),
                  const SizedBox(width: 5),
                  const Icon(Icons.copy_rounded, size: 15, color: Colors.black45),
                ]),
              ),
            ),
            const SizedBox(height: 22),
            Text('مسؤول الغرفة (${mods.length}/$maxMods)', style: kufi(17, color: ink)),
            const SizedBox(height: 6),
            _adminRow(widget.state.ownerUid, owner: true),
            const Divider(height: 1),
            for (final u in mods) ...[_adminRow(u, owner: false), const Divider(height: 1)],
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('إبلاغ عن الغرفة', style: TextStyle(color: Colors.black87)),
              onTap: () async {
                final receipt = await showDialog<String>(context: context,
                  builder: (_) => RoomReportDialog(roomId: widget.state.id));
                if (mounted && receipt != null) toast(context, receipt);
              },
            ),
            if (mods.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Text('لا يوجد مشرفون بعد. عيّن مشرفاً من ملف العضو داخل الغرفة.', style: plex(12.5, color: Colors.black45))),
          ]),
        ),
      ),
    );
  }
}
