import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'gift_fade.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart' show compute;

import '../core/assets.dart';
import 'gift_audio.dart';

// ───────────────────────── محلّل SVGA 2.x (protobuf + zlib) ─────────────────────────

class SvgaDraw {
  final String key;
  final double alpha, lx, ly, lw, lh, a, b, c, d, tx, ty;
  SvgaDraw(this.key, this.alpha, this.lx, this.ly, this.lw, this.lh, this.a, this.b, this.c, this.d, this.tx, this.ty);
}

class _LimitedSvgaBytes implements Sink<List<int>> {
  final data = BytesBuilder(copy: false);
  int length = 0;
  @override
  void add(List<int> chunk) {
    length += chunk.length;
    if (length > 64 * 1024 * 1024) throw const FormatException('SVGA decompressed size limit');
    data.add(chunk);
  }
  @override
  void close() {}
}

class _Reader {
  final Uint8List b;
  int i = 0;
  _Reader(this.b);
  bool get more => i < b.length;

  int varint() {
    var r = 0, s = 0;
    while (true) {
      if (i >= b.length || s >= 35) throw const FormatException('Invalid SVGA varint');
      final x = b[i++];
      r |= (x & 0x7f) << s;
      s += 7;
      if (x < 0x80) return r;
    }
  }

  int tag() => varint();
  Uint8List bytes() {
    final l = varint();
    final v = Uint8List.sublistView(b, i, i + l);
    i += l;
    return v;
  }

  double f32() {
    final v = ByteData.sublistView(b, i, i + 4).getFloat32(0, Endian.little);
    i += 4;
    return v;
  }

  void skip(int wire) {
    switch (wire) {
      case 0: varint(); break;
      case 1: i += 8; break;
      case 2:
        final n = varint();
        i += n;
        break;
      case 5: i += 4; break;
      default: throw const FormatException('wire type غير مدعوم');
    }
  }
}

/// فيلم SVGA: صور PNG مضغوطة تُفك عند الحاجة فقط، وقائمة رسم لكل إطار.
class SvgaMovie {
  final double viewW, viewH;
  final int fps, frameCount;
  final Map<String, Uint8List> png;
  final List<List<SvgaDraw>> perFrame;
  final GiftTrack? track;
  SvgaMovie._(this.viewW, this.viewH, this.fps, this.frameCount, this.png, this.perFrame, this.track);

  Duration get duration => Duration(milliseconds: (frameCount * 1000 / fps).round());

  static final Map<String, Future<SvgaMovie>> _cache = {};

  /// يحمّل الملف من الرابط (قرص ثم شبكة) ويحلّله في isolate منفصل. الإطارات تُخزَّن في الذاكرة؛ الهدايا لا (كبيرة).
  static Future<SvgaMovie> loadUrl(String url, {bool keep = true}) {
    Future<SvgaMovie> run() async {
      final bytes = url.startsWith('assets/vip/') && !url.contains('..')
          ? Uint8List.sublistView(await rootBundle.load(url))
          : await RemoteAssets.bytes(url);
      return compute(parse, bytes);
    }

    if (!keep) return run();
    final existing = _cache.remove(url);
    if (existing != null) {
      _cache[url] = existing;
      return existing;
    }
    while (_cache.length >= 8) {
      _cache.remove(_cache.keys.first);
    }
    final f = run();
    _cache[url] = f;
    f.then<void>((_) {}, onError: (Object _) {
      if (identical(_cache[url], f)) _cache.remove(url);
    });
    return f;
  }

  static SvgaMovie parse(Uint8List fileBytes) {
    if (fileBytes.length > 30 * 1024 * 1024) throw const FormatException('SVGA compressed size limit');
    final output = _LimitedSvgaBytes();
    final decoder = ZLibCodec().decoder.startChunkedConversion(output);
    decoder.add(fileBytes);
    decoder.close();
    final raw = output.data.takeBytes();
    var vw = 0.0, vh = 0.0;
    var fps = 20, frames = 0;
    final png = <String, Uint8List>{};
    final sounds = <String, Uint8List>{};
    Uint8List? cue;
    var soundBytes = 0;
    final sprites = <_Sprite>[];
    var imagePixels = 0;

    final r = _Reader(raw);
    while (r.more) {
      final t = r.tag();
      final f = t >> 3, w = t & 7;
      if (f == 2 && w == 2) {
        final p = _Reader(r.bytes());
        while (p.more) {
          final pt = p.tag();
          switch (pt >> 3) {
            case 1: vw = p.f32(); break;
            case 2: vh = p.f32(); break;
            case 3: fps = p.varint(); break;
            case 4: frames = p.varint(); break;
            default: p.skip(pt & 7);
          }
        }
      } else if (f == 3 && w == 2) {
        final e = _Reader(r.bytes());
        String? key;
        Uint8List? val;
        while (e.more) {
          final et = e.tag();
          if ((et >> 3) == 1) {
            key = String.fromCharCodes(e.bytes());
          } else if ((et >> 3) == 2) {
            val = e.bytes();
          } else {
            e.skip(et & 7);
          }
        }
        if (key != null && val != null && val.length >= 4 &&
            soundBytes + val.length <= 4 * 1024 * 1024 && sounds.length < 16 &&
            ((val[0] == 255 && val[1] & 0xe6 == 0xe2) ||
             (val[0] == 73 && val[1] == 68 && val[2] == 51))) {
          sounds[key] = val;
          soundBytes += val.length;
        }
        if (key != null && val != null && val.length > 8 && val[1] == 0x50 && val[2] == 0x4E && val[3] == 0x47) {
          if (val.length < 24) throw const FormatException('Truncated SVGA PNG');
          final header = ByteData.sublistView(val);
          final width = header.getUint32(16), height = header.getUint32(20);
          imagePixels += width * height;
          if (width == 0 || height == 0 || width > 4096 || height > 4096 || imagePixels > 32000000) {
            throw const FormatException('SVGA image budget exceeded');
          }
          png[key] = val;
        }
      } else if (f == 4 && w == 2) {
        if (sprites.length >= 512) throw const FormatException('SVGA sprite limit');
        sprites.add(_parseSprite(r.bytes()));
      } else if (f == 5 && w == 2) {
        final data = r.bytes();
        if (data.length <= 1024) cue ??= data;
      } else {
        r.skip(w);
      }
    }
    if (!vw.isFinite || !vh.isFinite || vw <= 0 || vh <= 0 || vw > 4096 || vh > 4096 || frames <= 0 || frames > 1200 || fps <= 0 || fps > 120) throw const FormatException('SVGA غير صالح');

    final per = List.generate(frames, (_) => <SvgaDraw>[]);
    for (final s in sprites) {
      if (s.key == null || !png.containsKey(s.key)) continue;
      for (var i = 0; i < s.frames.length && i < frames; i++) {
        final fr = s.frames[i];
        if (fr.alpha > 0.001) per[i].add(SvgaDraw(s.key!, fr.alpha, fr.lx, fr.ly, fr.lw, fr.lh, fr.a, fr.b, fr.c, fr.d, fr.tx, fr.ty));
      }
    }
    return SvgaMovie._(vw, vh, fps, frames, png, per,
        cue == null ? null : _track(cue, sounds, frames));
  }

  static GiftTrack? _track(Uint8List data, Map<String, Uint8List> sounds, int frames) {
    try {
      final r = _Reader(data);
      String? key;
      int start = 0, end = frames - 1, offset = 0, length = 0;
      while (r.more) {
        final tag = r.tag();
        switch (tag) {
          case 10: key = String.fromCharCodes(r.bytes()); break;
          case 16: start = r.varint(); break;
          case 24: end = r.varint(); break;
          case 32: offset = r.varint(); break;
          case 40: length = r.varint(); break;
          default: r.skip(tag & 7);
        }
      }
      final mp3 = sounds[key];
      if (mp3 == null || start >= frames || end < start || offset > 3600000 || length > 3600000) return null;
      return GiftTrack(mp3, start, end.clamp(start, frames - 1), offset, length);
    } catch (_) {
      return null; // Optional audio must not prevent visual playback.
    }
  }

  static _Sprite _parseSprite(Uint8List data) {
    final s = _Sprite();
    final r = _Reader(data);
    while (r.more) {
      final t = r.tag();
      final f = t >> 3, w = t & 7;
      if (f == 1 && w == 2) {
        s.key = String.fromCharCodes(r.bytes());
      } else if (f == 2 && w == 2) {
        if (s.frames.length >= 1200) throw const FormatException('SVGA frame limit');
        s.frames.add(_parseFrame(r.bytes()));
      } else {
        r.skip(w);
      }
    }
    return s;
  }

  static _FrameData _parseFrame(Uint8List data) {
    final fd = _FrameData();
    final r = _Reader(data);
    while (r.more) {
      final t = r.tag();
      final f = t >> 3, w = t & 7;
      if (f == 1 && w == 5) {
        fd.alpha = r.f32();
      } else if (f == 2 && w == 2) {
        final l = _Reader(r.bytes());
        while (l.more) {
          final lt = l.tag();
          switch (lt >> 3) {
            case 1: fd.lx = l.f32(); break;
            case 2: fd.ly = l.f32(); break;
            case 3: fd.lw = l.f32(); break;
            case 4: fd.lh = l.f32(); break;
            default: l.skip(lt & 7);
          }
        }
      } else if (f == 3 && w == 2) {
        final m = _Reader(r.bytes());
        while (m.more) {
          final mt = m.tag();
          switch (mt >> 3) {
            case 1: fd.a = m.f32(); break;
            case 2: fd.b = m.f32(); break;
            case 3: fd.c = m.f32(); break;
            case 4: fd.d = m.f32(); break;
            case 5: fd.tx = m.f32(); break;
            case 6: fd.ty = m.f32(); break;
            default: m.skip(mt & 7);
          }
        }
      } else {
        r.skip(w);
      }
    }
    return fd;
  }
}

class _Sprite {
  String? key;
  final List<_FrameData> frames = [];
}

class _FrameData {
  double alpha = 0, lx = 0, ly = 0, lw = 0, lh = 0, a = 1, b = 0, c = 0, d = 1, tx = 0, ty = 0;
}

// ───────────────────────── العرض ─────────────────────────

/// تشغيل SVGA بحركته وشفافيته الأصلية: متكرر (إطارات) أو مرة واحدة (هدايا).
/// تُفك صور الإطارات القريبة فقط (نافذة صغيرة) فلا تتضخم الذاكرة.
class SvgaView extends StatefulWidget {
  final double edgeFade;
  /// رابط ملف SVGA على CDN.
  final String url;
  final bool _isAsset;
  final bool showLoadStatus;
  final Widget? placeholder;
  final bool playAudio;
  final bool loop;
  final BoxFit fit;
  final VoidCallback? onFinished;
  const SvgaView({super.key, this.edgeFade = 0, required this.url, this.placeholder, this.loop = true, this.fit = BoxFit.contain, this.onFinished, this.showLoadStatus = false, this.playAudio = false}) : _isAsset = false;
  const SvgaView.asset(this.url, {super.key, this.edgeFade = 0, this.loop = true, this.fit = BoxFit.contain, this.onFinished, this.playAudio = false}) : _isAsset = true, showLoadStatus = false, placeholder = null;

  @override
  State<SvgaView> createState() => _SvgaViewState();
}

class _SvgaViewState extends State<SvgaView> with TickerProviderStateMixin, WidgetsBindingObserver {
  GiftSound? _sound;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _stopSound();
  }

  void _stopSound() {
    final sound = _sound;
    _sound = null;
    if (sound != null) unawaited(sound.close());
  }
  AnimationController? _ctl;
  SvgaMovie? _movie;
  final Map<String, ui.Image> _images = {};
  final Set<String> _loading = {};
  Set<String> _needed = {};
  final Set<String> _failed = {};
  int _lastIndex = -1;
  int _generation = 0;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didUpdateWidget(SvgaView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.url != oldWidget.url || widget._isAsset != oldWidget._isAsset || widget.loop != oldWidget.loop || widget.playAudio != oldWidget.playAudio) {
      _release();
      _start();
    }
  }

  Future<void> _start() async {
    final generation = _generation;
    try {
      final m = widget._isAsset
          ? await compute(SvgaMovie.parse, Uint8List.sublistView(await rootBundle.load(widget.url)))
          : await SvgaMovie.loadUrl(widget.url, keep: widget.loop);
      if (generation != _generation) return;
      _movie = m;
      final c = AnimationController(vsync: this, duration: m.duration);
      _ctl = c;
      c.addListener(_onTick);
      _ensure(0);
      if (widget.playAudio && !widget.loop && m.track != null && m.png.isNotEmpty) {
        final sound = _sound = GiftSound(m.track!);
        try {
          await sound.prepare().timeout(const Duration(seconds: 2));
        } catch (_) {
          if (generation == _generation) _stopSound();
        }
      }
      // نبدأ بعد تجهيز أول إطارات لتفادي وميض البداية
      await Future<void>.delayed(const Duration(milliseconds: 60));
      if (generation != _generation) return;
      if (widget.loop) {
        c.repeat();
      } else {
        c.addStatusListener((s) {
          if (s == AnimationStatus.completed) {
            _stopSound();
            widget.onFinished?.call();
          }
        });
        if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          _sound?.tick(0, m.fps);
        } else {
          _stopSound();
        }
        c.forward(from: 0);
      }
      setState(() {});
    } catch (_) {
      // ملف تالف أو نقص ذاكرة: لا نُسقط الشاشة
      if (generation != _generation) return;
      if (widget.showLoadStatus) setState(() => _loadFailed = true);
      widget.onFinished?.call();
    }
  }

  int get _index {
    final m = _movie!;
    return (_ctl!.value * m.frameCount).floor().clamp(0, m.frameCount - 1);
  }

  void _onTick() {
    final i = _index;
    if (i != _lastIndex) {
      _lastIndex = i;
      _sound?.tick(i, _movie!.fps);
      _ensure(i);
    }
  }

  /// يفك صور الإطارات i..i+10 ويحرّر ما خرج من النافذة.
  void _ensure(int i) {
    final m = _movie!;
    final need = <String>{};
    for (var k = i - 1; k <= i + 10; k++) {
      final idx = widget.loop ? (k % m.frameCount + m.frameCount) % m.frameCount : k;
      if (idx < 0 || idx >= m.frameCount) continue;
      for (final d in m.perFrame[idx]) {
        need.add(d.key);
      }
    }
    _needed = need;
    final stale = _images.keys.where((k) => !need.contains(k)).toList();
    for (final k in stale) {
      _images.remove(k)?.dispose();
    }
    _loadNeeded();
  }

  void _loadNeeded() {
    for (final key in _needed) {
      if (_loading.length >= 3) break;
      if (_images.containsKey(key) || _loading.contains(key) || _failed.contains(key)) continue;
      final bytes = _movie!.png[key];
      if (bytes == null) continue;
      _loading.add(key);
      _decode(key, bytes, _generation);
    }
  }

  Future<void> _decode(String key, Uint8List bytes, int generation) async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (generation != _generation || !_needed.contains(key)) {
        frame.image.dispose();
        return;
      }
      _images[key] = frame.image;
    } catch (_) {
      if (generation == _generation) _failed.add(key);
    } finally {
      codec?.dispose();
      if (generation == _generation) {
        _loading.remove(key);
        _loadNeeded();
      }
    }
  }

  void _release() {
    _stopSound();
    _generation++;
    _loadFailed = false;
    _ctl?.dispose();
    _ctl = null;
    _movie = null;
    _lastIndex = -1;
    _needed = {};
    _loading.clear();
    _failed.clear();
    for (final im in _images.values) {
      im.dispose();
    }
    _images.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctl, m = _movie;
    if (c == null || m == null) {
      if (widget.placeholder != null) return widget.placeholder!;
      if (!widget.showLoadStatus) return const SizedBox.shrink();
      if (_loadFailed) {
        return Center(child: IconButton(
          tooltip: 'إعادة المحاولة',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () {
            setState(_release);
            _start();
          },
        ));
      }
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _SvgaPainter(c, m, _images, widget.fit, widget.edgeFade),
      ),
    );
  }
}

class _SvgaPainter extends CustomPainter {
  final AnimationController ctl;
  final SvgaMovie movie;
  final Map<String, ui.Image> images;
  final BoxFit fit;
  final double edgeFade;
  _SvgaPainter(this.ctl, this.movie, this.images, this.fit, this.edgeFade) : super(repaint: ctl);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final i = (ctl.value * movie.frameCount).floor().clamp(0, movie.frameCount - 1);
    final sx = size.width / movie.viewW, sy = size.height / movie.viewH;
    final s = fit == BoxFit.cover ? (sx > sy ? sx : sy) : (sx < sy ? sx : sy);
    canvas.save();
    canvas.translate((size.width - movie.viewW * s) / 2, (size.height - movie.viewH * s) / 2);
    canvas.scale(s);
    final bounds = Rect.fromLTWH(0, 0, movie.viewW, movie.viewH);
    if (edgeFade > 0) {
      canvas.clipRect(bounds);
      canvas.saveLayer(bounds, Paint());
    }
    for (final d in movie.perFrame[i]) {
      final img = images[d.key];
      if (img == null) continue; // لم يُفك بعد: نتخطى بدل الوميض
      canvas.save();
      canvas.transform(Float64List.fromList([d.a, d.b, 0, 0, d.c, d.d, 0, 0, 0, 0, 1, 0, d.tx, d.ty, 0, 1]));
      final paint = Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromARGB((d.alpha.clamp(0.0, 1.0) * 255).round(), 255, 255, 255);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(d.lx, d.ly, d.lw, d.lh),
        paint,
      );
      canvas.restore();
    }
    if (edgeFade > 0) {
      paintGiftFade(canvas, bounds, edgeFade);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SvgaPainter old) => old.movie != movie || old.fit != fit || old.edgeFade != edgeFade;
}
