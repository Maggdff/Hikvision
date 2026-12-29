import 'dart:async';

import 'package:flutter/material.dart';

import '../arcade/game_sdk.dart';
import '../arcade/web_game_route.dart';
import '../arcade/web_launch.dart';
import '../core/api.dart';
import '../core/colors.dart';

import 'game_screen.dart';
import 'opponent_waiting_icon.dart';
import 'widgets.dart';

class GamesHubScreen extends StatefulWidget {
  const GamesHubScreen({super.key, this.embedded = false, this.catalogLoader});
  final Future<Object?> Function()? catalogLoader;
  final bool embedded;

  @override
  State<GamesHubScreen> createState() => _GamesHubScreenState();
}

class _GamesHubScreenState extends State<GamesHubScreen> {
  static const _competitive = ['chess', 'ludo', 'carrom', 'domino', 'uno', 'orbit'];
  String? _matching;
  Set<String> _coin = const {};
  Set<String> _tables = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCoinGames());
  }

  Future<void> _loadCoinGames() async {
    try {
      final loader = widget.catalogLoader;
      if (loader == null && !arcadeHostEnabled) return;
      final payload = await (loader == null ? Api.i.get('/arcade/catalog') : loader());
      final catalog = ArcadeCatalog.fromJson(payload);
      final enabled = catalog.games.map((game) => game.slug)
          .where((slug) => configuredArcadeZone?.supports(slug) ?? (loader != null)).toSet();
      final available = (payload as Map)['coinGames'];
      if (mounted) {
        setState(() {
          _coin = available is List ? available.whereType<String>()
              .where(arcadeCoinTitles.containsKey).where(enabled.contains).toSet() : {};
          _tables = enabled.intersection(_competitive.toSet());
        });
      }
    } catch (_) {
      // Leave gameplay unavailable until an authenticated catalog is received.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _enter(String kind) async {
    if (_matching != null) return;
    if (!_tables.contains(kind)) return;
    setState(() => _matching = kind);
    try {
      const path = '/games/quick';
      final result = await Api.i.post(path, body: {'kind': kind}) as Map;
      if (mounted) {
        await Navigator.push<void>(context, MaterialPageRoute(
          builder: (_) => GameScreen(initialGameId: result['id'] as String),
        ));
      }
    } on ApiException catch (error) {
      if (mounted) {
        toast(context, error.code == 'game_active'
            ? 'لديك مباراة جارية. أكملها أولًا.' : error.message);
      }
    } finally {
      if (mounted) setState(() => _matching = null);
    }
  }

  String _title(String kind) => switch (kind) {
    'cat' => 'القط الجشع',
    'uno' => 'نجوم الألوان',
    _ => arcadeCoinTitles[kind] ?? gameKindNames[kind] ?? kind,
  };

  Widget _cover(String kind) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            kind == 'dragon-hunters' ? 'assets/game_covers/dragon-hunters.png' : 'assets/game_covers/$kind.webp',
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            cacheWidth: 360,
          ),
          if (_matching == kind)
            const ColoredBox(
              color: Color(0xb00b1223),
              child: Center(child: OpponentWaitingIcon(size: 70)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kinds = [..._competitive.where(_tables.contains), ...arcadeCoinTitles.keys.where(_coin.contains)];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(
          automaticallyImplyLeading: !widget.embedded,
          backgroundColor: const Color(0xfff1eeff),
          title: Text('صالة الألعاب', style: kufi(24, color: Y.ink)),
        ),
        body: _loading ? const Center(child: CircularProgressIndicator())
          : kinds.isEmpty ? Center(child: TextButton(
              onPressed: () {
                setState(() => _loading = true);
                unawaited(_loadCoinGames());
              },
              child: const Text('ألعاب الويب غير متاحة الآن. إعادة المحاولة')))
          : GridView.builder(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 180, crossAxisSpacing: 10, mainAxisSpacing: 10,
          ),
          itemCount: kinds.length,
          itemBuilder: (context, index) {
            final kind = kinds[index];
            final title = _title(kind);
            final art = _cover(kind);
            if (_coin.contains(kind)) {
              return ArcadeTableButton(slug: kind, matchId: arcadeCoinContext, label: title, child: art);
            }
            return Semantics(
              button: true,
              label: title,
              child: InkWell(
                borderRadius: BorderRadius.circular(17),
                onTap: _matching == null ? () => _enter(kind) : null,
                child: art,
              ),
            );
          },
        ),
      ),
    );
  }
}
