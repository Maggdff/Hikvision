import 'dart:async';
import 'android_audio.dart';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

/// غلاف رفيع حول LiveKit. لا يغيّر إعدادات الاتصال: الرابط والرمز يأتيان من الخادم.
class VoiceSession extends ChangeNotifier {
  static final _sessions = <VoiceSession>{};
  static bool get inRoom => _sessions.isNotEmpty;
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _roomEvents;
  final _chatClears = StreamController<List<int>>.broadcast();
  Stream<List<int>> get chatClears => _chatClears.stream;
  bool connected = false;
  String? error;

  Future<void> connect(String url, String token,
      {required bool canPublish}) async {
    try {
      final room = lk.Room();
      _room = room;
      _sessions.add(this);
      room.addListener(notifyListeners);
      _roomEvents = room.createListener()
        ..on<lk.DataReceivedEvent>((event) {
          if (event.participant == null && event.topic == 'room-chat-cleared' &&
              !_chatClears.isClosed) {
            _chatClears.add(event.data);
          }
        });
      await configureVoiceAudio(privateCall: false);
      if (_room != room) return;
      await room.connect(url, token);
      if (_room != room) return;
      connected = true;
      if (canPublish) await setMic(true);
    } catch (e) {
      if (_room == null) return;
      _sessions.remove(this);
      error = 'تعذّر الاتصال بالصوت';
    }
    if (_room != null) notifyListeners();
  }

  bool get micOn => _room?.localParticipant?.isMicrophoneEnabled() ?? false;

  Future<void> setMic(bool on) async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(on);
    } catch (_) {
      error = 'تعذّر تشغيل الميكروفون';
    }
    if (_room != null) notifyListeners();
  }

  /// معرّف المتحدثين الآن (identity = uid من رمز الخادم).
  Set<String> get speaking {
    final r = _room;
    if (r == null) return {};
    final s = <String>{};
    for (final p in r.remoteParticipants.values) {
      if (p.isSpeaking) s.add(p.identity);
    }
    final me = r.localParticipant;
    if (me != null && me.isSpeaking) s.add(me.identity);
    return s;
  }

  /// معرّفات من ميكروفونهم مكتوم.
  Set<String> get muted {
    final r = _room;
    if (r == null) return {};
    final s = <String>{};
    for (final p in r.remoteParticipants.values) {
      if (p.isMuted) s.add(p.identity);
    }
    return s;
  }

  Future<void> disconnect() async {
    final r = _room;
    final events = _roomEvents;
    _roomEvents = null;
    _sessions.remove(this);
    r?.removeListener(notifyListeners);
    _room = null;
    connected = false;
    await events?.dispose();
    try {
      await r?.disconnect();
    } catch (_) {}
    try {
      await r?.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(_chatClears.close());
    super.dispose();
  }
}
