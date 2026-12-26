import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/sfx.dart';
import 'widgets.dart';
import '../core/vip_styles.dart';
import 'vip_skins.dart';
import 'connections.dart';
import 'visible_polling.dart';

class _Msg {
  final int id;
  final String sender, body;
  final String? mediaUrl, kind;
  final int durationMs;
  _Msg(Map j)
      : id = (j['id'] as num).toInt(),
        sender = j['senderUid'] as String,
        body = j['body'] as String,
        mediaUrl = j['mediaUrl'] as String?,
        kind = j['kind'] as String?,
        durationMs = ((j['durationMs'] ?? 0) as num).toInt();
}

/// فقاعة رسالة صوتية مع تشغيل/إيقاف.
class _VoiceBubble extends StatefulWidget {
  final String url;
  final int durationMs;
  final bool mine;
  const _VoiceBubble({required this.url, required this.durationMs, required this.mine});
  @override
  State<_VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<_VoiceBubble> {
  AudioPlayer? _p;
  bool playing = false;
  StreamSubscription<PlayerState>? _sub;

  Future<void> _toggle() async {
    try {
      if (_p == null) {
        final p = AudioPlayer();
        _p = p;
        _sub = p.playerStateStream.listen((st) {
          if (!mounted) return;
          if (st.processingState == ProcessingState.completed) {
            p.pause();
            p.seek(Duration.zero);
            setState(() => playing = false);
          } else {
            setState(() => playing = st.playing);
          }
        });
        await p.setUrl(widget.url);
      }
      if (playing) {
        await _p!.pause();
      } else {
        await _p!.play();
      }
    } catch (_) {
      if (mounted) toast(context, 'تعذّر تشغيل الرسالة الصوتية');
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _p?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.mine ? Colors.white : Y.ink;
    final sec = (widget.durationMs / 1000).round().clamp(1, 600);
    return GestureDetector(
      onTap: _toggle,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, size: 34, color: fg),
        const SizedBox(width: 8),
        ...List.generate(14, (i) => Container(width: 3, height: 6.0 + (i * 7 % 13), margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(color: fg.withValues(alpha:.75), borderRadius: BorderRadius.circular(2)))),
        const SizedBox(width: 8),
        Text("$sec''", style: plex(12.5, color: fg)),
      ]),
    );
  }
}

/// محادثة خاصة (استطلاع كل 3 ثوانٍ؛ لا WebSocket بعد).
class ChatScreen extends StatefulWidget {
  final String peerUid, peerName;
  const ChatScreen({super.key, required this.peerUid, required this.peerName});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver,VisiblePolling<ChatScreen>{
  @override
  Duration get refreshInterval=>const Duration(seconds:3);
  @override
  Future<void> refreshVisible()=>_poll(first:msgs.isEmpty);
  int _connectionsRevision=0;
  bool _inFlight=false,_again=false;
  final me = FirebaseAuth.instance.currentUser!.uid;
  final input = TextEditingController();
  final scroll = ScrollController();
  final List<_Msg> msgs = [];
  bool loading = true, sending = false, recording = false;
  final _rec = AudioRecorder();
  final _sw = Stopwatch();
  String? _recPath;
  String? error;

  @override
  void initState() {
    super.initState();
    Sfx.load();

  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _poll({bool first = false}) async {
    if(!mounted)return;
    if(_inFlight){_again=true;return;}
    _inFlight=true;
    try {
      VipStyles.prefetch([me,widget.peerUid]).then((_){if(mounted && msgs.isNotEmpty) setState((){});});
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
        if (!first && list.any((m) => m.sender != me)) Sfx.play('notify');
      }
    } on ApiException catch (e) {
      if (mounted && first) setState(() { error = e.message; loading = false; });
    } finally {
      _inFlight=false;
      if(mounted&&_again){_again=false;unawaited(_poll(first:loading));}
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

  Future<void> _micTap() async {
    if (sending) return;
    if (!recording) {
      try {
        if (!await _rec.hasPermission()) {
          if (mounted) toast(context, 'اسمح باستخدام الميكروفون');
          return;
        }
        _recPath = '${Directory.systemTemp.path}/dm_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 48000, sampleRate: 24000, numChannels: 1), path: _recPath!);
        _sw..reset()..start();
        if (mounted) setState(() => recording = true);
      } catch (_) {
        if (mounted) toast(context, 'تعذّر بدء التسجيل');
      }
      return;
    }
    await _finishVoice(send: true);
  }

  Future<void> _finishVoice({required bool send}) async {
    _sw.stop();
    final ms = _sw.elapsedMilliseconds;
    String? path;
    try {
      path = await _rec.stop();
    } catch (_) {}
    if (mounted) setState(() => recording = false);
    if (path == null) return;
    final f = File(path);
    try {
      if (!send || ms < 700) {
        if (send && mounted) toast(context, 'الرسالة قصيرة جدًا');
        return;
      }
      if (mounted) setState(() => sending = true);
      final bytes = await f.readAsBytes();
      await Api.i.postBytes('/dm/${widget.peerUid}/voice', bytes, contentType: 'audio/mp4', extraHeaders: {'x-duration-ms': '$ms'});
      await _poll();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.code == 'dm_blocked' ? 'لا يمكنك مراسلة هذا المستخدم' : e.message);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر إرسال الرسالة الصوتية');
    } finally {
      try { await f.delete(); } catch (_) {}
      if (mounted) setState(() => sending = false);
    }
  }

  Widget _bubble(_Msg m) {
    final mine = m.sender == me;
    final vip=VipStyles.peek(m.sender);
    if (m.mediaUrl==null && vip!=null && vip.has('exclusive_bubble')) {
      return Align(alignment:mine?AlignmentDirectional.centerEnd:AlignmentDirectional.centerStart,
        child:Container(margin:const EdgeInsets.symmetric(vertical:3),
          constraints:BoxConstraints(maxWidth:MediaQuery.sizeOf(context).width*.75),
          child:VipBubble(vip,child:Text(m.body,style:plex(14,color:Colors.white,height:1.5)))));
    }
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(color: mine ? Y.mint : Y.card, borderRadius: BorderRadius.only(topLeft: const Radius.circular(18), topRight: const Radius.circular(18), bottomLeft: Radius.circular(mine ? 4 : 18), bottomRight: Radius.circular(mine ? 18 : 4))),
        child: m.kind == 'voice' && m.mediaUrl != null
            ? _VoiceBubble(url: m.mediaUrl!, durationMs: m.durationMs, mine: mine)
            : m.mediaUrl != null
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
          actions:[if(!recording)ConnectionMenu(widget.peerUid,onChange:(){if(mounted)setState(()=>_connectionsRevision++);})],
          title: VipName(widget.peerName.isEmpty ? 'محادثة' : widget.peerName,VipStyles.peek(widget.peerUid),kufi(18,color:Y.ink)),
        ),
        body: Column(children: [
          if(!recording)ConnectionList(key:ValueKey(_connectionsRevision),compact:true,peer:widget.peerUid),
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
              GestureDetector(
                onTap: _micTap,
                child: Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: Icon(recording ? Icons.stop_circle_rounded : Icons.mic_none_rounded, size: 28, color: recording ? Colors.redAccent : Y.sub)),
              ),
              if (recording) ...[
                Expanded(child: Text('جارٍ التسجيل… اضغط ■ للإرسال', style: plex(13, color: Colors.redAccent))),
                GestureDetector(onTap: () => _finishVoice(send: false), child: Text('إلغاء', style: plex(13, color: Y.muted))),
              ] else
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
