import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../mechanics/dice_effect.dart';
import 'level_definition.dart';
import 'maze_map.dart';
import 'tile.dart';

/// Loads [LevelDefinition] instances from JSON data or Flutter assets.
class LevelLoader {
  LevelLoader._();

  static final Map<String, String> _rawAssetCache = {};

  static Future<LevelDefinition> loadFromAsset(String assetPath) async {
    final raw =
        _rawAssetCache[assetPath] ??= await rootBundle.loadString(assetPath);
    return fromJsonString(raw);
  }

  static LevelDefinition fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Level JSON root must be an object');
    }
    return fromJson(decoded);
  }

  static LevelDefinition fromJson(Map<String, dynamic> json) {
    final rowsRaw = json['grid'];
    final isLegacyHtml = json['format']?.toString() == 'loop-dice-maze';
    final MazeMap mazeMap;
    if (rowsRaw is List && rowsRaw.isNotEmpty) {
      mazeMap = MazeMap.fromAsciiRows(rowsRaw.map((e) => e.toString()).toList());
    } else {
      final w = (json['width'] as num?)?.toInt().clamp(4, 200) ?? 12;
      final h = (json['height'] as num?)?.toInt().clamp(4, 200) ?? 16;
      mazeMap = MazeMap(
        width: w,
        height: h,
        tiles: List.generate(h, (_) => List.filled(w, TileType.floor)),
      );
    }

    final walls = <WallDef>[];
    final pits = <PitDef>[];
    MazeRect? spawnRect;
    MazeRect? exitRect;

    // Extract base tiles from MazeMap grid.
    for (var y = 0; y < mazeMap.height; y++) {
      for (var x = 0; x < mazeMap.width; x++) {
        final t = mazeMap.tileAt(x, y);
        final rect = MazeRect(x.toDouble(), y.toDouble(), 1.0, 1.0);
        switch (t) {
          case TileType.wall:
            walls.add(WallDef(id: 'grid_wall_${x}_$y', rect: rect));
          case TileType.pit:
            pits.add(PitDef(id: 'grid_pit_${x}_$y', rect: rect));
          case TileType.spawn:
            spawnRect ??= rect;
          case TileType.exit:
            exitRect ??= rect;
          case TileType.floor:
          case TileType.plate:
          case TileType.door:
          case TileType.hazard:
            break;
        }
      }
    }

    final plates = <PressurePlateDef>[];
    final doors = <DoorDef>[];
    final movingWalls = <MovingWallDef>[];
    final spikes = <SpikeDef>[];
    final tripwires = <TripwireDef>[];
    final arrows = <ArrowTileDef>[];
    final checkpoints = <CheckpointDef>[];
    final diceTiles = <DiceTileDef>[];

    final objectsRaw = json['objects'];
    if (objectsRaw is List) {
      var autoIdx = 1;
      for (final item in objectsRaw) {
        if (item is! Map<String, dynamic>) continue;
        final type = item['type']?.toString() ?? '';
        final id = item['id']?.toString() ?? '${type}_${autoIdx++}';
        final rect = MazeRect.fromJson(item);
        final props = (item['props'] as Map<String, dynamic>?) ?? const {};
        final runAvail = RunAvailability.fromName(props['runMode']?.toString());

        switch (type) {
          case 'spawn':
            spawnRect = rect;
          case 'exit':
            exitRect = rect;
          case 'wall':
          case 'barrier':
            walls.add(WallDef(
              id: id,
              rect: rect,
              phaseCompatible: props['phase'] == true || type == 'barrier',
              bouncy: props['bouncy'] == true,
              isBarrier: type == 'barrier',
              runAvailability: runAvail,
            ));
          case 'pit':
            pits.add(PitDef(id: id, rect: rect, runAvailability: runAvail));
          case 'plate':
            final targetsRaw = props['targets'];
            final targets = targetsRaw is List
                ? targetsRaw.map((e) => e.toString()).toList()
                : const <String>[];
            final effectDur =
                (props['effectDuration'] as num?)?.toDouble() ?? 0.0;
            final durModeStr = props['durationMode']?.toString();
            final durMode = switch (durModeStr) {
              'whileHeld' => PlateDurationMode.whileHeld,
              'timed' => PlateDurationMode.timed,
              'permanent' => PlateDurationMode.permanent,
              'semiPermanent' ||
              'perPress' ||
              'step' ||
              'repeatable' =>
                PlateDurationMode.semiPermanent,
              _ => effectDur > 0.0
                  ? PlateDurationMode.timed
                  : PlateDurationMode.whileHeld,
            };
            final actionStr = props['targetAction']?.toString();
            final targetAction = actionStr == 'rotateArrow'
                ? PlateTargetAction.rotateArrow
                : PlateTargetAction.disable;
            plates.add(PressurePlateDef(
              id: id,
              rect: rect,
              minWeight: (props['minWeight'] as num?)?.toDouble() ?? 1.0,
              requiredDwellSeconds:
                  (props['requiredDwell'] as num?)?.toDouble() ?? 0.0,
              activationDelaySeconds:
                  (props['activationDelay'] as num?)?.toDouble() ?? 0.0,
              linkedTargetIds: List.unmodifiable(targets),
              durationMode: durMode,
              targetAction: targetAction,
              arrowRotationDelta:
                  (props['arrowRotationDelta'] as num?)?.toDouble() ?? 90.0,
              effectDurationSeconds: effectDur,
              refreshWhileOccupied: props['refreshOnStay'] as bool? ?? true,
              endOnRelease: props['endOnRelease'] == true,
              label: props['label']?.toString(),
              runAvailability: runAvail,
            ));
          case 'door':
            final linkedRaw = props['plates'];
            final linked = linkedRaw is List
                ? linkedRaw.map((e) => e.toString()).toList()
                : <String>[];
            final logicRaw = props['logic']?.toString().toLowerCase();
            doors.add(DoorDef(
              id: id,
              rect: rect,
              linkedPlateIds: List.unmodifiable(linked),
              logicMode:
                  logicRaw == 'or' ? PlateLogicMode.or : PlateLogicMode.and,
              phaseCompatible: props['phase'] == true,
              openInRun1: props['openInRun1'] == true,
              runAvailability: runAvail,
            ));
          case 'mwall':
            final baseSpeed = (props['speed'] as num?)?.toDouble() ?? 2.0;
            final basePause = (props['pause'] as num?)?.toDouble() ?? 0.5;
            final baseStrength = (props['strength'] as num?)?.toDouble() ?? 1.5;
            final wpList = <MovingWallWaypoint>[];
            final wpRaw = props['waypoints'];
            if (wpRaw is List) {
              for (final item in wpRaw) {
                if (item is Map) {
                  wpList.add(MovingWallWaypoint(
                    x: (item['x'] as num?)?.toDouble() ?? rect.x,
                    y: (item['y'] as num?)?.toDouble() ?? rect.y,
                    speed: (item['speed'] as num?)?.toDouble() ?? baseSpeed,
                    pause: (item['pause'] as num?)?.toDouble() ?? basePause,
                    strength:
                        (item['strength'] as num?)?.toDouble() ?? baseStrength,
                  ));
                }
              }
            }
            final loopStr = props['loopMode']?.toString();
            final loopMode = loopStr == 'loop'
                ? MovingWallLoopMode.loop
                : MovingWallLoopMode.pingPong;
            final firstToX = wpList.isNotEmpty
                ? wpList.first.x
                : ((props['toX'] as num?)?.toDouble() ?? rect.x);
            final firstToY = wpList.isNotEmpty
                ? wpList.first.y
                : ((props['toY'] as num?)?.toDouble() ?? rect.y);
            movingWalls.add(MovingWallDef(
              id: id,
              rect: rect,
              toX: firstToX,
              toY: firstToY,
              speed: baseSpeed,
              duration: (props['duration'] as num?)?.toDouble() ?? 0.0,
              pause: basePause,
              strength: baseStrength,
              waypoints: List.unmodifiable(wpList),
              loopMode: loopMode,
              attachable: props['attachable'] as bool? ?? true,
              phaseCompatible: props['phase'] == true,
              bouncy: props['bouncy'] as bool? ?? true,
              runAvailability: runAvail,
            ));
          case 'spike':
            spikes.add(SpikeDef(
              id: id,
              rect: rect,
              parentWallId: props['parentWallId']?.toString(),
              offsetX: (props['offsetX'] as num?)?.toDouble() ?? 0.0,
              offsetY: (props['offsetY'] as num?)?.toDouble() ?? 0.0,
              runAvailability: runAvail,
            ));
          case 'tripwire':
            final actionStr = props['action']?.toString() ?? 'reset';
            tripwires.add(TripwireDef(
              id: id,
              rect: rect,
              action: actionStr == 'door'
                  ? TripwireAction.openDoor
                  : TripwireAction.reset,
              targetDoorId: props['target']?.toString() ?? '',
              openDuration: (props['duration'] as num?)?.toDouble() ?? 0.0,
              lowSensor: props['lowSensor'] == true,
              runAvailability: runAvail,
            ));
          case 'arrow':
            arrows.add(ArrowTileDef(
              id: id,
              rect: rect,
              angleDegrees: props['angle'] is num
                  ? (props['angle'] as num).toDouble()
                  : ArrowTileDef.parseDirection(props['dir']?.toString()),
              force: (props['force'] as num?)?.toDouble() ?? 30.0,
              runAvailability: runAvail,
            ));
          case 'checkpoint':
            checkpoints.add(
              CheckpointDef(id: id, rect: rect, runAvailability: runAvail),
            );
          case 'dice':
          case 'diceTile':
          case 'dice_tile':
          case 'trigger':
            var eff = DiceEffect.fromName(props['effect']?.toString());
            if (eff == DiceEffect.none && props['face'] is num) {
              eff = DiceEffect.fromFace((props['face'] as num).toInt());
            }
            if (eff == DiceEffect.none) {
              eff = DiceEffect.sticky;
            }
            diceTiles.add(
              DiceTileDef(
                id: id,
                rect: rect,
                effect: eff,
                triggerOnce: props['once'] as bool? ?? true,
                runAvailability: runAvail,
              ),
            );
        }
      }
    }

    final allowedRaw = json['allowedDiceFaces'];
    final allowedFaces = <DiceEffect>[];
    if (allowedRaw is List && allowedRaw.isNotEmpty) {
      for (final item in allowedRaw) {
        final eff = item is num
            ? DiceEffect.fromFace(item.toInt())
            : DiceEffect.fromName(item?.toString());
        if (eff != DiceEffect.none && !allowedFaces.contains(eff)) {
          allowedFaces.add(eff);
        }
      }
    }

    final hintsRaw = json['tutorialHints'];
    final hints = hintsRaw is List
        ? hintsRaw.map((e) => e.toString()).toList()
        : const <String>[];

    final rawName = json['name']?.toString() ?? 'Untitled Chamber';
    final rawId = json['id']?.toString() ??
        (isLegacyHtml
            ? rawName
                .toLowerCase()
                .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
                .replaceAll(RegExp(r'^_+|_+$'), '')
            : 'level_custom');

    return LevelDefinition(
      id: rawId.isEmpty ? 'level_custom' : rawId,
      order: (json['order'] as num?)?.toInt() ?? 1,
      name: rawName,
      subtitle: json['subtitle']?.toString() ??
          (isLegacyHtml ? 'Imported from HTML Sandbox' : ''),
      mazeMap: mazeMap,
      spawnRect: spawnRect ?? const MazeRect(1, 1, 1, 1),
      exitRect: exitRect ??
          MazeRect(
            (mazeMap.width - 2).toDouble(),
            (mazeMap.height - 2).toDouble(),
            1,
            1,
          ),
      walls: List.unmodifiable(walls),
      pits: List.unmodifiable(pits),
      plates: List.unmodifiable(plates),
      doors: List.unmodifiable(doors),
      movingWalls: List.unmodifiable(movingWalls),
      spikes: List.unmodifiable(spikes),
      tripwires: List.unmodifiable(tripwires),
      arrows: List.unmodifiable(arrows),
      checkpoints: List.unmodifiable(checkpoints),
      diceTiles: List.unmodifiable(diceTiles),
      startingBallType:
          DiceEffect.fromName(json['startingBallType']?.toString()),
      dicePlacementPoolSize:
          (json['dicePlacementPoolSize'] as num?)?.toInt() ?? 4,
      allowedDiceFaces: allowedFaces.isNotEmpty
          ? List.unmodifiable(allowedFaces)
          : DiceEffect.allFaces,
      allowMultipleDiceOnTile: json['allowMultipleDiceOnTile'] == true,
      tutorialHints: List.unmodifiable(hints),
    );
  }
}
