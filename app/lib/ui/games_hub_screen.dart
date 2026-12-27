import 'dart:async';

import 'package:flutter/material.dart';

import '../arcade/web_game_route.dart';
import '../arcade/web_launch.dart';
import '../core/api.dart';
import '../core/colors.dart';
import 'cat_table_screen.dart';
import 'game_screen.dart';
import 'opponent_waiting_icon.dart';
import 'widgets.dart';

class GamesHubScreen extends StatefulWidget {
  const GamesHubScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  State<GamesHubScreen> createState() => _GamesHubScreenState();
}

class _GamesHubScreenState extends State<GamesHubScreen> {
  static const _competitive = ['chess', 'ludo', 'carrom', 'domino', 'uno', 'orbit'];
  String? _matching;
  Set<String> _coin = const {};

  @override
  void initState() {
    super.initState();
    if (arcadeHostEnabled) unawaited(_loadCoinGames());
  }

  Future<void> _loadCoinGames() async {
    try {
      final catalog = await Api.i.get('/arcade/catalog') as Map;
      final available = catalog['coinGames'];
      if (mounted && available is List) {
        setState(() => _coin = available.whereType<String>().where(arcadeCoinTitles.containsKey).toSet());
      }
    } on ApiException {
      // The established non-COIN catalog does not depend on these releases.
    }
  }

  Future<void> _enter(String kind) async {
    if (_matching != null) return;
    if (kind == 'cat') {
      await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => const CatTableScreen()));
      return;
    }
    setState(() => _matching = kind);
    try {
      final path = kind == 'wheel' ? '/games' : '/games/quick';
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
            'assets/game_covers/$kind.webp',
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
    final kinds = [
      ..._competitive,
      'wheel',
      if (_coin.contains('cat') || !(arcadeWebOnly && arcadeHostEnabled)) 'cat',
      for (final kind in arcadeCoinTitles.keys)
        if (kind != 'wheel' && kind != 'cat' && _coin.contains(kind)) kind,
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Y.bg,
        appBar: AppBar(
          automaticallyImplyLeading: !widget.embedded,
          backgroundColor: const Color(0xfff1eeff),
          title: Text('صالة الألعاب', style: kufi(24, color: Y.ink)),
        ),
        body: GridView.builder(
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
