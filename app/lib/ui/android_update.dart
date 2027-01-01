import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'widgets.dart';

const installedBuild = int.fromEnvironment('VOICEUP_ANDROID_BUILD');
const _repo = 'Maggdff/Hikvision';
const _apk = 'VoiceUp-universal.apk';

int releaseNumber(Map release) {
  final match = RegExp(r'^v1\.0\.([1-9][0-9]{0,8})$')
      .firstMatch(release['tag_name']?.toString() ?? '');
  final assets = release['assets'];
  if (match == null ||
      release['draft'] != false ||
      release['prerelease'] != false ||
      assets is! List ||
      !assets.whereType<Map>().any((a) =>
          a['name'] == _apk &&
          a['state'] == 'uploaded' &&
          (a['size'] as int) > 0)) {
    throw const FormatException('Incomplete release');
  }
  return int.parse(match[1]!);
}

Future<int> _fetch() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final request = await client
        .getUrl(Uri.https('api.github.com', '/repos/$_repo/releases/latest'));
    request.followRedirects = false;
    final result = await request.close();
    if (result.statusCode != 200) throw const HttpException('Unavailable');
    return releaseNumber(
        jsonDecode(await result.transform(utf8.decoder).join()) as Map);
  } finally {
    client.close(force: true);
  }
}

Future<void> checkAndroidUpdate(BuildContext context,
    {bool silent = false}) async {
  if (!Platform.isAndroid || installedBuild == 0) return;
  try {
    final latest = await _fetch().timeout(const Duration(seconds: 12));
    if (!context.mounted) return;
    if (latest <= installedBuild) {
      if (!silent) toast(context, 'لديك أحدث إصدار');
      return;
    }
    if (silent) {
      if (ModalRoute.of(context)?.isCurrent == true) {
        toast(context, 'تحديث VoiceUp 1.0.$latest متاح في الإعدادات');
      }
      return;
    }
    final download = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('VoiceUp 1.0.$latest'),
              content: const Text(
                  'سيفتح المتصفح لتنزيل التحديث من GitHub. افتح الملف بعد التنزيل ووافق على التحديث دون حذف التطبيق.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('لاحقًا')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('تنزيل التحديث')),
              ],
            ));
    if (download == true &&
        !await launchUrl(
            Uri.https(
                'github.com', '/$_repo/releases/download/v1.0.$latest/$_apk'),
            mode: LaunchMode.externalApplication)) {
      throw const HttpException('Cannot open download');
    }
  } catch (_) {
    if (context.mounted && !silent) {
      toast(context, 'تعذّر الوصول إلى التحديث. حاول لاحقًا');
    }
  }
}
