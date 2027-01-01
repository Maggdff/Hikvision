import 'package:flutter/material.dart';
import '../core/profiles.dart';
import '../core/vip_styles.dart';
import 'advertisement_web.dart';
import 'chat_screen.dart';
import 'games_hub_screen.dart';
import 'public_profile_screen.dart';
import 'settings_screen.dart';
import 'svga.dart';
import 'vip_skins.dart';
import 'widgets.dart';
import 'store_screen.dart';
import 'vip_screen.dart';
import 'my_look_screen.dart';
import 'tasks_screen.dart';
import 'growth_screens.dart';
import 'family_screen.dart';
import 'friend_requests_screen.dart';
import 'edit_profile_screen.dart';
import 'invite_screen.dart';
import 'connections.dart';
import 'diamond_screen.dart';

class FeatureWindow {
  final String title, target, mode;
  final Color color;
  final List<Map> blocks;
  const FeatureWindow._(
      this.title, this.target, this.mode, this.color, this.blocks);

  static List<FeatureWindow> read(Object? raw) {
    if (raw is! Map || raw['windows'] is! List) return const [];
    final result = <FeatureWindow>[];
    for (final row in (raw['windows'] as List).whereType<Map>().take(16)) {
      final title = row['title'],
          target = row['target'],
          mode = row['mode'],
          color = row['color'],
          blocks = row['blocks'];
      if (title is! String ||
          title.trim().isEmpty ||
          target is! String ||
          mode is! String ||
          !const ['sheet', 'dialog', 'page'].contains(mode) ||
          color is! String ||
          !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(color) ||
          blocks is! List ||
          blocks.isEmpty ||
          blocks.length > 12) {
        continue;
      }
      final person = const ['seat', 'host', 'message'].contains(target);
      if (!person && !RegExp(r'^(room|nested|tab[0-4])$').hasMatch(target)) continue;
      if (!blocks.every((b) {
        if (b is! Map ||
            b['size'] is! int ||
            b['text'] is! String ||
            b['url'] is! String) {
          return false;
        }
        final kind = b['kind'], size = b['size'] as int;
        final media = kind == 'image' || kind == 'svga';
        if (media || kind == 'link') {
          final uri = advertisementHttpsUri(b['url']);
          if (uri == null ||
              (kind == 'svga' && !uri.path.toLowerCase().endsWith('.svga'))) {
            return false;
          }
        }
        if (media) return size >= 48 && size <= 320;
        return size >= 12 &&
            size <= 28 &&
            (const [
                  'link',
                  'text',
                  'games',
                  'settings',
                  'close',
                  'store',
                  'vip',
                  'look',
                  'tasks',
                  'events',
                  'family',
                  'friends',
                  'edit',
                  'invite',
                  'connections',
                  'diamonds',
                  'next'
                ].contains(kind) ||
                (person && const ['member', 'profile', 'chat'].contains(kind)));
      })) {
        continue;
      }
      result.add(FeatureWindow._(
          title,
          target,
          mode,
          Color(int.parse('ff${color.substring(1)}', radix: 16)),
          blocks.cast<Map>()));
    }
    return result;
  }

  Future<bool> open(BuildContext context,
      {String? uid,
      String? me,
      List<FeatureWindow> windows = const [],
      int depth = 0}) async {
    final profile = uid == null ? null : Profiles.peek(uid);
    final name = profile?.name ?? 'عضو';
    final vip = uid == null ? null : VipStyles.peek(uid);
    Widget view(BuildContext ctx) {
      final ink = color.computeLuminance() > .4 ? Colors.black : Colors.white;
      Widget button(String text, double size, VoidCallback press) =>
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: ink,
                  minimumSize: const Size(0, 46)),
              onPressed: press,
              child: Text(text, style: TextStyle(fontSize: size)));
      void page(Widget child) => Navigator.of(ctx)
          .push(MaterialPageRoute<void>(builder: (_) => child));
      Widget block(Map b) {
        final text = b['text'] as String;
        final size = (b['size'] as int).toDouble();
        final url = b['url'] as String;
        switch (b['kind']) {
          case 'member':
            if (uid == null) return const SizedBox.shrink();
            return Column(children: [
              Padding(
                  padding: const EdgeInsets.all(20),
                  child: Avatar(
                      name: name,
                      key2: uid,
                      size: 60,
                      frameUrl: vip?.frameUrl)),
              VipName(name, vip,
                  kufi(size, color: Theme.of(ctx).colorScheme.onSurface))
            ]);
          case 'text':
            return Text(text, style: TextStyle(fontSize: size, height: 1.5));
          case 'image':
            return ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(url,
                    height: size,
                    cacheWidth: 1000,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.broken_image_outlined)));
          case 'svga':
            return SizedBox(
                height: size, child: SvgaView(url: url, showLoadStatus: true));
          case 'link':
            return button(text, size,
                () => openAdvertisementWeb(ctx, advertisementHttpsUri(url)));
          case 'games':
            return button(text, size, () => page(const GamesHubScreen()));
          case 'settings':
            return button(text, size, () => page(const SettingsScreen()));
          case 'profile':
            if (uid != null) {
              return button(
                  text, size, () => page(PublicProfileScreen(uid: uid)));
            }
            break;
          case 'chat':
            if (uid != null && uid != me) {
              return button(text, size,
                  () => page(ChatScreen(peerUid: uid, peerName: name)));
            }
            break;
          case 'store':
            return button(text, size, () => page(const StoreScreen()));
          case 'vip':
            return button(text, size, () => page(const VipScreen()));
          case 'look':
            return button(text, size, () => page(const MyLookScreen()));
          case 'tasks':
            return button(text, size, () => page(const TasksScreen()));
          case 'events':
            return button(text, size, () => page(const EventsScreen()));
          case 'family':
            return button(text, size, () => page(const FamilyScreen()));
          case 'friends':
            return button(text, size, () => page(const FriendRequestsScreen()));
          case 'edit':
            return button(text, size, () => page(const EditProfileScreen()));
          case 'invite':
            return button(text, size, () => page(const InviteScreen()));
          case 'connections':
            return button(text, size, () => page(const ConnectionsScreen()));
          case 'diamonds':
            return button(text, size, () => page(const DiamondScreen()));
          case 'next':
            final next = windows.where((w) => w.title == url).firstOrNull;
            if (next == null || depth >= 8) break;
            return button(text, size, () async {
              final original = await next.open(ctx,
                  uid: uid, me: me, windows: windows, depth: depth + 1);
              if (original && ctx.mounted) Navigator.pop(ctx, true);
            });
          case 'close':
            return button(text, size, () => Navigator.pop(ctx, false));
        }
        return const SizedBox.shrink();
      }

      return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
              top: mode == 'page',
              child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Text(title,
                                  style: Theme.of(ctx).textTheme.titleLarge)),
                          IconButton(
                              tooltip: 'إغلاق',
                              onPressed: () => Navigator.pop(ctx, false),
                              icon: const Icon(Icons.close))
                        ]),
                        for (final b in blocks)
                          Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: block(b)),
                        if (uid != null)
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('فتح بطاقة العضو الأصلية')),
                      ]))));
    }

    final bool? original;
    if (mode == 'sheet') {
      original = await showModalBottomSheet<bool>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: view);
    } else if (mode == 'dialog') {
      original = await showDialog<bool>(
          context: context, builder: (ctx) => Dialog(child: view(ctx)));
    } else {
      original = await Navigator.push<bool>(context,
          MaterialPageRoute(builder: (ctx) => Scaffold(body: view(ctx))));
    }
    return original == true;
  }
}

class FeatureButtons extends StatelessWidget {
  final List<FeatureWindow> windows;
  final String target;
  const FeatureButtons(this.windows, this.target, {super.key});
  @override
  Widget build(BuildContext context) {
    final entries = windows.where((w) => w.target == target).toList();
    if (entries.isEmpty) return const SizedBox.shrink();
    return SafeArea(
        top: target != 'room',
        bottom: false,
        child: SizedBox(
            height: 50,
            child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final w in entries)
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ActionChip(
                            label: Text(w.title),
                            avatar: Icon(Icons.widgets_rounded,
                                size: 18, color: w.color),
                            onPressed: () => w.open(context, windows: windows)))
                ])));
  }
}
