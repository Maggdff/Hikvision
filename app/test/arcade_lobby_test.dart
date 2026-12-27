import 'package:app/ui/games_hub_screen.dart';
import 'package:app/ui/opponent_waiting_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('The lobby presents game covers with accessible labels and no quick button', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GamesHubScreen()));
    await tester.pumpAndSettle();
    expect(find.text('مباراة سريعة'), findsNothing);
    expect(find.text('العب الآن'), findsNothing);
    expect(find.bySemanticsLabel('الشطرنج'), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(8));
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
