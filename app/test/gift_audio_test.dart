import 'dart:io';
import 'dart:typed_data';
import 'package:app/ui/gift_audio.dart';
import 'package:app/ui/svga.dart';
import 'package:flutter_test/flutter_test.dart';

class _Output implements GiftOutput {
  late File file;
  late Duration offset;
  int starts = 0, closes = 0;
  @override
  Future<void> load(String path, Duration initial) async {
    file = File(path);
    offset = initial;
  }

  @override
  Future<void> play() async {
    starts++;
  }

  @override
  Future<void> dispose() async {
    closes++;
  }
}

void main() {
  test('cue starts once, respects offset and stops at duration', () async {
    final out = _Output();
    final sound =
        GiftSound(GiftTrack(Uint8List(4), 3, 20, 50, 100), output: out);
    await sound.prepare();
    expect(out.offset.inMilliseconds, 50);
    sound.tick(2, 20);
    expect(out.starts, 0);
    sound.tick(3, 20);
    sound.tick(4, 20);
    expect(out.starts, 1);
    sound.tick(5, 20);
    expect(out.closes, 1);
    await sound.close();
    expect(out.file.existsSync(), isFalse);
  });

  test('closing before the cue cancels playback', () async {
    final out = _Output();
    final sound = GiftSound(GiftTrack(Uint8List(4), 1, 3, 0, 0), output: out);
    await sound.prepare();
    await sound.close();
    sound.tick(1, 24);
    await sound.close();
    expect(out.starts, 0);
    expect(out.closes, 1);
  });

  // A one-frame protobuf movie with an audio cue before the media map.
  test('resolves embedded audio by key and ignores unrelated bytes', () {
    SvgaMovie parse(int first) =>
        SvgaMovie.parse(Uint8List.fromList(zlib.encode([
          18,
          14,
          13,
          0,
          0,
          128,
          63,
          21,
          0,
          0,
          128,
          63,
          24,
          24,
          32,
          1,
          42,
          3,
          10,
          1,
          97,
          26,
          9,
          10,
          1,
          97,
          18,
          4,
          first,
          251,
          144,
          68,
        ])));
    expect(parse(255).track!.bytes, [255, 251, 144, 68]);
    expect(parse(1).track, isNull);
  });

  final source = Platform.environment['VOICEUP_GIFT_DIR'];
  test('Every Life visual timeline and exact soundtrack decode', () async {
    final movie = SvgaMovie.parse(
        File('$source/Every-Life-Mobile.svga').readAsBytesSync());
    expect(movie.perFrame.where((f) => f.length == 1).length, 384);
    expect(movie.duration.inSeconds, 16);
    final out = _Output();
    final sound = GiftSound(movie.track!, output: out);
    await sound.prepare();
    try {
      expect(out.file.readAsBytesSync(),
          File('$source/song.mp3').readAsBytesSync());
      final pcm = await Process.run(
          'ffmpeg',
          [
            '-v',
            'error',
            '-i',
            out.file.path,
            '-ac',
            '1',
            '-ar',
            '16000',
            '-f',
            's16le',
            '-'
          ],
          stdoutEncoding: null);
      expect(pcm.exitCode, 0);
      final bytes = pcm.stdout as List<int>;
      expect(bytes.length / 32000, closeTo(16, 0.1));
      expect(bytes.any((b) => b != 0), isTrue);
      for (var i = 0; i < 384; i++) {
        sound.tick(i, movie.fps);
      }
      expect(out.starts, 1);
      expect(out.closes, 0);
    } finally {
      await sound.close();
    }
    expect(out.closes, 1);
  }, skip: source == null);
}
