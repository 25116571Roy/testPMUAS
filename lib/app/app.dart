import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../data/level_catalog.dart';
import '../models/run_result.dart';
import '../screens/calibration_screen.dart';
import '../screens/custom_sprites_screen.dart';
import '../screens/game_screen.dart';
import '../screens/level_maker_screen.dart';
import '../screens/level_select_screen.dart';
import '../screens/main_menu_screen.dart';
import '../screens/results_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/subject_profile_screen.dart';
import 'routes.dart';
import 'theme.dart';

/// Root MaterialApp configured with retro theme and named routes.
class LoopDiceMazeApp extends StatelessWidget {
  const LoopDiceMazeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildTheme(),
      initialRoute: AppRoutes.home,
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case AppRoutes.home:
            return MaterialPageRoute<void>(
              builder: (_) => const MainMenuScreen(),
            );
          case AppRoutes.subjectProfile:
            return MaterialPageRoute<void>(
              builder: (_) => const SubjectProfileScreen(),
            );
          case AppRoutes.levelSelect:
            return MaterialPageRoute<void>(
              builder: (_) => const LevelSelectScreen(),
            );
          case AppRoutes.calibration:
            final entry = settings.arguments as LevelEntry;
            return MaterialPageRoute<void>(
              builder: (_) => CalibrationScreen(entry: entry),
            );
          case AppRoutes.game:
            final args = settings.arguments as GameLaunchArgs;
            return MaterialPageRoute<void>(
              builder: (_) => GameScreen(launchArgs: args),
            );
          case AppRoutes.results:
            final result = settings.arguments as RunResult;
            return MaterialPageRoute<void>(
              builder: (_) => ResultsScreen(result: result),
            );
          case AppRoutes.settings:
            return MaterialPageRoute<void>(
              builder: (_) => const SettingsScreen(),
            );
          case AppRoutes.levelMaker:
            return MaterialPageRoute<void>(
              builder: (_) => const LevelMakerScreen(),
            );
          case AppRoutes.customSprites:
            return MaterialPageRoute<void>(
              builder: (_) => const CustomSpritesScreen(),
            );
          default:
            return MaterialPageRoute<void>(
              builder: (_) => const MainMenuScreen(),
            );
        }
      },
    );
  }
}
