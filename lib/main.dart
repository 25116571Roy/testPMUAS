import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app/app.dart';
import 'config/dependency_injector.dart';
import 'providers/app_state_provider.dart';

/// Application entry point (MP-PM-04 ChangeNotifierProvider & MP-PM-06 DI).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  final injector = DependencyInjector();
  final appState = injector.createAppStateProvider();
  await appState.load();

  runApp(
    ChangeNotifierProvider<AppStateProvider>.value(
      value: appState,
      child: const LoopDiceMazeApp(),
    ),
  );
}
