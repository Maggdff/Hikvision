import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

class GiftTrack {
  final Uint8List bytes;
  final int first, last, offsetMs, lengthMs;
  const GiftTrack(
      this.bytes, this.first, this.last, this.offsetMs, this.lengthMs);
}

abstract interface class GiftOutput {
  Future<void> load(String path, Duration offset);
  Future<void> play();
  Future<void> dispose();
}

class _LocalOutput implements GiftOutput {
  // LiveKit owns the room audio session.
  final _player = AudioPlayer(handleAudioSessionActivation: false);

  @override
  Future<void> load(String path, Duration offset) async {
    await _player.setFilePath(path, initialPosition: offset);
    await _player.setVolume(0.65);
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> dispose() => _player.dispose();
}

class GiftSound {
  final GiftTrack track;
  GiftOutput? _output;
  Directory? _dir;
  bool _closed = false;
  bool _started = false;
  bool _ready = false;
  Future<void>? _closing;

  GiftSound(this.track, {GiftOutput? output}) : _output = output;

  Future<void> prepare() async {
    if (_closed) return;
    final dir = await Directory.systemTemp.createTemp('voiceup-gift-');
    try {
      if (_closed) return;
      final file = File('${dir.path}/track.mp3');
      await file.writeAsBytes(track.bytes);
      if (_closed) return;
      _dir = dir;
      final out = _output ??= _LocalOutput();
      await out.load(file.path, Duration(milliseconds: track.offsetMs));
      _ready = !_closed;
    } finally {
      if (_dir == null && await dir.exists()) await dir.delete(recursive: true);
    }
  }

  void tick(int frame, int fps) {
    if (!_ready || _closed || frame < track.first) return;
    if (frame > track.last ||
        (track.lengthMs > 0 &&
            (frame - track.first) * 1000 >= track.lengthMs * fps)) {
      unawaited(close());
    } else if (!_started) {
      _started = true;
      unawaited(_play());
    }
  }

  Future<void> _play() async {
    try {
      await _output!.play();
    } catch (_) {
      await close();
    }
  }

  Future<void> close() => _closing ??= _dispose();

  Future<void> _dispose() async {
    _closed = true;
    try {
      await _output?.dispose();
    } catch (_) {
      // A failed platform player must not interrupt gift playback.
    }
    try {
      await _dir?.delete(recursive: true);
    } on FileSystemException {
      // The system may already have evicted the temporary file.
    }
  }
}
