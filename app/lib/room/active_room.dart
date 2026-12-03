import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api.dart';
import '../core/models.dart';
import 'music.dart';
import 'voice.dart';

/// الغرفة المصغّرة: عند «احتفظ» تنتقل جلسة الصوت والموسيقى إلى هنا فتبقى تعمل أثناء تصفح التطبيق.
/// تستطلع حالة الغرفة كل 4 ثوانٍ لمزامنة الموسيقى ولاكتشاف إغلاق الغرفة.
class ActiveRoom extends ChangeNotifier {
  ActiveRoom._();
  static final ActiveRoom i = ActiveRoom._();

  String? roomId, title, password;
  VoiceSession? voice;
  RoomMusicPlayer? music;
  Timer? _timer;
  int _ticks = 0;

  bool get active => roomId != null;

  void adopt({required String id, required String roomTitle, String? pass, required VoiceSession v, required RoomMusicPlayer m}) {
    roomId = id;
    title = roomTitle;
    password = pass;
    voice = v;
    music = m;
    v.addListener(notifyListeners);
    _timer?.cancel();
    _ticks = 0;
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _tick());
    notifyListeners();
  }

  /// تسليم الجلسة لشاشة الغرفة عند العودة إليها (دون قطع الصوت).
  ({VoiceSession voice, RoomMusicPlayer music})? take(String id) {
    if (roomId != id || voice == null || music == null) return null;
    final r = (voice: voice!, music: music!);
    voice!.removeListener(notifyListeners);
    _timer?.cancel();
    roomId = title = password = null;
    voice = null;
    music = null;
    notifyListeners();
    return r;
  }

  Future<void> _tick() async {
    final id = roomId;
    if (id == null) return;
    try {
      // نبضة حضور كل ~16ث (كل 4 دورات) كي لا يعتبرني الخادم منقطعاً وأنا في الغرفة المصغّرة
      if (_ticks++ % 4 == 0) await Api.i.post('/rooms/$id/presence');
      final s = RoomState.fromJson(await Api.i.get('/rooms/$id') as Map);
      await music?.apply(s.music, s.receivedAt);
    } on ApiException catch (e) {
      if (e.status == 404 || e.status == 403) await leave();
    }
  }

  Future<void> leave() async {
    _timer?.cancel();
    final id = roomId;
    if (id != null) {
      // أفضل جهد: حرّر مقعدي على الخادم (وإلا ينظّفه الخادم بعد مهلة الحضور)
      unawaited(Api.i.post('/rooms/$id/leave').then<void>((_) {}, onError: (_) {}));
    }
    final v = voice, m = music;
    v?.removeListener(notifyListeners);
    roomId = title = password = null;
    voice = null;
    music = null;
    notifyListeners();
    await m?.dispose();
    await v?.disconnect();
    v?.dispose();
  }
}
