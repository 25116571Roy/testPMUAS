import '../game/maze/level_definition.dart';
import '../game/replay/replay_sample.dart';

/// Summary produced when both Run 1 and Run 2 of a level are completed.
class RunResult {
  const RunResult({
    required this.levelId,
    required this.levelOrder,
    required this.levelName,
    required this.run1TimeSeconds,
    required this.run2TimeSeconds,
    required this.penaltySeconds,
    required this.falls,
    required this.rewinds,
    required this.ghostTouches,
    required this.isNewRecord,
    this.previousBestMs,
    this.isPlaytest = false,
    this.customLevel,
    this.run1Timeline,
    this.run1Falls = 0,
    this.run1Rewinds = 0,
    this.neutralX = 0.0,
    this.neutralY = 0.0,
  });

  final String levelId;
  final int levelOrder;
  final String levelName;
  final double run1TimeSeconds;
  final double run2TimeSeconds;
  final double penaltySeconds;
  final int falls;
  final int rewinds;
  final int ghostTouches;
  final bool isNewRecord;
  final int? previousBestMs;
  final bool isPlaytest;
  final LevelDefinition? customLevel;
  final RecordedTimeline? run1Timeline;
  final int run1Falls;
  final int run1Rewinds;
  final double neutralX;
  final double neutralY;

  RunResult withReplayContext({
    LevelDefinition? customLevel,
    RecordedTimeline? run1Timeline,
    int? run1Falls,
    int? run1Rewinds,
    double? neutralX,
    double? neutralY,
  }) {
    return RunResult(
      levelId: levelId,
      levelOrder: levelOrder,
      levelName: levelName,
      run1TimeSeconds: run1TimeSeconds,
      run2TimeSeconds: run2TimeSeconds,
      penaltySeconds: penaltySeconds,
      falls: falls,
      rewinds: rewinds,
      ghostTouches: ghostTouches,
      isNewRecord: isNewRecord,
      previousBestMs: previousBestMs,
      isPlaytest: isPlaytest,
      customLevel: customLevel ?? this.customLevel,
      run1Timeline: run1Timeline ?? this.run1Timeline,
      run1Falls: run1Falls ?? this.run1Falls,
      run1Rewinds: run1Rewinds ?? this.run1Rewinds,
      neutralX: neutralX ?? this.neutralX,
      neutralY: neutralY ?? this.neutralY,
    );
  }

  /// Combined Run 1 + Run 2 + penalties in seconds.
  double get totalTimeSeconds => run1TimeSeconds + run2TimeSeconds + penaltySeconds;

  /// Combined total time in milliseconds.
  int get totalTimeMs => (totalTimeSeconds * 1000).round();

  /// Formats [seconds] as `m:ss.cc` or `ss.ccs`.
  static String formatDuration(double seconds) {
    final clamped = seconds < 0 ? 0.0 : seconds;
    final mins = clamped ~/ 60;
    final secs = clamped - mins * 60;
    if (mins > 0) {
      return '$mins:${secs.toStringAsFixed(2).padLeft(5, '0')}';
    }
    return '${secs.toStringAsFixed(2)}s';
  }
}
