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
