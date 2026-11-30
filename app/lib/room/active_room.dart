import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api.dart';
import '../core/catalog.dart';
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

  bool get active => roomId != null;

  void adopt({required String id, required String roomTitle, String? pass, required VoiceSession v, required RoomMusicPlayer m}) {
    roomId = id;
    title = roomTitle;
    password = pass;
    voice = v;
    music = m;
    v.addListener(notifyListeners);
    _timer?.cancel();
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
      final s = RoomState.fromJson(await Api.i.get('/rooms/$id') as Map);
      final t = s.music?.trackId;
      if (t != null && Catalog.trackUrl(t) == null) await Catalog.load();
      await music?.apply(s.music, t == null ? null : Catalog.trackUrl(t), s.receivedAt);
    } on ApiException catch (e) {
      if (e.status == 404 || e.status == 403) await leave();
    }
  }

  Future<void> leave() async {
    _timer?.cancel();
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
