import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import 'widgets.dart';

Uri? advertisementHttpsUri(String? value) {
  final uri = value == null ? null : Uri.tryParse(value.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

Uri? hostedAdvertisementUri(int id, {String apiUrl = Config.apiUrl}) {
  final base = advertisementHttpsUri(apiUrl);
  if (base == null || base.hasQuery || base.hasFragment || id < 1) return null;
  return base.replace(
      path: '${base.path.replaceFirst(RegExp(r'/+$'), '')}/ads/$id');
}

Future<void> openAdvertisementWeb(BuildContext context, Uri? address) async {
  try {
    if (address != null &&
        await launchUrl(address, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {
    // Report plugin or system launch errors without leaving the user on a blank page.
  }
  if (context.mounted) toast(context, 'تعذّر فتح صفحة الإعلان في المتصفح');
}
