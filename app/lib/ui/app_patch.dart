import 'package:flutter/material.dart';
import 'advertisement_web.dart';

final appAccent = ValueNotifier<Color?>(null);

class AppPatch {
  final List<String> labels;
  final List<Map> items;
  final Color? accent;

  const AppPatch({this.labels = const [], this.items = const [], this.accent});

  factory AppPatch.read(Object? raw) {
    if (raw is! Map) return const AppPatch();
    final hex = raw['accent'];
    final names = raw['labels'];
    final entries = raw['items'];
    return AppPatch(
      accent: hex is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)
          ? Color(int.parse('ff${hex.substring(1)}', radix: 16))
          : null,
      labels: names is List && names.length == 5
          ? names.map((v) => v is String ? v.trim() : '').toList()
          : const [],
      items: entries is List
          ? entries
              .whereType<Map>()
              .where((v) =>
                  v['tab'] is int &&
                  v['title'] is String &&
                  v['text'] is String &&
                  v['url'] is String &&
                  v['image'] is String)
              .take(20)
              .toList()
          : const [],
    );
  }

  Widget links(BuildContext context, int tab) {
    final visible = items.where((i) => i['tab'] == tab).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return SafeArea(
        bottom: false,
        child: SizedBox(
          height: 52,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            itemCount: visible.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, index) {
              final item = visible[index];
              final url = advertisementHttpsUri(item['url']);
              final image = advertisementHttpsUri(item['image']);
              final text = item['text'] as String;
              final title = item['title'] as String;
              return Center(
                  child: ActionChip(
                avatar: Icon(
                    tab == 2 ? Icons.sports_esports : Icons.article_outlined,
                    color: accent,
                    size: 20),
                label: Text(title),
                onPressed: () {
                  if (url != null && text.isEmpty && image == null) {
                    openAdvertisementWeb(context, url);
                    return;
                  }
                  Navigator.of(context).push<void>(MaterialPageRoute(
                      builder: (ctx) => Scaffold(
                          appBar: AppBar(title: Text(title)),
                          body: ListView(
                              padding: const EdgeInsets.all(20),
                              children: [
                                if (image != null)
                                  ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: Image.network(image.toString(),
                                          fit: BoxFit.contain,
                                          errorBuilder: (_, __, ___) =>
                                              const SizedBox.shrink())),
                                if (text.isNotEmpty)
                                  Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 18),
                                      child: SelectableText(text,
                                          style: const TextStyle(
                                              fontSize: 17, height: 1.6))),
                                if (url != null)
                                  FilledButton(
                                      onPressed: () =>
                                          openAdvertisementWeb(ctx, url),
                                      child: Text(tab == 2
                                          ? 'العب الآن'
                                          : 'فتح الرابط')),
                              ]))));
                },
              ));
            },
          ),
        ));
  }
}
