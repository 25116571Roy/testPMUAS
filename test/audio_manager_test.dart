import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/app/app.dart';
import 'package:pm_uas/data/level_catalog.dart';
import 'package:pm_uas/models/player_settings.dart';
import 'package:pm_uas/providers/app_state_provider.dart';
import 'package:pm_uas/repositories/custom_sprite_repository_impl.dart';
import 'package:pm_uas/repositories/progress_repository_impl.dart';
import 'package:pm_uas/repositories/settings_repository_impl.dart';
import 'package:pm_uas/screens/calibration_screen.dart';
import 'package:pm_uas/screens/game_screen.dart';
import 'package:pm_uas/screens/settings_screen.dart';
import 'package:pm_uas/services/audio_manager.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAudioBackend implements AudioBackend {
  final List<String> log = [];
  String? currentBgmPath;
  double currentBgmVolume = 0.0;
  bool isPaused = false;
  bool isStopped = false;

  @override
  Future<void> playBgm(String relativeAssetPath, double volume) async {
    currentBgmPath = relativeAssetPath;
    currentBgmVolume = volume;
    isPaused = false;
    isStopped = false;
    log.add('playBgm:$relativeAssetPath@${volume.toStringAsFixed(2)}');
  }

  @override
  Future<void> setBgmVolume(double volume) async {
    currentBgmVolume = volume;
    log.add('setBgmVolume:${volume.toStringAsFixed(2)}');
  }

  @override
  Future<void> pauseBgm() async {
    isPaused = true;
    log.add('pauseBgm');
  }

  @override
  Future<void> resumeBgm() async {
    isPaused = false;
    log.add('resumeBgm');
  }

  @override
  Future<void> stopBgm() async {
    isStopped = true;
    currentBgmPath = null;
    log.add('stopBgm');
  }

  @override
  Future<void> playSfx(String relativeAssetPath, double volume) async {
    log.add('playSfx:$relativeAssetPath@${volume.toStringAsFixed(2)}');
  }

  @override
  Future<void> dispose() async {
    log.add('dispose');
  }
}

void main() {
  group('AudioManager BGM & SFX unit tests', () {
    test('avoids restarting mainMenu across repeated menu calls and transitions cleanly', () async {
      final backend = _FakeAudioBackend();
      final audio = AudioManager(
        backend: backend,
        loadAvailableAssets: () async => {
          'assets/audio/bgm_main_menu.ogg',
          'assets/audio/bgm_run1.ogg',
          'assets/audio/bgm_run2.ogg',
          'assets/audio/win.ogg',
        },
      );

      await audio.applySettings(const PlayerSettings(bgmVolume: 0.6, sfxVolume: 0.8));
      await audio.setBgmTrack(BgmTrack.mainMenu);
      await audio.setBgmTrack(BgmTrack.mainMenu); // same track: should not restart
      await audio.setBgmTrack(BgmTrack.run1);
      await audio.setBgmTrack(BgmTrack.run2);
      await audio.setBgmTrack(BgmTrack.none);

      expect(
        backend.log,
        [
          'playBgm:audio/bgm_main_menu.ogg@0.60',
          'playBgm:audio/bgm_run1.ogg@0.60',
          'playBgm:audio/bgm_run2.ogg@0.60',
          'stopBgm',
        ],
      );
    });

    test('ducks BGM on pause overlay, pauses on background, and toggles live via settings', () async {
      final backend = _FakeAudioBackend();
      final audio = AudioManager(
        backend: backend,
        loadAvailableAssets: () async => {
          'assets/audio/bgm_run1.ogg',
        },
      );

      await audio.applySettings(const PlayerSettings(bgmEnabled: true, bgmVolume: 1.0));
      await audio.setBgmTrack(BgmTrack.run1);
      expect(backend.currentBgmVolume, closeTo(1.0, 1e-6));

      await audio.setGamePaused(true);
      expect(backend.currentBgmVolume, closeTo(0.28, 1e-6));

      await audio.setGamePaused(false);
      expect(backend.currentBgmVolume, closeTo(1.0, 1e-6));

      await audio.setLifecycleActive(false);
      expect(backend.isPaused, isTrue);

      await audio.setLifecycleActive(true);
      expect(backend.isPaused, isFalse);

      await audio.applySettings(const PlayerSettings(bgmEnabled: false, bgmVolume: 1.0));
      expect(backend.isPaused, isTrue);

      await audio.applySettings(const PlayerSettings(bgmEnabled: true, bgmVolume: 0.5));
      expect(backend.isPaused, isFalse);
      expect(backend.currentBgmVolume, closeTo(0.5, 1e-6));
    });

    test('plays victory win.ogg and safely skips optional unpopulated SFX until dropped in', () async {
      final backend = _FakeAudioBackend();
      final assets = <String>{
        'assets/audio/win.ogg',
      };
      final audio = AudioManager(
        backend: backend,
        loadAvailableAssets: () async => Set<String>.from(assets),
      );

      await audio.applySettings(const PlayerSettings(soundEnabled: true, sfxVolume: 0.75));
      await audio.playSfx('victory');
      await audio.playSfx('plate'); // not yet present in assets/audio/
      await audio.playSfx('dice'); // not yet present in assets/audio/

      expect(backend.log, ['playSfx:audio/win.ogg@0.75']);

      // Respects SFX mute
      await audio.applySettings(const PlayerSettings(soundEnabled: false, sfxVolume: 0.75));
      await audio.playSfx('victory');
      expect(backend.log.length, 1);
    });
  });

  group('Audio UI integration', () {
    Future<AppStateProvider> makeProvider(_FakeAudioBackend backend) async {
      SharedPreferences.setMockInitialValues({});
      final audio = AudioManager(
        backend: backend,
        loadAvailableAssets: () async => {
          'assets/audio/bgm_main_menu.ogg',
          'assets/audio/bgm_run1.ogg',
          'assets/audio/bgm_run2.ogg',
          'assets/audio/win.ogg',
        },
      );
      final provider = AppStateProvider(
        settingsRepository: SettingsRepositoryImpl(),
        progressRepository: ProgressRepositoryImpl(),
        customSpriteRepository: CustomSpriteRepositoryImpl(),
        audioManager: audio,
      );
      await provider.load();
      return provider;
    }

    testWidgets('LoopDiceMazeApp keeps bgm_main_menu across Settings without restarting',
        (tester) async {
      final backend = _FakeAudioBackend();
      final appState = await makeProvider(backend);

      await tester.pumpWidget(
        Material(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(800, 900)),
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      );

      await tester.pumpWidget(
        AppStateProviderScope(
          provider: appState,
          child: const LoopDiceMazeApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(backend.currentBgmPath, 'audio/bgm_main_menu.ogg');
      expect(
        backend.log.where((e) => e.startsWith('playBgm:audio/bgm_main_menu.ogg')).length,
        1,
      );

      await tester.ensureVisible(find.text('SETTINGS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SETTINGS'));
      await tester.pumpAndSettle();

      expect(find.text('BACKGROUND MUSIC (BGM)'), findsOneWidget);
      expect(find.text('SOUND EFFECTS (SFX)'), findsOneWidget);
      // Still 1 start — seamless playback across menu navigation!
      expect(
        backend.log.where((e) => e.startsWith('playBgm:audio/bgm_main_menu.ogg')).length,
        1,
      );
    });

    testWidgets('SettingsScreen toggles BGM & SFX independently', (tester) async {
      final backend = _FakeAudioBackend();
      final appState = await makeProvider(backend);
      await appState.audio.setBgmTrack(BgmTrack.mainMenu);

      await tester.pumpWidget(
        AppStateProviderScope(
          provider: appState,
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final bgmSwitch = find.widgetWithText(SwitchListTile, 'BACKGROUND MUSIC (BGM)');
      await tester.ensureVisible(bgmSwitch);
      await tester.tap(bgmSwitch);
      await tester.pump();
      expect(appState.settings.bgmEnabled, isFalse);
      expect(backend.isPaused, isTrue);

      final sfxSwitch = find.widgetWithText(SwitchListTile, 'SOUND EFFECTS (SFX)');
      await tester.ensureVisible(sfxSwitch);
      await tester.tap(sfxSwitch);
      await tester.pump();
      expect(appState.settings.soundEnabled, isFalse);
    });

    testWidgets('GameScreen starts bgm_run1 and exposes BGM/SFX mute controls in Pause overlay',
        (tester) async {
      final backend = _FakeAudioBackend();
      final appState = await makeProvider(backend);

      await tester.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        AppStateProviderScope(
          provider: appState,
          child: MaterialApp(
            home: GameScreen(
              launchArgs: GameLaunchArgs(entry: LevelCatalog.entries[0]),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));

      expect(backend.currentBgmPath, 'audio/bgm_run1.ogg');

      await tester.tap(find.byTooltip('Pause'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('AUDIO'), findsOneWidget);
      expect(find.text('BGM: ON'), findsOneWidget);
      expect(find.text('SFX: ON'), findsOneWidget);

      await tester.ensureVisible(find.text('BGM: ON'));
      await tester.tap(find.text('BGM: ON'));
      await tester.pump();
      expect(find.text('BGM: OFF'), findsOneWidget);
      expect(appState.settings.bgmEnabled, isFalse);
    });
  });
}

class AppStateProviderScope extends StatelessWidget {
  const AppStateProviderScope({
    super.key,
    required this.provider,
    required this.child,
  });

  final AppStateProvider provider;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppStateProvider>.value(
      value: provider,
      child: child,
    );
  }
}
