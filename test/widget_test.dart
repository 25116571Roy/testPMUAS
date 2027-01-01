import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/app/app.dart';
import 'package:pm_uas/app/routes.dart';
import 'package:pm_uas/config/dependency_injector.dart';
import 'package:pm_uas/data/level_catalog.dart';
import 'package:pm_uas/game/replay/replay_sample.dart';
import 'package:pm_uas/models/player_settings.dart';
import 'package:pm_uas/models/run_result.dart';
import 'package:pm_uas/providers/app_state_provider.dart';
import 'package:pm_uas/screens/calibration_screen.dart';
import 'package:pm_uas/screens/game_screen.dart';
import 'package:pm_uas/screens/results_screen.dart';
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
    expect(find.text('Chamber 01: First Loop'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Navigate to Settings
    await tester.ensureVisible(find.text('SETTINGS'));
    await tester.pumpAndSettle();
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

  testWidgets('Pause overlay shows gyro config and Sticky 2A shows mobile placement guide',
      (tester) async {
    final appState = await makeLoadedProvider();
    await appState.updateSettings(
      appState.settings.copyWith(controlMode: ControlMode.tilt),
    );

    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // Index 2 is Chamber 2A: Sticky Hands
    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: appState,
        child: MaterialApp(
          home: GameScreen(
            launchArgs: GameLaunchArgs(entry: LevelCatalog.entries[2]),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));

    expect(find.textContaining('STEP 1/3'), findsOneWidget);
    expect(find.text('TAP STK'), findsOneWidget);

    // Open field guide via '?' button
    await tester.tap(find.text('?'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('FIELD GUIDE • DICE & CONTROLS'), findsOneWidget);
    await tester.tap(find.text('GOT IT'));
    await tester.pump(const Duration(milliseconds: 300));

    // Open pause overlay and check Gyro config controls
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('PAUSED'), findsOneWidget);
    expect(find.text('GYRO / TILT CONFIG'), findsOneWidget);
    expect(find.text('RE-CENTER GYRO NEUTRAL'), findsOneWidget);
    await tester.tap(find.text('RE-CENTER GYRO NEUTRAL'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('NEUTRAL CALIBRATED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GameScreen supports 2-finger pinch-to-zoom & reset while playing chamber',
      (tester) async {
    final appState = await makeLoadedProvider();

    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: appState,
        child: MaterialApp(
          home: GameScreen(
            launchArgs: GameLaunchArgs(entry: LevelCatalog.entries[0]),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));

    final stageCenter = tester.getCenter(find.byType(CustomPaint).first);
    final p1 = await tester.startGesture(stageCenter - const Offset(20, 0), pointer: 10);
    final p2 = await tester.startGesture(stageCenter + const Offset(20, 0), pointer: 11);
    await p1.moveBy(const Offset(-40, 0));
    await p2.moveBy(const Offset(40, 0));
    await tester.pump();
    await p1.up();
    await p2.up();
    await tester.pump();

    expect(find.textContaining('• RESET'), findsOneWidget);
    await tester.tap(find.textContaining('• RESET'));
    await tester.pump();
    expect(find.textContaining('• RESET'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ResultsScreen Reset Run 2 Only relaunches straight into Run 2 with saved Run 1',
      (tester) async {
    final appState = await makeLoadedProvider();

    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final timeline = RecordedTimeline(
      fixedDt: 1 / 60,
      samples: const [
        ReplaySample(tick: 0, time: 0.0, x: 1.5, y: 1.5, radius: 0.3, mass: 1.0),
        ReplaySample(tick: 1, time: 1 / 60, x: 1.6, y: 1.5, radius: 0.3, mass: 1.0),
      ],
      plateEvents: const [],
      plateMaxDwellSeconds: const {},
    );

    final entry = LevelCatalog.entries[0];
    final result = RunResult(
      levelId: entry.id,
      levelOrder: entry.order,
      levelName: entry.name,
      run1TimeSeconds: 4.5,
      run2TimeSeconds: 8.0,
      penaltySeconds: 3.0,
      falls: 1,
      rewinds: 1,
      ghostTouches: 0,
      isNewRecord: true,
      run1Timeline: timeline,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: appState,
        child: MaterialApp(
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.game) {
              return MaterialPageRoute<void>(
                builder: (_) => GameScreen(
                  launchArgs: settings.arguments as GameLaunchArgs,
                ),
              );
            }
            return MaterialPageRoute<void>(
              builder: (_) => ResultsScreen(result: result),
            );
          },
          home: ResultsScreen(result: result),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('RESET RUN 2 ONLY'));
    await tester.pumpAndSettle();
    expect(find.text('RESET RUN 2 ONLY'), findsOneWidget);
    await tester.tap(find.text('RESET RUN 2 ONLY'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));

    expect(find.text('RUN 2 • GHOST'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
