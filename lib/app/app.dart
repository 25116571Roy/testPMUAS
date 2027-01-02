import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../data/level_catalog.dart';
import '../models/run_result.dart';
import '../providers/app_state_provider.dart';
import '../screens/calibration_screen.dart';
import '../screens/custom_sprites_screen.dart';
import '../screens/game_screen.dart';
import '../screens/level_maker_screen.dart';
import '../screens/level_select_screen.dart';
import '../screens/main_menu_screen.dart';
import '../screens/results_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/subject_profile_screen.dart';
import '../services/audio_manager.dart';
import 'routes.dart';
import 'theme.dart';

/// Root MaterialApp configured with retro theme, named routes, and global BGM/lifecycle sync.
class LoopDiceMazeApp extends StatefulWidget {
  const LoopDiceMazeApp({super.key});

  @override
  State<LoopDiceMazeApp> createState() => _LoopDiceMazeAppState();
}

class _LoopDiceMazeAppState extends State<LoopDiceMazeApp>
    with WidgetsBindingObserver {
  late final _AudioRouteObserver _routeObserver;
  AudioManager? _audio;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _routeObserver = _AudioRouteObserver(onRouteActive: _handleActiveRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<AppStateProvider>();
      _audio = provider.audio;
      provider.audio.applySettings(provider.settings);
      provider.audio.setBgmTrack(BgmTrack.mainMenu);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      _audio = context.read<AppStateProvider>().audio;
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final audio = _audio;
    if (audio == null) return;
    if (state == AppLifecycleState.resumed) {
      audio.setLifecycleActive(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      audio.setLifecycleActive(false);
    }
  }

  void _handleActiveRoute(String? routeName) {
    final audio = _audio;
    if (audio == null) return;
    if (routeName == AppRoutes.game) {
      // GameScreen drives BgmTrack.run1 / BgmTrack.run2 and pause ducking.
      return;
    }
    audio.setGamePaused(false);
    if (routeName == AppRoutes.results) {
      audio.setBgmTrack(BgmTrack.none);
      return;
    }
    audio.setBgmTrack(BgmTrack.mainMenu);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildTheme(),
      navigatorObservers: [_routeObserver],
      initialRoute: AppRoutes.home,
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case AppRoutes.home:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const MainMenuScreen(),
            );
          case AppRoutes.subjectProfile:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const SubjectProfileScreen(),
            );
          case AppRoutes.levelSelect:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const LevelSelectScreen(),
            );
          case AppRoutes.calibration:
            final entry = settings.arguments as LevelEntry;
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => CalibrationScreen(entry: entry),
            );
          case AppRoutes.game:
            final args = settings.arguments as GameLaunchArgs;
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => GameScreen(launchArgs: args),
            );
          case AppRoutes.results:
            final result = settings.arguments as RunResult;
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => ResultsScreen(result: result),
            );
          case AppRoutes.settings:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const SettingsScreen(),
            );
          case AppRoutes.levelMaker:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const LevelMakerScreen(),
            );
          case AppRoutes.customSprites:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const CustomSpritesScreen(),
            );
          default:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const MainMenuScreen(),
            );
        }
      },
    );
  }
}

class _AudioRouteObserver extends NavigatorObserver {
  _AudioRouteObserver({required this.onRouteActive});

  final void Function(String? routeName) onRouteActive;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    onRouteActive(route.settings.name);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    onRouteActive(newRoute?.settings.name);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    onRouteActive(previousRoute?.settings.name);
  }
}
