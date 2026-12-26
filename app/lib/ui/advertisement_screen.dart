import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/models.dart';
import 'widgets.dart';

class AdvertisementScreen extends StatefulWidget {
  const AdvertisementScreen(
      {super.key, required this.banner, this.preview = false});

  final PromoBanner banner;
  final bool preview;

  @override
  State<AdvertisementScreen> createState() => _AdvertisementScreenState();
}

class _AdvertisementScreenState extends State<AdvertisementScreen> {
  late Future<PromoBanner> _page = _load();

  Future<PromoBanner> _load() async {
    if (widget.preview) return widget.banner;
    return PromoBanner.fromJson(
        await Api.i.get('/banners/${widget.banner.id}') as Map);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(
          backgroundColor: Y.bg,
          foregroundColor: Y.ink,
          title: Text(widget.preview ? 'معاينة الإعلان' : 'الإعلان',
              style: kufi(17, color: Y.ink)),
        ),
        body: FutureBuilder<PromoBanner>(
          future: _page,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              final issue = snapshot.error;
              final expired = issue is ApiException && issue.status == 404;
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      expired ? 'الإعلان لم يعد متاحًا' : 'تعذّر تحميل الإعلان',
                      style: plex(15, color: Y.ink),
                    ),
                    if (!expired)
                      TextButton(
                          onPressed: () => setState(() => _page = _load()),
                          child: const Text('إعادة المحاولة')),
                  ],
                ),
              );
            }
            final banner = snapshot.data;
            if (banner == null) {
              return const Center(
                  child: CircularProgressIndicator(color: Y.mint));
            }
            final cover = banner.pageImageUrl ?? banner.imageUrl;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: cover == null
                          ? Image.asset(banner.asset, fit: BoxFit.fitWidth)
                          : ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 440),
                              child: Image.network(
                                cover,
                                fit: BoxFit.contain,
                                errorBuilder: (_, error, trace) => Image.asset(
                                    banner.asset,
                                    fit: BoxFit.fitWidth),
                              ),
                            ),
                    ),
                    const SizedBox(height: 20),
                    Text(banner.pageTitle,
                        style: kufi(22, w: FontWeight.w800, color: Y.ink)),
                    if (banner.pageBody.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SelectableText(banner.pageBody,
                          style: plex(16, color: Y.ink, height: 1.65)),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
