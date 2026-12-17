import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// تنزيل أصول (SVGA/صور) من CDN مع تخزين دائم على القرص (مجلد الكاش للتطبيق).
/// اسم الملف مشتق من الرابط كاملاً؛ والخادم يضيف ?v=<وقت التعديل> فيتجدد الكاش تلقائياً عند تعديل المشرف.
class RemoteAssets {
  static final Map<String, Future<Uint8List>> _inflight = {};
  static const _maxBytes = 30 * 1024 * 1024;

  static Future<Uint8List> bytes(String url) {
    return _inflight.putIfAbsent(url, () => _fetch(url).whenComplete(() {
      _inflight.remove(url);
    }));
  }

  static Directory? _dir;

  /// مجلد دائم خاص بالتطبيق (لا يمسحه النظام عند امتلاء الذاكرة كما يفعل مع المؤقت).
  static Future<Directory> _cacheDir() async {
    var d = _dir;
    if (d != null) return d;
    Directory base;
    try {
      base = await getApplicationSupportDirectory();
    } catch (_) {
      base = Directory.systemTemp;
    }
    d = Directory('${base.path}/voiceup_assets');
    if (!d.existsSync()) d.createSync(recursive: true);
    return _dir = d;
  }

  /// تنزيل مسبق في الخلفية (بتزامن 2) للروابط غير المخزّنة بعد؛ الأخطاء تُتجاهل.
  static Future<void> prefetch(Iterable<String> urls) async {
    final queue = urls.toSet().toList();
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final u = queue.removeLast();
        try {
          await bytes(u);
        } catch (_) {}
      }
    }

    await Future.wait([worker(), worker()]);
  }

  /// حذف الملفات القديمة التي لم تعد روابطها في الكتالوج (بعد تعديل ?v).
  static Future<void> keepOnly(Iterable<String> urls) async {
    try {
      final keep = urls.map(_name).toSet();
      final dir = await _cacheDir();
      for (final url in _inflight.keys) {
        final name = _name(url);
        keep.addAll([name, '$name.part']);
      }
      for (final e in dir.listSync()) {
        if (e is File && !keep.contains(e.uri.pathSegments.last)) e.deleteSync();
      }
    } catch (_) {}
  }

  static String _name(String s) {
    var h = 0xcbf29ce484222325;
    for (final c in s.codeUnits) {
      h = (h ^ c) * 0x100000001b3;
    }
    return '${h.toUnsigned(64).toRadixString(16)}_${s.length}';
  }

  static Future<Uint8List> _fetch(String url) async {
    final dir = await _cacheDir();
    final file = File('${dir.path}/${_name(url)}');
    if (file.existsSync()) {
      final length = file.lengthSync();
      if (length > 0 && length <= _maxBytes) return file.readAsBytes();
      await file.delete();
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 20));
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        throw HttpException('status ${res.statusCode}', uri: Uri.parse(url));
      }
      final out = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(const Duration(seconds: 60))) {
        out.add(chunk);
        if (out.length > _maxBytes) throw const HttpException('asset too large');
      }
      final data = out.takeBytes();
      final tmp = File('${file.path}.part');
      await tmp.writeAsBytes(data, flush: true);
      await tmp.rename(file.path);
      return data;
    } finally {
      client.close(force: true);
    }
  }
}
