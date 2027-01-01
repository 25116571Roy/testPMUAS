import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:pm_uas/app/routes.dart';
import 'package:pm_uas/config/dependency_injector.dart';
import 'package:pm_uas/game/game_controller.dart';
import 'package:pm_uas/game/game_renderer.dart';
import 'package:pm_uas/game/maze/level_serializer.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';
import 'package:pm_uas/game/sprite_atlas.dart';
import 'package:pm_uas/models/custom_sprite_pack.dart';
import 'package:pm_uas/providers/app_state_provider.dart';
import 'package:pm_uas/repositories/custom_sprite_repository_impl.dart';
import 'package:pm_uas/screens/custom_sprites_screen.dart';
import 'package:pm_uas/screens/main_menu_screen.dart';
import 'package:pm_uas/services/camera_sprite_service.dart';
import 'package:pm_uas/utils/device_permissions.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Uint8List> _makeSolidPng(int width, int height, Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = color,
  );
  final picture = recorder.endRecording();
  final img = await picture.toImage(width, height);
  picture.dispose();
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CustomSpritePack & Repository', () {
    test('CustomSpritePack immutably updates slots, enable toggle, and clear', () {
      var pack = CustomSpritePack();
      expect(pack.hasAnyCustom, isFalse);
      expect(pack.effectiveOverrides, isEmpty);

      pack = pack.withSlot(SpriteAssetPaths.actorBallSticky, '/tmp/sticky.png');
      expect(pack.customCount, 1);
      expect(pack.effectiveOverrides[SpriteAssetPaths.actorBallSticky], '/tmp/sticky.png');

      pack = pack.withEnabled(false);
      expect(pack.effectiveOverrides, isEmpty);
      expect(pack.hasAnyCustom, isTrue);

      pack = pack.withEnabled(true).withoutSlot(SpriteAssetPaths.actorBallSticky);
      expect(pack.hasAnyCustom, isFalse);
    });

    test('CustomSpriteRepositoryImpl persists and clears pack in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = CustomSpriteRepositoryImpl();

      final saved = CustomSpritePack(
        customPaths: {
          SpriteAssetPaths.actorBallNormal: '/tmp/nrm.png',
          SpriteAssetPaths.tileMovingWall: '/tmp/mwall.png',
        },
        enabled: false,
      );
      expect(await repo.save(saved), isTrue);

      final loaded = await repo.load();
      expect(loaded, saved);

      expect(await repo.clear(), isTrue);
      final afterClear = await repo.load();
      expect(afterClear.hasAnyCustom, isFalse);
    });
  });

  group('DevicePermissionHelper (MP-PM-10 least privilege)', () {
    test('maps granted, denied, and permanentlyDenied statuses cleanly on Android', () async {
      final granted = DevicePermissionHelper(
        platformOverride: TargetPlatform.android,
        requestCamera: () async => PermissionStatus.granted,
        requestPhotos: () async => PermissionStatus.limited,
        requestStorage: () async => PermissionStatus.denied,
      );
      expect(await granted.requestCameraPermission(), DevicePermissionResult.granted);
      expect(await granted.requestGalleryPermission(), DevicePermissionResult.granted);

      final denied = DevicePermissionHelper(
        platformOverride: TargetPlatform.android,
        requestCamera: () async => PermissionStatus.denied,
        requestPhotos: () async => PermissionStatus.denied,
        requestStorage: () async => PermissionStatus.denied,
      );
      expect(await denied.requestCameraPermission(), DevicePermissionResult.denied);
      expect(await denied.requestGalleryPermission(), DevicePermissionResult.denied);

      var settingsOpened = false;
      final permDenied = DevicePermissionHelper(
        platformOverride: TargetPlatform.android,
        requestCamera: () async => PermissionStatus.permanentlyDenied,
        requestPhotos: () async => PermissionStatus.permanentlyDenied,
        openSettings: () async {
          settingsOpened = true;
          return true;
        },
      );
      expect(
        await permDenied.requestCameraPermission(),
        DevicePermissionResult.permanentlyDenied,
      );
      expect(
        await permDenied.requestGalleryPermission(),
        DevicePermissionResult.permanentlyDenied,
      );
      expect(await permDenied.openDeviceAppSettings(), isTrue);
      expect(settingsOpened, isTrue);
    });
  });

  group('CameraSpriteService & SpriteAtlas custom overrides', () {
    test('center-crops rectangular photo to 128x128 PNG and loads via SpriteAtlas', () async {
      final tempDir = await Directory.systemTemp.createTemp('custom_sprite_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final rectPng = await _makeSolidPng(240, 140, Colors.deepOrange);
      final service = CameraSpriteService(
        storageDirectoryOverride: tempDir.path,
        customBytePicker: (_) async => rectPng,
      );

      final slot = SpriteSlotCatalog.byPath[SpriteAssetPaths.actorBallNormal]!;
      final savedPath = await service.captureAndProcessSprite(
        slot: slot,
        source: ImageSource.camera,
      );
      expect(savedPath, isNotNull);
      expect(File(savedPath!).existsSync(), isTrue);

      final codec = await ui.instantiateImageCodec(File(savedPath).readAsBytesSync());
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 128);
      expect(frame.image.height, 128);
      frame.image.dispose();
      codec.dispose();

      // Verify SpriteAtlas loads the custom override and falls back safely for missing paths
      final atlas = await SpriteAtlas.loadAll(
        customPaths: {
          SpriteAssetPaths.actorBallNormal: savedPath,
          SpriteAssetPaths.tileWall: '${tempDir.path}/does_not_exist.png',
        },
      );
      expect(atlas.isCustom(SpriteAssetPaths.actorBallNormal), isTrue);
      expect(atlas.isBallCustom(DiceEffect.none), isTrue);
      expect(atlas.isCustom(SpriteAssetPaths.tileWall), isFalse);
      expect(atlas[SpriteAssetPaths.tileWall], isNotNull);

      // Verify GameRenderer paints circular custom ball without error
      final ctrl = GameController(level: LevelSerializer.blankTemplate());
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      GameRenderer(controller: ctrl, sprites: atlas)
          .paint(canvas, const Size(420, 420));
      final pic = recorder.endRecording();
      pic.dispose();
      atlas.dispose();
      ctrl.dispose();
    });

    test('returns null cleanly when user cancels camera or gallery picker', () async {
      final service = CameraSpriteService(customBytePicker: (_) async => null);
      final res = await service.captureAndProcessSprite(
        slot: SpriteSlotCatalog.all.first,
        source: ImageSource.gallery,
      );
      expect(res, isNull);
    });
  });

  group('CustomSpritesScreen UI & Permission flows', () {
    testWidgets('handles denied & permanently denied permissions, saves camera sprite, previews, and reverts',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final appState = DependencyInjector().createAppStateProvider();
      await appState.load();

      final tempDir = Directory.systemTemp.createTempSync('custom_sprite_ui_');
      addTearDown(() {
        try {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        } catch (_) {}
      });

      final samplePng = await tester.runAsync(() => _makeSolidPng(160, 160, Colors.teal));
      final prewrittenPath = '${tempDir.path}${Platform.pathSeparator}cam_ball.png';
      File(prewrittenPath).writeAsBytesSync(samplePng!);
      var camStatus = PermissionStatus.denied;
      var openedAppSettings = false;

      final permHelper = DevicePermissionHelper(
        platformOverride: TargetPlatform.android,
        requestCamera: () async => camStatus,
        requestPhotos: () async => PermissionStatus.granted,
        openSettings: () async {
          openedAppSettings = true;
          return true;
        },
      );
      final cameraService = CameraSpriteService(
        customBytePicker: (_) async => samplePng,
        normalizeTo128Square: false,
        customSaveHandler: (_, _) async => prewrittenPath,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: MaterialApp(
            home: CustomSpritesScreen(
              cameraService: cameraService,
              permissionHelper: permHelper,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('CUSTOM SPRITES'), findsOneWidget);
      expect(find.text('Normal Ball'), findsOneWidget);

      // 1. Denied camera shows friendly SnackBar
      await tester.tap(find.text('CAMERA / GALLERY').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take Photo (Live Camera)'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Camera permission denied'),
        findsOneWidget,
      );

      // 2. Permanently denied offers Open Settings dialog
      camStatus = PermissionStatus.permanentlyDenied;
      await tester.tap(find.text('CAMERA / GALLERY').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take Photo (Live Camera)'));
      await tester.pumpAndSettle();
      expect(find.text('Camera PERMISSION REQUIRED'), findsOneWidget);
      await tester.tap(find.text('OPEN SETTINGS'));
      await tester.pumpAndSettle();
      expect(openedAppSettings, isTrue);

      // 3. Granted camera captures, saves, and activates custom sprite
      camStatus = PermissionStatus.granted;
      await tester.tap(find.text('CAMERA / GALLERY').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take Photo (Live Camera)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(appState.customSprites.customCount, 1);
      expect(find.text('CUSTOM'), findsOneWidget);
      expect(find.text('REVERT ALL'), findsOneWidget);

      // 4. Switch categories cleanly (Tiles -> Puzzle Objects -> Balls & Ghost)
      await tester.tap(find.textContaining('Tiles'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Solid Wall'), findsOneWidget);
      await tester.tap(find.textContaining('Puzzle Objects'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Moving Wall'), findsOneWidget);
      await tester.tap(find.textContaining('Balls & Ghost'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // 5. Revert single slot back to original
      await tester.tap(find.byTooltip('Revert to Original'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(appState.customSprites.hasAnyCustom, isFalse);
      expect(find.text('CUSTOM'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MainMenu navigates to CustomSpritesScreen via Provider', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final appState = DependencyInjector().createAppStateProvider();
      await appState.load();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: MaterialApp(
            routes: {
              AppRoutes.customSprites: (_) => const CustomSpritesScreen(),
            },
            home: const MainMenuScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('CUSTOM SPRITES'));
      await tester.tap(find.text('CUSTOM SPRITES'));
      await tester.pumpAndSettle();
      expect(find.byType(CustomSpritesScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
