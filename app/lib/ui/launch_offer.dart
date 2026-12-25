import 'package:flutter/material.dart';
import '../core/models.dart';
import 'widgets.dart';

class LaunchOffer extends StatelessWidget {
  const LaunchOffer({super.key, required this.data, this.banner});
  final Map data;
  final PromoBanner? banner;

  @override
  Widget build(BuildContext context) {
    String value(String key, String fallback) {
      final v = data[key] as String?;
      return v == null || v.isEmpty ? fallback : v;
    }

    final title = value('title', banner?.title ?? '');
    final description = value('description', banner?.subtitle ?? '');
    final image = value('image', banner?.imageUrl ?? '');
    const gold = Color(0xffffdc82);
    final fallback = Image.asset(
        banner?.asset ?? 'assets/home_banners/events.webp',
        fit: BoxFit.cover);
    return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              constraints: const BoxConstraints(maxWidth: 370),
              decoration: BoxDecoration(
                  border: Border.all(color: gold, width: 1.5),
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xff47280e),
                        Color(0xff130f0a),
                        Color(0xff241608)
                      ])),
              clipBehavior: Clip.antiAlias,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                GestureDetector(
                    onTap: () => Navigator.pop(context, true),
                    child: SizedBox(
                        width: double.infinity,
                        child: image.isEmpty
                            ? AspectRatio(aspectRatio: 1.85, child: fallback)
                            : ConstrainedBox(
                                constraints: BoxConstraints(
                                    maxHeight:
                                        MediaQuery.sizeOf(context).height *
                                            .48),
                                child: Image.network(image,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => fallback)))),
                Padding(
                    padding: const EdgeInsets.all(19),
                    child: Column(children: [
                      if (title.isNotEmpty)
                        Text(title,
                            textAlign: TextAlign.center,
                            style: kufi(25, w: FontWeight.w800, color: gold)),
                      if (description.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(description,
                                textAlign: TextAlign.center,
                                style: plex(16,
                                    color: Colors.white, height: 1.5))),
                      const SizedBox(height: 18),
                      SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                              style: FilledButton.styleFrom(
                                  backgroundColor: gold,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 13)),
                              onPressed: () => Navigator.pop(context, true),
                              child: Text(
                                  value(
                                      'button',
                                      banner == null
                                          ? 'اشحن رصيدك الآن'
                                          : 'عرض التفاصيل'),
                                  style: kufi(17,
                                      w: FontWeight.bold,
                                      color: const Color(0xff382200))))),
                    ])),
              ])),
          const SizedBox(height: 12),
          IconButton.filled(
              tooltip: 'إغلاق',
              style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black87),
              onPressed: () => Navigator.pop(context, false),
              icon: const Icon(Icons.close_rounded)),
        ])));
  }
}
