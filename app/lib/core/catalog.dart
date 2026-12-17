import 'package:flutter/foundation.dart';

import 'api.dart';
import 'assets.dart';
import 'vip_styles.dart';

/// كتالوج الهدايا والإطارات بروابط الأصول (من الخادم → CDN). يُحدَّث عند بدء التطبيق وعند ظهور معرّف جديد.
class Catalog {
  static final ValueNotifier<int> rev = ValueNotifier(0);
  static final Map<String, String?> _giftEffect = {};
  static final Map<String, String?> _giftIcon = {};
  static final Map<String, String?> _frame = {};
  static final Map<String, String?> _themeImage = {};
  static final Map<String, String> _themeName = {};
  static final Map<String, String> _trackUrl = {};
  static final Map<String, String> _trackTitle = {};
  static bool _loading = false;

  static Future<void> load() async {
    if (_loading) return;
    _loading = true;
    try {
      final r = await Api.i.get('/catalog') as Map;
      _giftEffect.clear();
      _giftIcon.clear();
      _frame.clear();
      _themeImage.clear();
      _themeName.clear();
      _trackUrl.clear();
      _trackTitle.clear();
      for (final g in (r['gifts'] as List).cast<Map>()) {
        _giftEffect[g['id'] as String] = g['effectUrl'] as String?;
        _giftIcon[g['id'] as String] = g['iconUrl'] as String?;
      }
      for (final f in (r['frames'] as List).cast<Map>()) {
        _frame[f['id'] as String] = f['assetUrl'] as String?;
      }
      for (final t in ((r['themes'] ?? []) as List).cast<Map>()) {
        _themeImage[t['id'] as String] = t['imageUrl'] as String?;
        _themeName[t['id'] as String] = (t['nameAr'] ?? '') as String;
      }
      for (final t in ((r['tracks'] ?? []) as List).cast<Map>()) {
        final u = t['url'] as String?;
        if (u == null) continue;
        _trackUrl[t['id'] as String] = u;
        final artist = t['artist'] as String?;
        _trackTitle[t['id'] as String] = artist == null || artist.isEmpty ? '${t['title']}' : '${t['title']} - $artist';
      }
      rev.value++;
      final all = <String>[
        ..._giftEffect.values.whereType<String>(),
        ..._giftIcon.values.whereType<String>(),
        ..._frame.values.whereType<String>(),
        ..._themeImage.values.whereType<String>(),
      ];
      // نظّف القديم ثم نزّل الجديد في الخلفية؛ التنزيل لأول مرة أو عند تغيّر ?v فقط
      final vipFrames = [for (var level = 1; level <= 12; level++) vipFrameUrlForLevel({'framePreset': level})].whereType<String>();
      // Retain rides already seen on this device. Only fetch a ride when shown.
      final vipRides = [
        for (var level = 1; level <= 12; level++) vipCarUrl({'carPreset': level}),
      ].whereType<String>();
      RemoteAssets.keepOnly([...all, ...vipFrames, ...vipRides]).then((_) => RemoteAssets.prefetch(all));
    } catch (_) {
      // بدون كتالوج نعرض الرسوم الافتراضية؛ لا نُسقط الشاشة
    } finally {
      _loading = false;
    }
  }

  static String? effectUrl(String giftId) => _giftEffect[giftId];
  static String? iconUrl(String giftId) => _giftIcon[giftId];
  static String? frameUrl(String frameId) => _frame[frameId];
  static String? themeImage(String id) => _themeImage[id];
  static Map<String, String> get themes => _themeName;
  static Map<String, String> get tracks => _trackTitle;
  static String? trackUrl(String id) => _trackUrl[id];

  /// هدية/إطار غير معروف محلياً (أضافه المشرف للتو): حدّث الكتالوج.
  static Future<void> refreshIfMissing({String? giftId, String? frameId}) async {
    final missing = (giftId != null && !_giftEffect.containsKey(giftId)) ||
        (frameId != null && !_frame.containsKey(frameId));
    if (missing) await load();
  }
}
