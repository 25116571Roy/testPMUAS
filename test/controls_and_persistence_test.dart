import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/game/input/joystick_input.dart';
import 'package:pm_uas/game/input/tilt_input.dart';
import 'package:pm_uas/models/player_settings.dart';
import 'package:pm_uas/repositories/progress_repository_impl.dart';
import 'package:pm_uas/repositories/settings_repository_impl.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('TiltInput', () {
    test('calibrates neutral offset, applies dead zone and sensitivity', () async {
      final controller = StreamController<AccelerometerEvent>();
      final tilt = TiltInput(
        eventStream: controller.stream,
        sensitivity: 1.5,
        deadZone: 0.1,
      );
      tilt.start();

      controller.add(AccelerometerEvent(0.5, -1.0, 9.8, DateTime.now()));
      await Future<void>.delayed(Duration.zero);
      tilt.calibrateNeutral();
      expect(tilt.currentInput.isZero, isTrue);

      controller.add(AccelerometerEvent(0.55, -1.02, 9.8, DateTime.now()));
      await Future<void>.delayed(Duration.zero);
      expect(tilt.currentInput.isZero, isTrue);

      controller.add(AccelerometerEvent(-2.0, -1.0, 9.8, DateTime.now()));
      await Future<void>.delayed(Duration.zero);
      expect(tilt.currentInput.dx, greaterThan(0.5));
      expect(tilt.currentInput.magnitude, lessThanOrEqualTo(1.0));

      tilt.dispose();
      await controller.close();
    });

    test('handles sensor stream errors gracefully without crashing', () async {
      final controller = StreamController<AccelerometerEvent>();
      final tilt = TiltInput(eventStream: controller.stream);
      tilt.start();

      controller.addError(StateError('No accelerometer'));
      await Future<void>.delayed(Duration.zero);

      expect(tilt.sensorAvailable, isFalse);
      expect(tilt.currentInput.isZero, isTrue);

      tilt.dispose();
      await controller.close();
    });
  });

  group('JoystickInput', () {
    test('enforces dead zone, clamps to unit circle, and resets on release', () {
      final joy = JoystickInput(deadZone: 0.15);
      expect(joy.currentInput.isZero, isTrue);

      joy.updateFromOffset(2, 0, 50);
      expect(joy.currentInput.isZero, isTrue);

      joy.updateFromOffset(100, 0, 50);
      expect(joy.currentInput.dx, closeTo(1.0, 1e-6));
      expect(joy.currentInput.dy, closeTo(0.0, 1e-6));

      joy.reset();
      expect(joy.currentInput.isZero, isTrue);
    });
  });

  group('Repository implementations', () {
    test('SettingsRepositoryImpl saves and loads PlayerSettings including subject', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = SettingsRepositoryImpl();
      const custom = PlayerSettings(
        subjectName: 'Echo-9',
        subjectTag: 'CELLAR-B',
        controlMode: ControlMode.joystick,
        tiltSensitivity: 1.8,
        tiltDeadZone: 0.14,
        bgmEnabled: false,
        soundEnabled: false,
        bgmVolume: 0.35,
        sfxVolume: 0.70,
        vibrationEnabled: true,
      );
      expect(await repo.save(custom), isTrue);
      final loaded = await repo.load();
      expect(loaded, custom);
    });

    test('ProgressRepositoryImpl unlocks levels and preserves fastest best time', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = ProgressRepositoryImpl();

      var prog = await repo.load();
      expect(prog.highestUnlockedLevel, 1);

      prog = prog.recordCompletion(
        levelId: 'level_1_tutorial',
        levelOrder: 1,
        totalTimeMs: 12500,
        totalLevels: 3,
      );
      expect(prog.highestUnlockedLevel, 2);
      expect(prog.bestTimeFor('level_1_tutorial'), 12500);

      prog = prog.recordCompletion(
        levelId: 'level_1_tutorial',
        levelOrder: 1,
        totalTimeMs: 19000,
        totalLevels: 3,
      );
      expect(prog.bestTimeFor('level_1_tutorial'), 12500);

      await repo.save(prog);
      final reloaded = await ProgressRepositoryImpl().load();
      expect(reloaded.highestUnlockedLevel, 2);
      expect(reloaded.bestTimeFor('level_1_tutorial'), 12500);
    });
  });
}
