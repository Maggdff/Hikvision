import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';

import 'config.dart';

class ApiException implements Exception {
  final int status;
  final String code;
  ApiException(this.status, this.code);

  /// رسالة عربية واضحة للمستخدم.
  String get message {
    switch (code) {
      case 'insufficient_funds': return 'رصيد العملات غير كافٍ';
      case 'unauthenticated': return 'انتهت الجلسة، سجّل الدخول مجدداً';
      case 'room_full': return 'الغرفة ممتلئة';
      case 'wrong_password': return 'كلمة مرور الغرفة غير صحيحة';
      case 'banned': return 'تم حظرك من هذه الغرفة';
      case 'already_owned': return 'تملك هذا الإطار بالفعل';
      case 'ring_not_available': return 'تفعيل خاتم CP يتطلب امتلاك الخاتم ووجود ارتباط مقبول';
      case 'effect_not_owned': return 'هذا التأثير غير متاح ضمن مقتنياتك';
      case 'frame_not_owned': return 'لا تملك هذا الإطار';
      case 'frame_not_found': return 'الإطار غير موجود';
      case 'chat_locked': return 'الدردشة مقفلة من المضيف';
      case 'room_closed_to_new': return 'الغرفة مغلقة أمام الداخلين الجدد';
      case 'invalid_seat_mode': return 'وضع الميكروفون غير مدعوم';
      case 'pk_busy': return 'إحدى الغرفتين في تحدي PK بالفعل';
      case 'target_private': return 'لا يمكن تحدي غرفة خاصة';
      case 'pk_not_pending': return 'الدعوة لم تعد متاحة';
      case 'invalid_target': return 'غرفة غير صالحة للتحدي';
      case 'vip_protected': return 'هذا العضو محمي بامتياز VIP';
      case 'vip_required': return 'يتطلب عضوية VIP';
      case 'follow_limit_reached': return 'وصلت للحد الأقصى من المتابعة (يرتفع بعضوية VIP)';
      case 'friend_limit_reached': return 'وصلت للحد الأقصى من الأصدقاء (يرتفع بعضوية VIP)';
      case 'target_friend_limit_reached': return 'وصل هذا المستخدم للحد الأقصى من الأصدقاء';
      case 'staff_only': return 'هذا الإجراء للمضيف والمشرفين فقط';
      case 'owner_only': return 'هذا الإجراء للمضيف فقط';
      case 'insufficient_role': return 'لا تملك صلاحية على هذا المستخدم';
      case 'admin_only': return 'هذا الإجراء للمشرف العام فقط';
      case 'rate_limited': return 'محاولات كثيرة، حاول بعد قليل';
      case 'room_closed': return 'الغرفة مغلقة';
      case 'connection_unavailable': return 'تتطلب هذه الدعوة متابعة متبادلة وإتاحة التواصل';
      case 'challenge_active': return 'هناك تحدٍّ خاص قائم، حاول بعد انتهائه';
      case 'table_unavailable': return 'هذه الطاولة غير متاحة';
      case 'connection_busy': return 'يوجد طلب أو ارتباط قائم من هذا النوع';
      case 'connection_gone': return 'انتهت صلاحية الطلب أو تم إلغاؤه';
      case 'recipient_only': return 'المستلم وحده يستطيع قبول الطلب';
      case 'call_not_accepted': return 'بانتظار قبول المكالمة';
      case 'dm_blocked': return 'لا يمكنك مراسلة هذا المستخدم';
      case 'invalid_body': return 'الرسالة فارغة أو أطول من 500 حرف';
      case 'cannot_message_self': return 'لا يمكنك مراسلة نفسك';
      case 'user_not_found': return 'المستخدم غير موجود';
      case 'invalid_image': return 'الصورة غير صالحة أو كبيرة جداً';
      case 'payload_too_large': return 'الصورة كبيرة جداً';
      case 'storage_not_configured': return 'رفع الصور غير مفعّل على الخادم بعد';
      case 'storage_failed': return 'تعذّر حفظ الصورة، حاول مجدداً';
      case 'invalid_slot': return 'خانة الصورة غير صالحة';
      case 'invalid_audio': return 'الملف ليس صوتاً مدعوماً أو حجمه غير مناسب (حتى 20MB)';
      case 'tracks_limit': return 'وصلت للحد الأقصى (15 مقطعاً)، احذف بعضها أولاً';
      case 'invalid_title': return 'عنوان المقطع مطلوب';
      case 'track_not_found': return 'المقطع غير موجود';
      case 'network': return 'تعذّر الاتصال بالخادم، تحقق من الإنترنت';
      case 'not_configured': return 'الخادم غير معدّ في هذا الإصدار';
      default: return 'حدث خطأ ($code)';
    }
  }

  @override
  String toString() => 'ApiException($status, $code)';
}

class Api {
  Api._();
  static final Api i = Api._();
  void Function()? onInsufficientCoins;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);

  Future<Map<String, String>> _headers({String? idemKey}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw ApiException(401, 'unauthenticated');
    final token = await user.getIdToken();
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      if (idemKey != null) 'Idempotency-Key': idemKey,
    };
  }

  Uri _uri(String path) {
    if (!Config.apiConfigured) throw ApiException(0, 'not_configured');
    final base = Config.apiUrl.replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base/v1$path');
  }

  Future<dynamic> _send(String method, String path, {Object? body, String? idemKey}) async {
    try {
      final req = await _client.openUrl(method, _uri(path)).timeout(const Duration(seconds: 20));
      (await _headers(idemKey: idemKey)).forEach(req.headers.set);
      // طلب بلا جسم (مثل PUT/DELETE للمتابعة وتعيين المشرف) لا يحمل Content-Type: JSON وإلا يرفضه Fastify كجسم فارغ
      if (body == null) req.headers.removeAll('Content-Type');
      if (body != null) req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(const Duration(seconds: 20));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode >= 200 && res.statusCode < 300) {
        if (text.isEmpty) return null;
        return jsonDecode(text);
      }
      var code = 'http_${res.statusCode}';
      try {
        final j = jsonDecode(text);
        if (j is Map && j['error'] is String) code = j['error'] as String;
        if (j is Map && j['message'] is String && j['error'] == null) code = j['message'] as String;
      } catch (_) {}
      if (code == 'insufficient_funds') onInsufficientCoins?.call();
      throw ApiException(res.statusCode, code);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(0, 'network');
    }
  }

  /// رفع بايتات خام (صورة JPEG). المهلة أطول لأن الرفع يمر عبر الخادم إلى التخزين.
  Future<dynamic> postBytes(String path, List<int> bytes, {String contentType = 'image/jpeg', Map<String, String> extraHeaders = const {}, Duration timeout = const Duration(seconds: 60)}) async {
    try {
      final req = await _client.openUrl('POST', _uri(path)).timeout(const Duration(seconds: 20));
      (await _headers()).forEach(req.headers.set);
      req.headers.set('Content-Type', contentType);
      extraHeaders.forEach(req.headers.set);
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close().timeout(timeout);
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode >= 200 && res.statusCode < 300) return text.isEmpty ? null : jsonDecode(text);
      var code = 'http_${res.statusCode}';
      try {
        final j = jsonDecode(text);
        if (j is Map && j['error'] is String) code = j['error'] as String;
      } catch (_) {}
      throw ApiException(res.statusCode, code);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(0, 'network');
    }
  }

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, {Object? body, String? idemKey}) =>
      _send('POST', path, body: body ?? const {}, idemKey: idemKey);
  Future<dynamic> put(String path, {Object? body}) => _send('PUT', path, body: body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  static String newKey() {
    final r = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(32, (_) => chars[r.nextInt(chars.length)]).join();
  }
}
