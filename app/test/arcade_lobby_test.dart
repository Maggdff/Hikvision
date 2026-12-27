import 'package:app/ui/games_hub_screen.dart';
import 'package:app/ui/opponent_waiting_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('The lobby presents game covers with accessible labels and no quick button', (tester) async {
    const coins = ['wheel','cat','golden-dragon','lucky-fruit','royal-gem-wheel'];
    const games = ['chess','ludo','carrom','domino','uno','orbit',...coins];
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: GamesHubScreen(
      catalogLoader: () async => <String,Object?>{
        'sdkVersion': 1,
        'coinGames': coins,
        'games': [
          for (final slug in games)
            {'slug':slug,'title':slug,'version':'1.0.0'},
        ],
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('مباراة سريعة'), findsNothing);
    expect(find.text('العب الآن'), findsNothing);
    expect(find.bySemanticsLabel('الشطرنج'), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(11));
    expect(find.bySemanticsLabel('القط الجشع'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A failed catalog never opens native games', (tester) async {
    await tester.pumpWidget(MaterialApp(home: GamesHubScreen(
      catalogLoader: () async => throw Exception('offline'),
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('إعادة المحاولة'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('The waiting icon respects reduced motion and exposes its status', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(home: MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: Center(child: OpponentWaitingIcon()),
    )));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('بانتظار انضمام الخصم'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
