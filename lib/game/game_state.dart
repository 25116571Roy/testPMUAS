/// High-level phase of the two-run puzzle loop.
enum RunPhase {
  run1Recording,
  run1Summary,
  run2Ghost,
  completed,
}

/// Overall execution state of the active game session.
enum PlayStatus {
  playing,
  paused,
  run1CompletePrompt,
  levelComplete,
}
