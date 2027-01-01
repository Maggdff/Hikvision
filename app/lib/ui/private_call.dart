import 'dart:async';
import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import '../room/voice.dart';
import '../room/android_audio.dart';
import 'widgets.dart';

/// One foreground audio call. Joining starts with the local microphone off.
class PrivateCall extends StatefulWidget {
  final String id, peer;
  final bool accepted;
  const PrivateCall(
      {super.key,
      required this.id,
      required this.peer,
      required this.accepted});
  @override
  State<PrivateCall> createState() => _PrivateCallState();
}

class _PrivateCallState extends State<PrivateCall> with WidgetsBindingObserver {
  String get path => '/me/connections/${widget.id}';
  late bool accepted = widget.accepted;
  lk.Room? room;
  bool closing = false,
      joining = false,
      joined = false,
      checking = false,
      micBusy = false;
  String? issue;
  Timer? timer;
  DateTime lastOk = DateTime.now();
  final elapsed = Stopwatch();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Profiles.get(widget.peer).then((_) {
      if (mounted) setState(() {});
    });
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (closing) return;
      if (DateTime.now().difference(lastOk).inSeconds > 30) {
        _finish('انقطع الاتصال');
        return;
      }
      if (DateTime.now().difference(lastOk).inSeconds >= (accepted ? 6 : 2)) {
        _check();
      }
      if (joined && mounted) setState(() {});
    });
    if (accepted) {
      _connect();
    } else {
      _check();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _finish();
    }
  }

  Future<void> _check() async {
    if (closing || checking) return;
    checking = true;
    try {
      final state = await Api.i.post('$path/heartbeat') as Map;
      if (!mounted || closing) return;
      lastOk = DateTime.now();
      if (state['status'] == 'active' && !accepted) {
        setState(() => accepted = true);
        _connect();
      }
    } on ApiException catch (e) {
      if (e.status != 0 && e.status < 500) {
        _finish(accepted ? 'انتهت المكالمة' : 'انتهت الدعوة');
      }
    } finally {
      checking = false;
    }
  }

  void _changed() {
    if (!mounted || closing) return;
    if (joined && room?.connectionState == lk.ConnectionState.disconnected) {
      _finish('انقطع الصوت');
      return;
    }
    if (room?.remoteParticipants.isNotEmpty == true && !elapsed.isRunning) {
      elapsed.start();
    }
    setState(() {});
  }

  Future<void> _connect() async {
    if (joining || closing || joined) return;
    joining = true;
    try {
      if (VoiceSession.inRoom) throw StateError('busy');
      final entry = await Api.i.post('$path/join') as Map;
      if (!mounted || closing) return;
      await configureVoiceAudio(privateCall: true);
      if (!mounted || closing || VoiceSession.inRoom) return;
      final r = lk.Room();
      room = r;
      r.addListener(_changed);
      await r
          .connect(entry['url'] as String, entry['token'] as String)
          .timeout(const Duration(seconds: 18));
      if (closing || !mounted) return;
      joined = true;
      _changed();
    } catch (_) {
      _finish('تعذّر فتح الصوت، حاول الاتصال مجددًا');
    } finally {
      joining = false;
    }
  }

  Future<void> _mic() async {
    final local = room?.localParticipant;
    if (local == null || micBusy || closing) return;
    setState(() {
      micBusy = true;
      issue = null;
    });
    try {
      await local.setMicrophoneEnabled(!local.isMicrophoneEnabled());
    } catch (_) {
      if (mounted && !closing) {
        setState(() => issue = 'تعذّر تشغيل الميكروفون. تحقّق من إذن الصوت.');
      }
    } finally {
      if (mounted && !closing) setState(() => micBusy = false);
    }
  }

  Future<void> _disconnect(lk.Room r) async {
    try {
      await r.disconnect();
    } catch (_) {}
    try {
      await r.dispose();
    } catch (_) {}
  }

  Future<void> _releaseServer() async {
    try {
      await Api.i.delete(path);
    } catch (_) {}
  }

  void _stop() {
    if (closing) return;
    closing = true;
    timer?.cancel();
    elapsed.stop();
    final r = room;
    room = null;
    if (r != null) {
      r.removeListener(_changed);
      unawaited(_disconnect(r));
    }
    unawaited(_releaseServer());
  }

  void _finish([String? message]) {
    if (!mounted || closing) return;
    _stop();
    if (message != null) toast(context, message);
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    if (route.isCurrent) {
      Navigator.pop(context);
    } else {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = Profiles.peek(widget.peer)?.name ?? 'صديق';
    final mic = room?.localParticipant?.isMicrophoneEnabled() ?? false;
    final secs = elapsed.elapsed.inSeconds;
    final label = !accepted
        ? 'بانتظار الرد…'
        : !joined
            ? 'جارٍ الاتصال…'
            : !elapsed.isRunning
                ? 'بانتظار انضمام الطرف الآخر…'
                : '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';
    final speaking =
        room?.remoteParticipants.values.any((p) => p.isSpeaking) ?? false;
    return Scaffold(
        body: DecoratedBox(
            decoration: const BoxDecoration(
                gradient: RadialGradient(
                    center: Alignment(0, -.27),
                    radius: 1.1,
                    colors: [
                  Color(0xff21495a),
                  Color(0xff10162c),
                  Color(0xff090e17)
                ])),
            child: SafeArea(
                child: Center(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          Text('مكالمة صوتية خاصة',
                              style: kufi(16, color: Colors.white70)),
                          const SizedBox(height: 44),
                          AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              padding: EdgeInsets.all(speaking ? 16 : 10),
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: speaking ? Y.mint : Colors.white24,
                                      width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                        color: Y.mint.withValues(
                                            alpha: speaking ? .43 : .09),
                                        blurRadius: 42,
                                        spreadRadius: 12)
                                  ]),
                              child: Avatar(
                                  name: name, key2: widget.peer, size: 110)),
                          const SizedBox(height: 20),
                          Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: kufi(24)),
                          Text(label, style: plex(17, color: Y.mint)),
                          const SizedBox(height: 26),
                          if (joined)
                            Text(mic ? 'الميكروفون يعمل' : 'الميكروفون مكتوم',
                                style: plex(14)),
                          if (issue != null)
                            Text(issue!, style: plex(13, color: Colors.amber)),
                          const SizedBox(height: 24),
                          Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (joined) ...[
                                  IconButton.filled(
                                      tooltip: mic ? 'كتم' : 'تشغيل الميكروفون',
                                      onPressed: micBusy ? null : _mic,
                                      iconSize: 29,
                                      padding: const EdgeInsets.all(17),
                                      icon: Icon(mic
                                          ? Icons.mic_rounded
                                          : Icons.mic_off_rounded)),
                                  const SizedBox(width: 26)
                                ],
                                IconButton.filled(
                                    style: IconButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xffea4856)),
                                    tooltip: 'إنهاء المكالمة',
                                    onPressed: () => _finish(),
                                    padding: const EdgeInsets.all(17),
                                    icon: const Icon(Icons.call_end_rounded,
                                        color: Colors.white, size: 29))
                              ]),
                          const SizedBox(height: 32),
                          Text(
                              'تنتهي المكالمة عند مغادرة الشاشة أو إرسال التطبيق للخلفية.',
                              textAlign: TextAlign.center,
                              style: plex(12, color: Colors.white70))
                        ]))))));
  }
}
