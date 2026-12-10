import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/app/app.dart';
import 'package:pm_uas/config/dependency_injector.dart';
import 'package:pm_uas/data/level_catalog.dart';
import 'package:pm_uas/providers/app_state_provider.dart';
import 'package:pm_uas/screens/calibration_screen.dart';
import 'package:pm_uas/screens/game_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AppStateProvider> makeLoadedProvider() async {
    SharedPreferences.setMockInitialValues({});
    final appState = DependencyInjector().createAppStateProvider();
    await appState.load();
    return appState;
  }

  testWidgets('Main menu navigates via Provider to Level Select, Subject Form, and Settings',
      (tester) async {
    final appState = await makeLoadedProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: appState,
        child: const LoopDiceMazeApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('LOOP DICE MAZE'), findsOneWidget);
    expect(find.text('SUBJECT: Subject-01 [LAB-A]'), findsOneWidget);

    // Navigate to Subject Profile Form (MP-PM-03) and test validation + save
    await tester.tap(find.text('LAB SUBJECT PROFILE'));
    await tester.pumpAndSettle();
    expect(find.text('LAB SUBJECT PROFILE'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'X');
    await tester.tap(find.text('SAVE PROFILE'));
    await tester.pumpAndSettle();
    expect(find.text('Subject name must be 3–20 characters'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Echo-07');
    await tester.tap(find.text('SAVE PROFILE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('SUBJECT: Echo-07 [LAB-A]'), findsOneWidget);

    // Navigate to Level Select
    await tester.tap(find.text('PLAY CHAMBERS'));
    await tester.pumpAndSettle();
    expect(find.text('SELECT CHAMBER'), findsOneWidget);
    expect(find.text('Chamber 01: First Echo'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Navigate to Settings
    await tester.tap(find.text('SETTINGS'));
    await tester.pumpAndSettle();
    expect(find.text('CONTROL MODE'), findsOneWidget);
  });

  testWidgets('GameScreen renders on narrow phone viewport without overflow',
      (tester) async {
    final appState = await makeLoadedProvider();

    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: appState,
        child: MaterialApp(
          home: GameScreen(
            launchArgs: GameLaunchArgs(entry: LevelCatalog.entries[1]),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));

    expect(find.text('RUN 1 • REC'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
