import 'package:flutter/material.dart';

import 'api.dart';
const voiceUpMedia = 'https://raw.githubusercontent.com/Maggdff/voiceup-assets/main';

const vipFlowRideMedia =
    'https://raw.githubusercontent.com/Maggdff/voiceup-assets/95042ce8b821073094cdbc0374572edf7ef5ca5a/rides/flow-v1';
const vipRoyalFrame =
    'https://raw.githubusercontent.com/Maggdff/voiceup-assets/0317e9fe1e94df7b6867ee53a88b5143480bc2c3/frames/Royal-Lion-Regalia.svga';

String vipRemoteRideUrl(String url) {
  for (final ride in vipFlowRides.values) {
    if (url == 'assets/vip/${ride.asset}_ride.webp') {
      return '$vipFlowRideMedia/${ride.asset}.webp';
    }
  }
  return url;
}

const vipFlowRides = {
  9: (asset: 'dragon', seconds: 4),
  10: (asset: 'pegasus', seconds: 4),
  11: (asset: 'panther', seconds: 4),
  12: (asset: 'eclipse', seconds: 8),
};

Duration? vipRideDuration(String url) {
  for (final ride in vipFlowRides.values) {
    if (vipRemoteRideUrl(url) == '$vipFlowRideMedia/${ride.asset}.webp') {
      return Duration(seconds: ride.seconds);
    }
  }
  return null;
}

String? vipCarUrl(Map? data, {bool thumbnail = false}) {
  final custom = data?['carUrl'] as String?;
  if (custom != null) return vipRemoteRideUrl(custom);
  final preset = data?['carPreset'];
  if (preset is! int || preset < 1 || preset > 12) return null;
  final ride = vipFlowRides[preset];
  if (ride != null) {
    return thumbnail ? 'assets/vip/${ride.asset}.webp' : '$vipFlowRideMedia/${ride.asset}.webp';
  }
  final id = preset.toString().padLeft(2, '0');
  final extension = thumbnail ? 'webp' : 'svga';
  return '$voiceUpMedia/rides/vip$id.$extension';
}

String? vipFrameUrlForLevel(Map? level) {
  final custom = level?['frameUrl'] as String?;
  if (custom != null) return custom == 'assets/vip/regalia.svga' ? vipRoyalFrame : custom;
  final preset = level?['framePreset'];
  if (preset is! int || preset < 1 || preset > 12) return null;
  if (preset == 12) return vipRoyalFrame;
  return '$voiceUpMedia/frames/vip${preset.toString().padLeft(2, '0')}.svga';
}

/// نمط عرض مستخدم VIP الفعّال: المستوى والامتيازات ولون الاسم.
class VipStyle {
  final int level;
  final Set<String> perks;
  final Color? _chosenColor;
  final Map<String, String> media;
  final DateTime? expiresAt;
  Color? get nameColor => has('colored_name') || has('colored_nick') ? _chosenColor ?? const Color(0xffffb843) : null;
  Color? get idColor => has('color_id') ? _chosenColor ?? const Color(0xffda922c) : null;
  String? skin(String key) => has(key) ? media[key] : null;
  final String? entryMode; // null | mystery | invisible
  final String? frameUrl; // إطار SVGA تلقائي للمستوى
  const VipStyle(this.level, this.perks, this._chosenColor, [this.entryMode, this.frameUrl, this.media = const {}, this.expiresAt]);
  bool has(String k) => perks.contains(k);

  static Color? _hex(Object? v) {
    if (v is! String || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v)) return null;
    return Color(0xFF000000 | int.parse(v.substring(1), radix: 16));
  }

  factory VipStyle.fromJson(Map j) => VipStyle(
        (j['level'] as num).toInt(),
        ((j['perks'] ?? const []) as List).whereType<String>().toSet(),
        _hex(j['nameColor']),
        j['entryMode'] as String?,
        (j['perks'] as List?)?.contains('premium_profile') == true ? vipFrameUrlForLevel(j) : null,
        {for (final e in (j['media'] as Map? ?? {}).entries)
          if (e.value is String && e.value.startsWith('https://')) e.key as String:e.value as String},
        DateTime.tryParse(j['expiresAt'] as String? ?? ''),
      );
}

/// ذاكرة أنماط VIP لمن يظهرون في الشاشة (غرفة/ملف). تجلب دفعة واحدة وتُحدَّث كل ٢٠ ثانية.
class VipStyles {
  static final Map<String, VipStyle?> _cache = {};
  static final Map<String, DateTime> _at = {};

  static VipStyle? peek(String uid) {
    final v = _cache[uid];
    if (v?.expiresAt?.isAfter(DateTime.now()) == false) {
      invalidate(uid);
      return null;
    }
    return v;
  }

  static Future<void> prefetch(Iterable<String> uids) async {
    final now = DateTime.now();
    final need = <String>{
      for (final u in uids)
        if (u.isNotEmpty && u != 'mystery' && (_at[u] == null || now.difference(_at[u]!).inSeconds > 20)) u,
    }.take(60).toList();
    if (need.isEmpty) return;
    for (final u in need) {
      _at[u] = now;
    }
    try {
      final r = await Api.i.get('/vip/styles?uids=${need.join(',')}') as Map;
      final m = (r['styles'] as Map?) ?? const {};
      for (final u in need) {
        if (_at[u] != now) continue;
        final j = m[u];
        _cache[u] = j is Map ? VipStyle.fromJson(j) : null;
      }
    } catch (_) {
      for (final u in need) {
        if (_at[u] == now) _at.remove(u);
      }
    }
  }

  static void invalidate(String uid) {
    _cache.remove(uid);
    _at.remove(uid);
  }
}

/// أيقونة VIP صغيرة بجانب الاسم.
class VipTag extends StatelessWidget {
  final int level;
  const VipTag(this.level, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: const LinearGradient(colors: [Color(0xFFF6E3B4), Color(0xFFD9AE56)]),
        ),
        child: Text('VIP$level', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF3A2A0A), height: 1.3)),
      );
}

/// إيموجي حصرية (تطابق VIP_EMOJIS في الخادم).
const kVipEmojis = ['👑', '💎', '🦄', '🚀', '🏆', '🐉', '🌟', '🔱'];

/// هل الرابط ملف SVGA؟ (يتجاهل معاملات الاستعلام)
bool isSvgaUrl(String url) => Uri.tryParse(url)?.path.toLowerCase().endsWith('.svga') ?? url.toLowerCase().contains('.svga');
