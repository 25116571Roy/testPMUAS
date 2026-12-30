import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../game/maze/level_definition.dart';
import '../game/maze/level_editor_ops.dart';
import '../game/maze/level_serializer.dart';
import '../game/mechanics/dice_effect.dart';

/// Live inline property inspector for the currently selected Level Maker object.
class LevelInspectorPanel extends StatefulWidget {
  const LevelInspectorPanel({
    super.key,
    required this.level,
    required this.selected,
    required this.onLevelChanged,
    required this.onSelectionRenamed,
    required this.onDeleteSelected,
    this.selectedWaypointIndex,
    this.onSelectWaypoint,
    this.onPickMovingWallEnd,
    this.onStatusMessage,
  });

  final LevelDefinition level;
  final SelectedObjectRef? selected;
  final ValueChanged<LevelDefinition> onLevelChanged;
  final ValueChanged<SelectedObjectRef> onSelectionRenamed;
  final VoidCallback onDeleteSelected;
  final int? selectedWaypointIndex;
  final ValueChanged<int?>? onSelectWaypoint;
  final VoidCallback? onPickMovingWallEnd;
  final ValueChanged<String>? onStatusMessage;

  @override
  State<LevelInspectorPanel> createState() => _LevelInspectorPanelState();
}

class _LevelInspectorPanelState extends State<LevelInspectorPanel> {
  static const _cardinalAngles = <String, double>{
    'right': 0,
    'downright': 45,
    'down': 90,
    'downleft': 135,
    'left': 180,
    'upleft': 225,
    'up': 270,
    'upright': 315,
  };

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    if (sel == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Nothing selected. Use Select / Move and tap an object on the grid.',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            color: AppTheme.textMuted,
          ),
        ),
      );
    }

    final rect = LevelEditorOps.getObjectRect(widget.level, sel);
    if (rect == null) {
      return const SizedBox.shrink();
    }
    final runAvail = _getRunAvailability(widget.level, sel);

    return Column(
      key: ValueKey(
        '${sel.kind.name}_${sel.id}_${rect.x}_${rect.y}_${rect.w}_${rect.h}_${runAvail.name}',
      ),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${sel.kind.name.toUpperCase()} • ${sel.id}',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            fontSize: 12,
            color: AppTheme.amberAccent,
          ),
        ),
        const SizedBox(height: 8),
        _InlineTextField(
          label: 'ID',
          initialValue: sel.id,
          onSubmitted: (raw) {
            final nextId = raw.trim();
            if (nextId.isEmpty ||
                LevelEditorOps.isIdTaken(widget.level, nextId, sel)) {
              widget.onStatusMessage?.call('ID must be unique and non-empty.');
              return;
            }
            if (nextId == sel.id) return;
            _renameObject(sel, nextId);
          },
        ),
        Row(
          children: [
            Expanded(
              child: _InlineNumberField(
                label: 'X',
                value: rect.x,
                onChanged: (v) => widget.onLevelChanged(
                  LevelEditorOps.moveObject(widget.level, sel, v, rect.y),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _InlineNumberField(
                label: 'Y',
                value: rect.y,
                onChanged: (v) => widget.onLevelChanged(
                  LevelEditorOps.moveObject(widget.level, sel, rect.x, v),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _InlineNumberField(
                label: 'W',
                value: rect.w,
                onChanged: (v) => widget.onLevelChanged(
                  LevelEditorOps.resizeObject(widget.level, sel, v, rect.h),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _InlineNumberField(
                label: 'H',
                value: rect.h,
                onChanged: (v) => widget.onLevelChanged(
                  LevelEditorOps.resizeObject(widget.level, sel, rect.w, v),
                ),
              ),
            ),
          ],
        ),
        DropdownButtonFormField<RunAvailability>(
          initialValue: runAvail,
          isExpanded: true,
          dropdownColor: AppTheme.panelDark,
          decoration: const InputDecoration(
            isDense: true,
            labelText: 'Exists In Runs',
            labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 10),
          ),
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            color: AppTheme.textPrimary,
          ),
          items: const [
            DropdownMenuItem(
              value: RunAvailability.both,
              child: Text('Both Runs (Default)'),
            ),
            DropdownMenuItem(
              value: RunAvailability.run1Only,
              child: Text('Run 1 Only'),
            ),
            DropdownMenuItem(
              value: RunAvailability.run2Only,
              child: Text('Run 2 Only'),
            ),
          ],
          onChanged: (v) {
            if (v != null) _setRunAvailability(sel, v);
          },
        ),
        const SizedBox(height: 6),
        ..._buildTypeSpecificFields(sel),
        const SizedBox(height: 8),
        PixelButton(
          label: 'DELETE OBJECT',
          compact: true,
          icon: Icons.delete_outline,
          accentColor: AppTheme.redAccent,
          onPressed: widget.onDeleteSelected,
        ),
      ],
    );
  }

  List<Widget> _buildTypeSpecificFields(SelectedObjectRef sel) {
    final lv = widget.level;
    switch (sel.kind) {
      case EditableObjectKind.wallBox:
      case EditableObjectKind.barrier:
        final w = lv.walls.where((e) => e.id == sel.id).firstOrNull;
        if (w == null) return const [];
        return [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Phase-compatible',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
            value: w.phaseCompatible,
            onChanged: (v) => _updateWall(w, phaseCompatible: v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Bouncy surface',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
            value: w.bouncy,
            onChanged: (v) => _updateWall(w, bouncy: v),
          ),
        ];
      case EditableObjectKind.pit:
        final pit = lv.pits.where((e) => e.id == sel.id).firstOrNull;
        if (pit == null) return const [];
        return [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              pit.isGrowSafe
                  ? 'Grow rule: SAFE (1xN / Nx1)'
                  : 'Grow rule: FATAL (>= 2x2)',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                color: pit.isGrowSafe ? AppTheme.greenAccent : AppTheme.redAccent,
              ),
            ),
          ),
        ];
      case EditableObjectKind.plate:
        final p = lv.plates.where((e) => e.id == sel.id).firstOrNull;
        if (p == null) return const [];
        final availableTargets = <({String id, String label})>[
          for (final pit in lv.pits) (id: pit.id, label: '${pit.id} (Pit)'),
          for (final a in lv.arrows) (id: a.id, label: '${a.id} (Arrow)'),
          for (final t in lv.tripwires)
            (id: t.id, label: '${t.id} (Tripwire)'),
          for (final sp in lv.spikes) (id: sp.id, label: '${sp.id} (Spike)'),
          for (final mw in lv.movingWalls)
            (id: mw.id, label: '${mw.id} (Moving Wall)'),
        ];
        return [
          Row(
            children: [
              Expanded(
                child: _InlineNumberField(
                  label: 'Min Weight',
                  value: p.minWeight,
                  onChanged: (v) => _updatePlate(p, minWeight: v),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _InlineNumberField(
                  label: 'Dwell (R1)',
                  value: p.requiredDwellSeconds,
                  onChanged: (v) => _updatePlate(p, requiredDwellSeconds: v),
                ),
              ),
            ],
          ),
          _InlineNumberField(
            label: 'Activation Delay (s)',
            value: p.activationDelaySeconds,
            onChanged: (v) => _updatePlate(p, activationDelaySeconds: v),
          ),
          DropdownButtonFormField<PlateDurationMode>(
            initialValue: p.durationMode,
            isExpanded: true,
            dropdownColor: AppTheme.panelDark,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Duration Mode',
              labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 10),
            ),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: AppTheme.textPrimary,
            ),
            items: const [
              DropdownMenuItem(
                value: PlateDurationMode.whileHeld,
                child: Text('While Held (Revert on leave)', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: PlateDurationMode.timed,
                child: Text('Timed (seconds)', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: PlateDurationMode.permanent,
                child: Text('Permanent (Latch once)', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: PlateDurationMode.semiPermanent,
                child: Text('Semi-Permanent (Repeat/Step)', overflow: TextOverflow.ellipsis),
              ),
            ],
            onChanged: (v) {
              if (v != null) {
                _updatePlate(
                  p,
                  durationMode: v,
                  effectDurationSeconds:
                      (v == PlateDurationMode.timed &&
                              p.effectDurationSeconds <= 0)
                          ? 3.0
                          : p.effectDurationSeconds,
                );
              }
            },
          ),
          const SizedBox(height: 6),
          if (p.durationMode == PlateDurationMode.timed) ...[
            _InlineNumberField(
              label: 'Effect Duration (s)',
              value: p.effectDurationSeconds,
              onChanged: (v) => _updatePlate(p, effectDurationSeconds: v),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Refresh while occupied',
                  style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
              value: p.refreshWhileOccupied,
              onChanged: (v) => _updatePlate(p, refreshWhileOccupied: v),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('End on release',
                  style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
              value: p.endOnRelease,
              onChanged: (v) => _updatePlate(p, endOnRelease: v),
            ),
          ],
          DropdownButtonFormField<PlateTargetAction>(
            initialValue: p.targetAction,
            isExpanded: true,
            dropdownColor: AppTheme.panelDark,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Target Action',
              labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 10),
            ),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: AppTheme.textPrimary,
            ),
            items: const [
              DropdownMenuItem(
                value: PlateTargetAction.disable,
                child: Text(
                  'Close Pit / Disable Hazard / Stop Wall',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DropdownMenuItem(
                value: PlateTargetAction.rotateArrow,
                child: Text('Rotate Arrow Tile', overflow: TextOverflow.ellipsis),
              ),
            ],
            onChanged: (v) {
              if (v != null) _updatePlate(p, targetAction: v);
            },
          ),
          if (p.targetAction == PlateTargetAction.rotateArrow) ...[
            const SizedBox(height: 6),
            _InlineNumberField(
              label: 'Arrow Rotation Delta (°)',
              value: p.arrowRotationDelta,
              onChanged: (v) => _updatePlate(p, arrowRotationDelta: v),
            ),
            Wrap(
              spacing: 4,
              children: [
                for (final deg in const [-90.0, 90.0, 180.0])
                  ActionChip(
                    label: Text(
                      '${deg > 0 ? '+' : ''}${deg.round()}°',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                      ),
                    ),
                    onPressed: () =>
                        _updatePlate(p, arrowRotationDelta: deg),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Rotation Behavior:',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                color: AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final opt in const <(PlateDurationMode, String)>[
                  (PlateDurationMode.whileHeld, 'Held'),
                  (PlateDurationMode.timed, 'Timed'),
                  (PlateDurationMode.permanent, 'Perm Once'),
                  (PlateDurationMode.semiPermanent, 'Semi-Perm Repeat'),
                ])
                  ChoiceChip(
                    label: Text(
                      opt.$2,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                      ),
                    ),
                    selected: p.durationMode == opt.$1,
                    onSelected: (_) => _updatePlate(
                      p,
                      durationMode: opt.$1,
                      effectDurationSeconds: (opt.$1 == PlateDurationMode.timed &&
                              p.effectDurationSeconds <= 0)
                          ? 3.0
                          : p.effectDurationSeconds,
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          const Text(
            'Linked Targets:',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: AppTheme.textMuted,
            ),
          ),
          if (availableTargets.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'No pits, arrows, tripwires, spikes, or moving walls yet.',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  color: AppTheme.textMuted,
                ),
              ),
            )
          else
            for (final t in availableTargets)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  t.label,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
                value: p.linkedTargetIds.contains(t.id),
                onChanged: (checked) {
                  final next = p.linkedTargetIds.toSet();
                  if (checked == true) {
                    next.add(t.id);
                  } else {
                    next.remove(t.id);
                  }
                  _updatePlate(p, linkedTargetIds: next.toList());
                },
              ),
          _InlineTextField(
            label: 'Label',
            initialValue: p.label ?? '',
            onSubmitted: (raw) =>
                _updatePlate(p, label: raw.trim().isEmpty ? null : raw.trim()),
          ),
        ];
      case EditableObjectKind.door:
        final d = lv.doors.where((e) => e.id == sel.id).firstOrNull;
        if (d == null) return const [];
        return [
          const SizedBox(height: 4),
          const Text(
            'Connected Plates:',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: AppTheme.textMuted,
            ),
          ),
          if (lv.plates.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'No plates in level yet.',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  color: AppTheme.textMuted,
                ),
              ),
            )
          else
            for (final pl in lv.plates)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  '${pl.id} (w${pl.minWeight})',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
                value: d.linkedPlateIds.contains(pl.id),
                onChanged: (checked) {
                  final next = d.linkedPlateIds.toSet();
                  if (checked == true) {
                    next.add(pl.id);
                  } else {
                    next.remove(pl.id);
                  }
                  _updateDoor(d, linkedPlateIds: next.toList());
                },
              ),
          DropdownButtonFormField<PlateLogicMode>(
            initialValue: d.logicMode,
            isExpanded: true,
            dropdownColor: AppTheme.panelDark,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Plate Logic',
              labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 10),
            ),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: AppTheme.textPrimary,
            ),
            items: const [
              DropdownMenuItem(
                value: PlateLogicMode.and,
                child: Text('AND (all plates)'),
              ),
              DropdownMenuItem(
                value: PlateLogicMode.or,
                child: Text('OR (any plate)'),
              ),
            ],
            onChanged: (v) {
              if (v != null) _updateDoor(d, logicMode: v);
            },
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Phase-compatible',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
            value: d.phaseCompatible,
            onChanged: (v) => _updateDoor(d, phaseCompatible: v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Open during Run 1',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
            value: d.openInRun1,
            onChanged: (v) => _updateDoor(d, openInRun1: v),
          ),
        ];
      case EditableObjectKind.movingWall:
        final m = lv.movingWalls.where((e) => e.id == sel.id).firstOrNull;
        if (m == null) return const [];
        final wps = m.effectiveWaypoints;
        return [
          DropdownButtonFormField<MovingWallLoopMode>(
            initialValue: m.loopMode,
            isExpanded: true,
            dropdownColor: AppTheme.panelDark,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Route Traversal',
              labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 10),
            ),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: AppTheme.textPrimary,
            ),
            items: const [
              DropdownMenuItem(
                value: MovingWallLoopMode.pingPong,
                child: Text('Ping-Pong (0→1→2→1→0)'),
              ),
              DropdownMenuItem(
                value: MovingWallLoopMode.loop,
                child: Text('Loop (0→1→2→0)'),
              ),
            ],
            onChanged: (v) {
              if (v != null) _updateMovingWall(m, loopMode: v);
            },
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _InlineNumberField(
                  label: 'Origin Speed',
                  value: m.speed,
                  onChanged: (v) => _updateMovingWall(m, speed: v),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _InlineNumberField(
                  label: 'Origin Pause',
                  value: m.pause,
                  onChanged: (v) => _updateMovingWall(m, pause: v),
                ),
              ),
            ],
          ),
          _InlineNumberField(
            label: 'Origin Strength (Grow = 2.5)',
            value: m.strength,
            onChanged: (v) => _updateMovingWall(m, strength: v),
          ),
          const Divider(color: AppTheme.panelBorder, height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'WAYPOINTS (${wps.length})',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                    color: AppTheme.amberAccent,
                  ),
                ),
              ),
              if (widget.onPickMovingWallEnd != null)
                PixelButton(
                  label: '+ MAP WP',
                  compact: true,
                  accentColor: AppTheme.amberAccent,
                  onPressed: widget.onPickMovingWallEnd,
                ),
              const SizedBox(width: 4),
              PixelButton(
                label: '+ WP',
                compact: true,
                accentColor: AppTheme.cyanAccent,
                onPressed: () {
                  final last = wps.last;
                  final nextList = [
                    ...wps,
                    MovingWallWaypoint(
                      x: (last.x + 1.0).clamp(0.0, lv.width - m.rect.w),
                      y: last.y,
                      speed: last.speed,
                      pause: last.pause,
                      strength: last.strength,
                    ),
                  ];
                  _updateMovingWall(m, waypoints: nextList);
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < wps.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: widget.selectedWaypointIndex == i
                    ? AppTheme.cyanAccent.withValues(alpha: 0.12)
                    : AppTheme.bgDark,
                border: Border.all(
                  color: widget.selectedWaypointIndex == i
                      ? AppTheme.cyanAccent
                      : AppTheme.panelBorder,
                  width: widget.selectedWaypointIndex == i ? 1.5 : 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: widget.onSelectWaypoint == null
                              ? null
                              : () => widget.onSelectWaypoint!(
                                    widget.selectedWaypointIndex == i ? null : i,
                                  ),
                          child: Text(
                            widget.selectedWaypointIndex == i
                                ? 'Waypoint #${i + 1} (Selected)'
                                : 'Waypoint #${i + 1}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                              color: widget.selectedWaypointIndex == i
                                  ? Colors.white
                                  : AppTheme.cyanAccent,
                            ),
                          ),
                        ),
                      ),
                      if (wps.length > 1)
                        InkWell(
                          onTap: () {
                            final nextList = [...wps]..removeAt(i);
                            if (widget.selectedWaypointIndex != null &&
                                widget.selectedWaypointIndex! >= nextList.length) {
                              widget.onSelectWaypoint?.call(nextList.length - 1);
                            }
                            _updateMovingWall(m, waypoints: nextList);
                          },
                          child: const Icon(
                            Icons.close,
                            size: 15,
                            color: AppTheme.redAccent,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: _InlineNumberField(
                          label: 'X',
                          value: wps[i].x,
                          onChanged: (v) {
                            final nextList = [...wps];
                            nextList[i] = MovingWallWaypoint(
                              x: v,
                              y: wps[i].y,
                              speed: wps[i].speed,
                              pause: wps[i].pause,
                              strength: wps[i].strength,
                            );
                            _updateMovingWall(m, waypoints: nextList);
                          },
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _InlineNumberField(
                          label: 'Y',
                          value: wps[i].y,
                          onChanged: (v) {
                            final nextList = [...wps];
                            nextList[i] = MovingWallWaypoint(
                              x: wps[i].x,
                              y: v,
                              speed: wps[i].speed,
                              pause: wps[i].pause,
                              strength: wps[i].strength,
                            );
                            _updateMovingWall(m, waypoints: nextList);
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _InlineNumberField(
                          label: 'Spd',
                          value: wps[i].speed,
                          onChanged: (v) {
                            final nextList = [...wps];
                            nextList[i] = MovingWallWaypoint(
                              x: wps[i].x,
                              y: wps[i].y,
                              speed: v,
                              pause: wps[i].pause,
                              strength: wps[i].strength,
                            );
                            _updateMovingWall(m, waypoints: nextList);
                          },
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _InlineNumberField(
                          label: 'Pause',
                          value: wps[i].pause,
                          onChanged: (v) {
                            final nextList = [...wps];
                            nextList[i] = MovingWallWaypoint(
                              x: wps[i].x,
                              y: wps[i].y,
                              speed: wps[i].speed,
                              pause: v,
                              strength: wps[i].strength,
                            );
                            _updateMovingWall(m, waypoints: nextList);
                          },
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _InlineNumberField(
                          label: 'Str',
                          value: wps[i].strength,
                          onChanged: (v) {
                            final nextList = [...wps];
                            nextList[i] = MovingWallWaypoint(
                              x: wps[i].x,
                              y: wps[i].y,
                              speed: wps[i].speed,
                              pause: wps[i].pause,
                              strength: v,
                            );
                            _updateMovingWall(m, waypoints: nextList);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Sticky attachable',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
            value: m.attachable,
            onChanged: (v) => _updateMovingWall(m, attachable: v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Phase-compatible',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
            value: m.phaseCompatible,
            onChanged: (v) => _updateMovingWall(m, phaseCompatible: v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Bouncy surface',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
            value: m.bouncy,
            onChanged: (v) => _updateMovingWall(m, bouncy: v),
          ),
        ];
      case EditableObjectKind.spike:
        final s = lv.spikes.where((e) => e.id == sel.id).firstOrNull;
        if (s == null) return const [];
        return [
          DropdownButtonFormField<String>(
            initialValue: lv.movingWalls.any((m) => m.id == s.parentWallId)
                ? s.parentWallId
                : '',
            isExpanded: true,
            dropdownColor: AppTheme.panelDark,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Attach to Moving Wall',
              labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 10),
            ),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: AppTheme.textPrimary,
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('(stationary)')),
              for (final m in lv.movingWalls)
                DropdownMenuItem(value: m.id, child: Text(m.id)),
            ],
            onChanged: (v) => _updateSpike(
              s,
              parentWallId: (v == null || v.isEmpty) ? null : v,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _InlineNumberField(
                  label: 'Offset X',
                  value: s.offsetX,
                  onChanged: (v) => _updateSpike(s, offsetX: v),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _InlineNumberField(
                  label: 'Offset Y',
                  value: s.offsetY,
                  onChanged: (v) => _updateSpike(s, offsetY: v),
                ),
              ),
            ],
          ),
        ];
      case EditableObjectKind.tripwire:
        final t = lv.tripwires.where((e) => e.id == sel.id).firstOrNull;
        if (t == null) return const [];
        return [
          DropdownButtonFormField<TripwireAction>(
            initialValue: t.action,
            isExpanded: true,
            dropdownColor: AppTheme.panelDark,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Action',
              labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 10),
            ),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: AppTheme.textPrimary,
            ),
            items: const [
              DropdownMenuItem(
                value: TripwireAction.reset,
                child: Text('Reset on touch'),
              ),
              DropdownMenuItem(
                value: TripwireAction.openDoor,
                child: Text('Open Door'),
              ),
            ],
            onChanged: (v) {
              if (v != null) _updateTripwire(t, action: v);
            },
          ),
          if (t.action == TripwireAction.openDoor) ...[
            const SizedBox(height: 6),
            _InlineTextField(
              label: 'Target Door ID',
              initialValue: t.targetDoorId,
              onSubmitted: (raw) =>
                  _updateTripwire(t, targetDoorId: raw.trim()),
            ),
            _InlineNumberField(
              label: 'Door Open Time (s, 0=perm)',
              value: t.openDuration,
              onChanged: (v) => _updateTripwire(t, openDuration: v),
            ),
          ],
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Low sensor visual',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
            value: t.lowSensor,
            onChanged: (v) => _updateTripwire(t, lowSensor: v),
          ),
        ];
      case EditableObjectKind.arrow:
        final a = lv.arrows.where((e) => e.id == sel.id).firstOrNull;
        if (a == null) return const [];
        final matchedDir = _cardinalAngles.entries
            .where((e) => (e.value - ((a.angleDegrees % 360) + 360) % 360).abs() < 0.5)
            .firstOrNull
            ?.key;
        return [
          DropdownButtonFormField<String>(
            initialValue: matchedDir ?? 'custom',
            isExpanded: true,
            dropdownColor: AppTheme.panelDark,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Direction',
              labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 10),
            ),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: AppTheme.textPrimary,
            ),
            items: [
              for (final k in _cardinalAngles.keys)
                DropdownMenuItem(value: k, child: Text(k)),
              const DropdownMenuItem(value: 'custom', child: Text('custom angle')),
            ],
            onChanged: (v) {
              if (v != null && _cardinalAngles.containsKey(v)) {
                _updateArrow(a, angleDegrees: _cardinalAngles[v]!);
              }
            },
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _InlineNumberField(
                  label: 'Angle',
                  value: a.angleDegrees,
                  onChanged: (v) => _updateArrow(a, angleDegrees: v),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _InlineNumberField(
                  label: 'Force',
                  value: a.force,
                  onChanged: (v) => _updateArrow(a, force: v),
                ),
              ),
            ],
          ),
        ];
      case EditableObjectKind.checkpoint:
        return const [];
      case EditableObjectKind.diceTile:
        final dt = lv.diceTiles.where((e) => e.id == sel.id).firstOrNull;
        if (dt == null) return const [];
        return [
          DropdownButtonFormField<DiceEffect>(
            initialValue: dt.effect,
            isExpanded: true,
            dropdownColor: AppTheme.panelDark,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Dice Face (1-6)',
              labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 10),
            ),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: AppTheme.textPrimary,
            ),
            items: [
              for (final eff in DiceEffect.allFaces)
                DropdownMenuItem(
                  value: eff,
                  child: Text(
                    '#${eff.pipCount} ${eff.displayName} (${eff.shortCode})',
                    style: TextStyle(color: eff.color),
                  ),
                ),
            ],
            onChanged: (v) {
              if (v != null) _updateDiceTile(dt, effect: v);
            },
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Trigger once per run',
              style: TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
            value: dt.triggerOnce,
            onChanged: (v) => _updateDiceTile(dt, triggerOnce: v),
          ),
        ];
    }
  }

  void _renameObject(SelectedObjectRef sel, String newId) {
    final lv = widget.level;
    final oldId = sel.id;
    late final LevelDefinition updated;
    switch (sel.kind) {
      case EditableObjectKind.wallBox:
      case EditableObjectKind.barrier:
        updated = lv.copyWith(walls: [
          for (final w in lv.walls)
            if (w.id == oldId)
              WallDef(
                id: newId,
                rect: w.rect,
                phaseCompatible: w.phaseCompatible,
                bouncy: w.bouncy,
                isBarrier: w.isBarrier,
                runAvailability: w.runAvailability,
              )
            else
              w,
        ]);
      case EditableObjectKind.pit:
        updated = lv.copyWith(pits: [
          for (final p in lv.pits)
            if (p.id == oldId)
              PitDef(id: newId, rect: p.rect, runAvailability: p.runAvailability)
            else
              p,
        ]);
      case EditableObjectKind.plate:
        updated = lv.copyWith(
          plates: [
            for (final p in lv.plates)
              if (p.id == oldId)
                PressurePlateDef(
                  id: newId,
                  rect: p.rect,
                  minWeight: p.minWeight,
                  requiredDwellSeconds: p.requiredDwellSeconds,
                  activationDelaySeconds: p.activationDelaySeconds,
                  linkedTargetIds: p.linkedTargetIds,
                  durationMode: p.durationMode,
                  targetAction: p.targetAction,
                  arrowRotationDelta: p.arrowRotationDelta,
                  effectDurationSeconds: p.effectDurationSeconds,
                  refreshWhileOccupied: p.refreshWhileOccupied,
                  endOnRelease: p.endOnRelease,
                  label: p.label,
                  runAvailability: p.runAvailability,
                )
              else
                p,
          ],
          doors: [
            for (final d in lv.doors)
              DoorDef(
                id: d.id,
                rect: d.rect,
                linkedPlateIds: [
                  for (final pid in d.linkedPlateIds)
                    pid == oldId ? newId : pid,
                ],
                logicMode: d.logicMode,
                phaseCompatible: d.phaseCompatible,
                openInRun1: d.openInRun1,
                runAvailability: d.runAvailability,
              ),
          ],
        );
      case EditableObjectKind.door:
        updated = lv.copyWith(doors: [
          for (final d in lv.doors)
            if (d.id == oldId)
              DoorDef(
                id: newId,
                rect: d.rect,
                linkedPlateIds: d.linkedPlateIds,
                logicMode: d.logicMode,
                phaseCompatible: d.phaseCompatible,
                openInRun1: d.openInRun1,
                runAvailability: d.runAvailability,
              )
            else
              d,
        ]);
      case EditableObjectKind.movingWall:
        updated = lv.copyWith(
          movingWalls: [
            for (final m in lv.movingWalls)
              if (m.id == oldId)
                MovingWallDef(
                  id: newId,
                  rect: m.rect,
                  toX: m.toX,
                  toY: m.toY,
                  speed: m.speed,
                  duration: m.duration,
                  pause: m.pause,
                  strength: m.strength,
                  waypoints: m.waypoints,
                  loopMode: m.loopMode,
                  attachable: m.attachable,
                  phaseCompatible: m.phaseCompatible,
                  bouncy: m.bouncy,
                  runAvailability: m.runAvailability,
                )
              else
                m,
          ],
          spikes: [
            for (final s in lv.spikes)
              SpikeDef(
                id: s.id,
                rect: s.rect,
                parentWallId: s.parentWallId == oldId ? newId : s.parentWallId,
                offsetX: s.offsetX,
                offsetY: s.offsetY,
                runAvailability: s.runAvailability,
              ),
          ],
        );
      case EditableObjectKind.spike:
        updated = lv.copyWith(spikes: [
          for (final s in lv.spikes)
            if (s.id == oldId)
              SpikeDef(
                id: newId,
                rect: s.rect,
                parentWallId: s.parentWallId,
                offsetX: s.offsetX,
                offsetY: s.offsetY,
                runAvailability: s.runAvailability,
              )
            else
              s,
        ]);
      case EditableObjectKind.tripwire:
        updated = lv.copyWith(tripwires: [
          for (final t in lv.tripwires)
            if (t.id == oldId)
              TripwireDef(
                id: newId,
                rect: t.rect,
                action: t.action,
                targetDoorId: t.targetDoorId,
                openDuration: t.openDuration,
                lowSensor: t.lowSensor,
                runAvailability: t.runAvailability,
              )
            else
              t,
        ]);
      case EditableObjectKind.arrow:
        updated = lv.copyWith(arrows: [
          for (final a in lv.arrows)
            if (a.id == oldId)
              ArrowTileDef(
                id: newId,
                rect: a.rect,
                angleDegrees: a.angleDegrees,
                force: a.force,
                runAvailability: a.runAvailability,
              )
            else
              a,
        ]);
      case EditableObjectKind.checkpoint:
        updated = lv.copyWith(checkpoints: [
          for (final c in lv.checkpoints)
            if (c.id == oldId)
              CheckpointDef(
                id: newId,
                rect: c.rect,
                runAvailability: c.runAvailability,
              )
            else
              c,
        ]);
      case EditableObjectKind.diceTile:
        updated = lv.copyWith(diceTiles: [
          for (final d in lv.diceTiles)
            if (d.id == oldId)
              DiceTileDef(
                id: newId,
                rect: d.rect,
                effect: d.effect,
                triggerOnce: d.triggerOnce,
                runAvailability: d.runAvailability,
              )
            else
              d,
        ]);
    }
    widget.onLevelChanged(updated);
    widget.onSelectionRenamed(SelectedObjectRef(kind: sel.kind, id: newId));
  }

  RunAvailability _getRunAvailability(LevelDefinition lv, SelectedObjectRef sel) {
    return switch (sel.kind) {
      EditableObjectKind.wallBox || EditableObjectKind.barrier =>
        lv.walls.where((w) => w.id == sel.id).firstOrNull?.runAvailability ??
            RunAvailability.both,
      EditableObjectKind.pit =>
        lv.pits.where((p) => p.id == sel.id).firstOrNull?.runAvailability ??
            RunAvailability.both,
      EditableObjectKind.plate =>
        lv.plates.where((p) => p.id == sel.id).firstOrNull?.runAvailability ??
            RunAvailability.both,
      EditableObjectKind.door =>
        lv.doors.where((d) => d.id == sel.id).firstOrNull?.runAvailability ??
            RunAvailability.both,
      EditableObjectKind.movingWall => lv.movingWalls
              .where((m) => m.id == sel.id)
              .firstOrNull
              ?.runAvailability ??
          RunAvailability.both,
      EditableObjectKind.spike =>
        lv.spikes.where((s) => s.id == sel.id).firstOrNull?.runAvailability ??
            RunAvailability.both,
      EditableObjectKind.tripwire => lv.tripwires
              .where((t) => t.id == sel.id)
              .firstOrNull
              ?.runAvailability ??
          RunAvailability.both,
      EditableObjectKind.arrow =>
        lv.arrows.where((a) => a.id == sel.id).firstOrNull?.runAvailability ??
            RunAvailability.both,
      EditableObjectKind.checkpoint => lv.checkpoints
              .where((c) => c.id == sel.id)
              .firstOrNull
              ?.runAvailability ??
          RunAvailability.both,
      EditableObjectKind.diceTile => lv.diceTiles
              .where((d) => d.id == sel.id)
              .firstOrNull
              ?.runAvailability ??
          RunAvailability.both,
    };
  }

  void _setRunAvailability(SelectedObjectRef sel, RunAvailability next) {
    final lv = widget.level;
    final updated = switch (sel.kind) {
      EditableObjectKind.wallBox || EditableObjectKind.barrier => lv.copyWith(
          walls: [
            for (final w in lv.walls)
              if (w.id == sel.id)
                WallDef(
                  id: w.id,
                  rect: w.rect,
                  phaseCompatible: w.phaseCompatible,
                  bouncy: w.bouncy,
                  isBarrier: w.isBarrier,
                  runAvailability: next,
                )
              else
                w,
          ],
        ),
      EditableObjectKind.pit => lv.copyWith(
          pits: [
            for (final p in lv.pits)
              if (p.id == sel.id)
                PitDef(id: p.id, rect: p.rect, runAvailability: next)
              else
                p,
          ],
        ),
      EditableObjectKind.plate => lv.copyWith(
          plates: [
            for (final p in lv.plates)
              if (p.id == sel.id)
                PressurePlateDef(
                  id: p.id,
                  rect: p.rect,
                  minWeight: p.minWeight,
                  requiredDwellSeconds: p.requiredDwellSeconds,
                  activationDelaySeconds: p.activationDelaySeconds,
                  linkedTargetIds: p.linkedTargetIds,
                  durationMode: p.durationMode,
                  targetAction: p.targetAction,
                  arrowRotationDelta: p.arrowRotationDelta,
                  effectDurationSeconds: p.effectDurationSeconds,
                  refreshWhileOccupied: p.refreshWhileOccupied,
                  endOnRelease: p.endOnRelease,
                  label: p.label,
                  runAvailability: next,
                )
              else
                p,
          ],
        ),
      EditableObjectKind.door => lv.copyWith(
          doors: [
            for (final d in lv.doors)
              if (d.id == sel.id)
                DoorDef(
                  id: d.id,
                  rect: d.rect,
                  linkedPlateIds: d.linkedPlateIds,
                  logicMode: d.logicMode,
                  phaseCompatible: d.phaseCompatible,
                  openInRun1: d.openInRun1,
                  runAvailability: next,
                )
              else
                d,
          ],
        ),
      EditableObjectKind.movingWall => lv.copyWith(
          movingWalls: [
            for (final m in lv.movingWalls)
              if (m.id == sel.id)
                MovingWallDef(
                  id: m.id,
                  rect: m.rect,
                  toX: m.toX,
                  toY: m.toY,
                  speed: m.speed,
                  duration: m.duration,
                  pause: m.pause,
                  strength: m.strength,
                  waypoints: m.waypoints,
                  loopMode: m.loopMode,
                  attachable: m.attachable,
                  phaseCompatible: m.phaseCompatible,
                  bouncy: m.bouncy,
                  runAvailability: next,
                )
              else
                m,
          ],
        ),
      EditableObjectKind.spike => lv.copyWith(
          spikes: [
            for (final s in lv.spikes)
              if (s.id == sel.id)
                SpikeDef(
                  id: s.id,
                  rect: s.rect,
                  parentWallId: s.parentWallId,
                  offsetX: s.offsetX,
                  offsetY: s.offsetY,
                  runAvailability: next,
                )
              else
                s,
          ],
        ),
      EditableObjectKind.tripwire => lv.copyWith(
          tripwires: [
            for (final t in lv.tripwires)
              if (t.id == sel.id)
                TripwireDef(
                  id: t.id,
                  rect: t.rect,
                  action: t.action,
                  targetDoorId: t.targetDoorId,
                  openDuration: t.openDuration,
                  lowSensor: t.lowSensor,
                  runAvailability: next,
                )
              else
                t,
          ],
        ),
      EditableObjectKind.arrow => lv.copyWith(
          arrows: [
            for (final a in lv.arrows)
              if (a.id == sel.id)
                ArrowTileDef(
                  id: a.id,
                  rect: a.rect,
                  angleDegrees: a.angleDegrees,
                  force: a.force,
                  runAvailability: next,
                )
              else
                a,
          ],
        ),
      EditableObjectKind.checkpoint => lv.copyWith(
          checkpoints: [
            for (final c in lv.checkpoints)
              if (c.id == sel.id)
                CheckpointDef(id: c.id, rect: c.rect, runAvailability: next)
              else
                c,
          ],
        ),
      EditableObjectKind.diceTile => lv.copyWith(
          diceTiles: [
            for (final d in lv.diceTiles)
              if (d.id == sel.id)
                DiceTileDef(
                  id: d.id,
                  rect: d.rect,
                  effect: d.effect,
                  triggerOnce: d.triggerOnce,
                  runAvailability: next,
                )
              else
                d,
          ],
        ),
    };
    widget.onLevelChanged(updated);
  }

  void _updateWall(WallDef w, {bool? phaseCompatible, bool? bouncy}) {
    widget.onLevelChanged(
      widget.level.copyWith(walls: [
        for (final item in widget.level.walls)
          if (item.id == w.id)
            WallDef(
              id: item.id,
              rect: item.rect,
              phaseCompatible: phaseCompatible ?? item.phaseCompatible,
              bouncy: bouncy ?? item.bouncy,
              isBarrier: item.isBarrier,
              runAvailability: item.runAvailability,
            )
          else
            item,
      ]),
    );
  }

  void _updatePlate(
    PressurePlateDef p, {
    double? minWeight,
    double? requiredDwellSeconds,
    double? activationDelaySeconds,
    List<String>? linkedTargetIds,
    PlateDurationMode? durationMode,
    PlateTargetAction? targetAction,
    double? arrowRotationDelta,
    double? effectDurationSeconds,
    bool? refreshWhileOccupied,
    bool? endOnRelease,
    String? label,
  }) {
    widget.onLevelChanged(
      widget.level.copyWith(plates: [
        for (final item in widget.level.plates)
          if (item.id == p.id)
            PressurePlateDef(
              id: item.id,
              rect: item.rect,
              minWeight: minWeight ?? item.minWeight,
              requiredDwellSeconds:
                  requiredDwellSeconds ?? item.requiredDwellSeconds,
              activationDelaySeconds:
                  activationDelaySeconds ?? item.activationDelaySeconds,
              linkedTargetIds: linkedTargetIds ?? item.linkedTargetIds,
              durationMode: durationMode ?? item.durationMode,
              targetAction: targetAction ?? item.targetAction,
              arrowRotationDelta:
                  arrowRotationDelta ?? item.arrowRotationDelta,
              effectDurationSeconds:
                  effectDurationSeconds ?? item.effectDurationSeconds,
              refreshWhileOccupied:
                  refreshWhileOccupied ?? item.refreshWhileOccupied,
              endOnRelease: endOnRelease ?? item.endOnRelease,
              label: label ?? item.label,
              runAvailability: item.runAvailability,
            )
          else
            item,
      ]),
    );
  }

  void _updateDoor(
    DoorDef d, {
    List<String>? linkedPlateIds,
    PlateLogicMode? logicMode,
    bool? phaseCompatible,
    bool? openInRun1,
  }) {
    widget.onLevelChanged(
      widget.level.copyWith(doors: [
        for (final item in widget.level.doors)
          if (item.id == d.id)
            DoorDef(
              id: item.id,
              rect: item.rect,
              linkedPlateIds: linkedPlateIds ?? item.linkedPlateIds,
              logicMode: logicMode ?? item.logicMode,
              phaseCompatible: phaseCompatible ?? item.phaseCompatible,
              openInRun1: openInRun1 ?? item.openInRun1,
              runAvailability: item.runAvailability,
            )
          else
            item,
      ]),
    );
  }

  void _updateMovingWall(
    MovingWallDef m, {
    double? speed,
    double? pause,
    double? strength,
    List<MovingWallWaypoint>? waypoints,
    MovingWallLoopMode? loopMode,
    bool? attachable,
    bool? phaseCompatible,
    bool? bouncy,
  }) {
    widget.onLevelChanged(
      widget.level.copyWith(movingWalls: [
        for (final item in widget.level.movingWalls)
          if (item.id == m.id)
            MovingWallDef(
              id: item.id,
              rect: item.rect,
              toX: (waypoints != null && waypoints.isNotEmpty)
                  ? waypoints.first.x
                  : item.toX,
              toY: (waypoints != null && waypoints.isNotEmpty)
                  ? waypoints.first.y
                  : item.toY,
              speed: speed ?? item.speed,
              duration: item.duration,
              pause: pause ?? item.pause,
              strength: strength ?? item.strength,
              waypoints: waypoints != null
                  ? List.unmodifiable(waypoints)
                  : item.waypoints,
              loopMode: loopMode ?? item.loopMode,
              attachable: attachable ?? item.attachable,
              phaseCompatible: phaseCompatible ?? item.phaseCompatible,
              bouncy: bouncy ?? item.bouncy,
              runAvailability: item.runAvailability,
            )
          else
            item,
      ]),
    );
  }

  void _updateSpike(
    SpikeDef s, {
    String? parentWallId,
    double? offsetX,
    double? offsetY,
  }) {
    widget.onLevelChanged(
      widget.level.copyWith(spikes: [
        for (final item in widget.level.spikes)
          if (item.id == s.id)
            SpikeDef(
              id: item.id,
              rect: item.rect,
              parentWallId: parentWallId,
              offsetX: offsetX ?? item.offsetX,
              offsetY: offsetY ?? item.offsetY,
              runAvailability: item.runAvailability,
            )
          else
            item,
      ]),
    );
  }

  void _updateTripwire(
    TripwireDef t, {
    TripwireAction? action,
    String? targetDoorId,
    double? openDuration,
    bool? lowSensor,
  }) {
    widget.onLevelChanged(
      widget.level.copyWith(tripwires: [
        for (final item in widget.level.tripwires)
          if (item.id == t.id)
            TripwireDef(
              id: item.id,
              rect: item.rect,
              action: action ?? item.action,
              targetDoorId: targetDoorId ?? item.targetDoorId,
              openDuration: openDuration ?? item.openDuration,
              lowSensor: lowSensor ?? item.lowSensor,
              runAvailability: item.runAvailability,
            )
          else
            item,
      ]),
    );
  }

  void _updateArrow(ArrowTileDef a, {double? angleDegrees, double? force}) {
    widget.onLevelChanged(
      widget.level.copyWith(arrows: [
        for (final item in widget.level.arrows)
          if (item.id == a.id)
            ArrowTileDef(
              id: item.id,
              rect: item.rect,
              angleDegrees: angleDegrees ?? item.angleDegrees,
              force: force ?? item.force,
              runAvailability: item.runAvailability,
            )
          else
            item,
      ]),
    );
  }

  void _updateDiceTile(
    DiceTileDef dt, {
    DiceEffect? effect,
    bool? triggerOnce,
  }) {
    widget.onLevelChanged(
      widget.level.copyWith(diceTiles: [
        for (final item in widget.level.diceTiles)
          if (item.id == dt.id)
            DiceTileDef(
              id: item.id,
              rect: item.rect,
              effect: effect ?? item.effect,
              triggerOnce: triggerOnce ?? item.triggerOnce,
              runAvailability: item.runAvailability,
            )
          else
            item,
      ]),
    );
  }
}

class _InlineTextField extends StatefulWidget {
  const _InlineTextField({
    required this.label,
    required this.initialValue,
    required this.onSubmitted,
  });

  final String label;
  final String initialValue;
  final ValueChanged<String> onSubmitted;

  @override
  State<_InlineTextField> createState() => _InlineTextFieldState();
}

class _InlineTextFieldState extends State<_InlineTextField> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialValue);

  @override
  void didUpdateWidget(covariant _InlineTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue &&
        _ctrl.text != widget.initialValue) {
      _ctrl.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Focus(
        onFocusChange: (hasFocus) {
          if (!hasFocus && _ctrl.text != widget.initialValue) {
            widget.onSubmitted(_ctrl.text);
          }
        },
        child: TextField(
          controller: _ctrl,
          onSubmitted: widget.onSubmitted,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            color: AppTheme.textPrimary,
          ),
          decoration: InputDecoration(
            isDense: true,
            labelText: widget.label,
            labelStyle: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: AppTheme.textMuted,
            ),
            border: const OutlineInputBorder(),
          ),
        ),
      ),
    );
  }
}

class _InlineNumberField extends StatefulWidget {
  const _InlineNumberField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_InlineNumberField> createState() => _InlineNumberFieldState();
}

class _InlineNumberFieldState extends State<_InlineNumberField> {
  static String _format(double v) =>
      v.toStringAsFixed(3).replaceAll(RegExp(r'\.?0+$'), '');

  late final TextEditingController _ctrl =
      TextEditingController(text: _format(widget.value));

  @override
  void didUpdateWidget(covariant _InlineNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.value - widget.value).abs() > 1e-6) {
      final formatted = _format(widget.value);
      if (_ctrl.text != formatted) {
        _ctrl.text = formatted;
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = double.tryParse(_ctrl.text.trim());
    if (parsed != null && parsed.isFinite) {
      if ((parsed - widget.value).abs() > 1e-6) {
        widget.onChanged(parsed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Focus(
        onFocusChange: (hasFocus) {
          if (!hasFocus) _commit();
        },
        child: TextField(
          controller: _ctrl,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          onSubmitted: (_) => _commit(),
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            color: AppTheme.textPrimary,
          ),
          decoration: InputDecoration(
            isDense: true,
            labelText: widget.label,
            labelStyle: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: AppTheme.textMuted,
            ),
            border: const OutlineInputBorder(),
          ),
        ),
      ),
    );
  }
}
