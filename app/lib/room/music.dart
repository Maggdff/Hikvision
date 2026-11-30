import 'package:just_audio/just_audio.dart';

import '../core/models.dart';

/// تشغيل موسيقى الغرفة متزامناً: الخادم يحدّد المقطع والموضع على ساعته،
/// وكل جهاز يشغّل نفس الملف محلياً ويصحّح انحرافه إن تجاوز 1.5 ثانية.
class RoomMusicPlayer {
  final AudioPlayer _p = AudioPlayer();
  String? _track;
  bool muted = false;

  Future<void> apply(RoomMusic? m, DateTime receivedAt) async {
    try {
      final url = m?.url;
      if (m == null || url == null) {
        if (_track != null) {
          _track = null;
          await _p.stop();
        }
        return;
      }
      final elapsed = DateTime.now().difference(receivedAt).inMilliseconds;
      final target = Duration(milliseconds: m.positionMs + (m.playing ? elapsed : 0));
      if (_track != m.trackId) {
        _track = m.trackId;
        await _p.setUrl(url);
        await _p.seek(target);
      } else if ((_p.position - target).inMilliseconds.abs() > 1500) {
        await _p.seek(target);
      }
      await _p.setVolume(muted ? 0 : 1);
      if (m.playing) {
        if (!_p.playing) _p.play();
      } else if (_p.playing) {
        await _p.pause();
      }
    } catch (_) {
      // مقطع تعذّر تحميله: نعيد المحاولة في الدورة التالية
      _track = null;
    }
  }

  Future<void> setMuted(bool v) async {
    muted = v;
    try {
      await _p.setVolume(v ? 0 : 1);
    } catch (_) {}
  }

  Future<void> dispose() async {
    try {
      await _p.stop();
      await _p.dispose();
    } catch (_) {}
  }
}
