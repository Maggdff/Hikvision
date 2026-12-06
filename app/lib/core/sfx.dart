import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مؤثرات صوتية قصيرة (assets/sfx). تُكتم من الإعدادات، وأي فشل يُتجاهل بصمت.
class Sfx {
  static bool enabled = true;
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      enabled = (await SharedPreferences.getInstance()).getBool('sfx') ?? true;
    } catch (_) {}
  }

  static Future<void> setEnabled(bool v) async {
    enabled = v;
    try {
      await (await SharedPreferences.getInstance()).setBool('sfx', v);
    } catch (_) {}
  }

  /// الأسماء: gift، enter، notify، tap.
  static void play(String name) {
    if (!enabled) return;
    unawaited(_run(name));
  }

  static Future<void> _run(String name) async {
    final p = AudioPlayer();
    try {
      await p.setAsset('assets/sfx/$name.wav');
      await p.setVolume(.8);
      await p.play();
    } catch (_) {
    } finally {
      await p.dispose();
    }
  }
}
