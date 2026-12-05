import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/colors.dart';
import 'widgets.dart';

class _Msg {
  final int id;
  final String sender, body;
  final String? mediaUrl;
  _Msg(Map j)
      : id = (j['id'] as num).toInt(),
        sender = j['senderUid'] as String,
        body = j['body'] as String,
        mediaUrl = j['mediaUrl'] as String?;
}

/// محادثة خاصة (استطلاع كل 3 ثوانٍ؛ لا WebSocket بعد).
class ChatScreen extends StatefulWidget {
  final String peerUid, peerName;
  const ChatScreen({super.key, required this.peerUid, required this.peerName});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final me = FirebaseAuth.instance.currentUser!.uid;
  final input = TextEditingController();
  final scroll = ScrollController();
  final List<_Msg> msgs = [];
  Timer? timer;
  bool loading = true, sending = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _poll(first: true);
    timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _poll({bool first = false}) async {
    try {
      final after = msgs.isEmpty ? '' : '?after=${msgs.last.id}';
      final r = await Api.i.get('/dm/${widget.peerUid}$after') as Map;
      final list = (r['messages'] as List).map((e) => _Msg(e as Map)).toList();
      if (!mounted) return;
      if (list.isNotEmpty || first) {
        setState(() {
          msgs.addAll(list);
          loading = false;
          error = null;
        });
        if (list.isNotEmpty) _toEnd();
      }
    } on ApiException catch (e) {
      if (mounted && first) setState(() { error = e.message; loading = false; });
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });

  Future<void> _send() async {
    final t = input.text.trim();
    if (t.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await Api.i.post('/dm/${widget.peerUid}', body: {'body': t});
      input.clear();
      await _poll();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.code == 'dm_blocked' ? 'لا يمكنك مراسلة هذا المستخدم' : e.message);
    }
    if (mounted) setState(() => sending = false);
  }

  Future<void> _sendImage() async {
    if (sending) return;
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1080, maxHeight: 1080, imageQuality: 80);
    if (x == null) return;
    setState(() => sending = true);
    try {
      final bytes = await x.readAsBytes();
      final isPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      await Api.i.postBytes('/dm/${widget.peerUid}/image', bytes, contentType: isPng ? 'image/png' : 'image/jpeg');
      await _poll();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.code == 'dm_blocked' ? 'لا يمكنك مراسلة هذا المستخدم' : e.message);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر إرسال الصورة');
    }
    if (mounted) setState(() => sending = false);
  }

  Widget _bubble(_Msg m) {
    final mine = m.sender == me;
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(color: mine ? Y.mint : Y.card, borderRadius: BorderRadius.only(topLeft: const Radius.circular(18), topRight: const Radius.circular(18), bottomLeft: Radius.circular(mine ? 4 : 18), bottomRight: Radius.circular(mine ? 18 : 4))),
        child: m.mediaUrl != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(m.mediaUrl!, width: 200, fit: BoxFit.cover, cacheWidth: 600, errorBuilder: (_, __, ___) => Text(m.body, style: plex(14, color: mine ? Colors.white : Y.ink))),
              )
            : Text(m.body, style: plex(14, color: mine ? Colors.white : Y.ink, height: 1.5)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(
          backgroundColor: Y.bgTop,
          elevation: 0,
          iconTheme: const IconThemeData(color: Y.ink),
          title: Text(widget.peerName.isEmpty ? 'محادثة' : widget.peerName, style: kufi(18, color: Y.ink)),
        ),
        body: Column(children: [
          Expanded(
            child: loading
                ? const Loading()
                : error != null
                    ? ErrorBox(message: error!, onRetry: () { setState(() { loading = true; error = null; }); _poll(first: true); })
                    : msgs.isEmpty
                        ? Center(child: Text('ابدأ المحادثة', style: plex(13, color: Y.muted)))
                        : ListView.builder(
                            controller: scroll,
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                            itemCount: msgs.length,
                            itemBuilder: (_, i) => _bubble(msgs[i]),
                          ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + MediaQuery.of(context).padding.bottom),
            decoration: const BoxDecoration(color: Y.card, border: Border(top: BorderSide(color: Y.line))),
            child: Row(children: [
              GestureDetector(
                onTap: _sendImage,
                child: const Padding(padding: EdgeInsetsDirectional.only(end: 8), child: Icon(Icons.image_outlined, size: 28, color: Y.sub)),
              ),
              Expanded(
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: Y.bg, borderRadius: BorderRadius.circular(22)),
                  child: TextField(
                    controller: input,
                    maxLength: 500,
                    style: plex(14, color: Y.ink),
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'اكتب رسالة', hintStyle: plex(14, color: Y.muted)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _send,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Y.mint, borderRadius: BorderRadius.circular(22)),
                  child: Text('إرسال', style: plex(14, w: FontWeight.w700, color: Colors.white)),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
