import 'package:cloud_firestore/cloud_firestore.dart';
import 'api.dart';

class UserLite {
  final String uid, name;
  final String? country, photo;
  UserLite(this.uid, this.name, [this.country, this.photo]);
}

class Profiles {
  static final Map<String, UserLite> _cache = {};
  static final Map<String, Future<UserLite>> _pending = {};

  static Future<UserLite> get(String uid) {
    final c = _cache[uid];
    if (c != null) return Future.value(c);
    return _pending.putIfAbsent(uid, () {
      late final Future<UserLite> request;
      request = _read(uid).then((value) {
        if (identical(request, _pending[uid])) {
          _pending.remove(uid);
          _cache[uid] = value;
        }
        return value;
      });
      return request;
    });
  }

  static Future<String?> _avatar(String uid) async {
    try {
      final r =
          await Api.i.get('/users/${Uri.encodeComponent(uid)}/photos') as Map;
      if (r['storageEnabled'] == false) return null;
      for (final photo in r['photos'] as List) {
        if (photo['slot'] == 0) return _photo(photo['url']);
      }
      return ''; // Removed by the user. Ignore stale Firestore links.
    } catch (_) {
      return null;
    }
  }

  static Future<UserLite> _read(String uid) async {
    final avatar = _avatar(uid);
    Map<String, dynamic>? m;
    try {
      m = (await FirebaseFirestore.instance.collection('users').doc(uid).get())
          .data();
    } catch (_) {}
    final name = (m?['displayName'] ?? m?['username'] ?? '').toString().trim();
    final url = await avatar ?? m?['photoUrl'];
    return UserLite(uid, name.isEmpty ? 'مستخدم' : name,
        m?['country']?.toString(), _photo(url));
  }

  static String? _photo(Object? v) =>
      (v is String && v.startsWith('https://')) ? v : null;
  static UserLite? peek(String uid) => _cache[uid];
  static void invalidate(String uid) {
    _cache.remove(uid);
    _pending.remove(uid);
  }
}
