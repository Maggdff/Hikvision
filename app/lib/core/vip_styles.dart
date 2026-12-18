import 'package:flutter/material.dart';

import 'api.dart';
const voiceUpMedia = 'https://raw.githubusercontent.com/Maggdff/voiceup-assets/main';

String? vipCarUrl(Map? data, {bool thumbnail = false}) {
  final custom = data?['carUrl'] as String?;
  if (custom != null) return custom;
  final preset = data?['carPreset'];
  if (preset is! int || preset < 1 || preset > 12) return null;
  final id = preset.toString().padLeft(2, '0');
  final extension = thumbnail ? 'webp' : 'svga';
  return '$voiceUpMedia/rides/vip$id.$extension';
}

String? vipFrameUrlForLevel(Map? level) {
  final custom = level?['frameUrl'] as String?;
  if (custom != null) return custom;
  final preset = level?['framePreset'];
  if (preset is! int || preset < 1 || preset > 12) return null;
  return '$voiceUpMedia/frames/vip${preset.toString().padLeft(2, '0')}.svga';
}

/// نمط عرض مستخدم VIP الفعّال: المستوى والامتيازات ولون الاسم.
class VipStyle {
  final int level;
  final Set<String> perks;
  final Color? nameColor;
  final String? entryMode; // null | mystery | invisible
  final String? frameUrl; // إطار SVGA تلقائي للمستوى
  const VipStyle(this.level, this.perks, this.nameColor, [this.entryMode, this.frameUrl]);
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
        vipFrameUrlForLevel(j),
      );
}

/// ذاكرة أنماط VIP لمن يظهرون في الشاشة (غرفة/ملف). تجلب دفعة واحدة وتُحدَّث كل دقيقة.
class VipStyles {
  static final Map<String, VipStyle?> _cache = {};
  static final Map<String, DateTime> _at = {};

  static VipStyle? peek(String uid) => _cache[uid];

  static Future<void> prefetch(Iterable<String> uids) async {
    final now = DateTime.now();
    final need = <String>{
      for (final u in uids)
        if (u.isNotEmpty && u != 'mystery' && (_at[u] == null || now.difference(_at[u]!).inSeconds > 60)) u,
    }.take(60).toList();
    if (need.isEmpty) return;
    for (final u in need) {
      _at[u] = now;
    }
    try {
      final r = await Api.i.get('/vip/styles?uids=${need.join(',')}') as Map;
      final m = (r['styles'] as Map?) ?? const {};
      for (final u in need) {
        final j = m[u];
        _cache[u] = j is Map ? VipStyle.fromJson(j) : null;
      }
    } catch (_) {
      for (final u in need) {
        _at.remove(u);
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
