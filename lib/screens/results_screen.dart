import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/routes.dart';
import '../app/theme.dart';
import '../data/level_catalog.dart';
import '../models/run_result.dart';
import '../providers/app_state_provider.dart';
import '../widgets/stat_row.dart';
import 'calibration_screen.dart';

/// Results screen displaying run timing, penalties, and subject info via [Provider].
class ResultsScreen extends StatelessWidget {
  const ResultsScreen({
    super.key,
    required this.result,
  });

  final RunResult result;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppStateProvider>().settings;
    final nextEntry = LevelCatalog.nextAfter(result.levelOrder);
    final currentEntry = LevelCatalog.entryById(result.levelId);
    final retryRun2Entry = currentEntry ??
        LevelEntry(
          id: result.levelId,
          order: result.levelOrder,
          name: result.levelName,
          subtitle: result.customLevel?.subtitle ?? '',
          assetPath: '',
        );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'CHAMBER CLEARED',
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            letterSpacing: 1.4,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PixelPanel(
                    borderColor: result.isNewRecord
                        ? AppTheme.amberAccent
                        : AppTheme.greenAccent,
                    child: Column(
                      children: [
                        Text(
                          result.levelName,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${settings.subjectName} [${settings.subjectTag}]',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AppTheme.cyanAccent,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (result.isNewRecord)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: AppTheme.amberAccent.withValues(alpha: 0.2),
                              border: Border.all(color: AppTheme.amberAccent),
                            ),
                            child: const Text(
                              '★ NEW BEST TIME ★',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: AppTheme.amberAccent,
                              ),
                            ),
                          ),
                        Text(
                          RunResult.formatDuration(result.totalTimeSeconds),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 32,
                            color: AppTheme.greenAccent,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'TOTAL TIME',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Divider(color: AppTheme.panelBorder),
                        const SizedBox(height: 8),
                        StatRow(
                          label: 'Run 1 (Record)',
                          value: RunResult.formatDuration(result.run1TimeSeconds),
                        ),
                        StatRow(
                          label: 'Run 2 (Ghost + Dice)',
                          value: RunResult.formatDuration(result.run2TimeSeconds),
                        ),
                        StatRow(
                          label: 'Penalties',
                          value: '+${result.penaltySeconds.toStringAsFixed(1)}s',
                          valueColor: result.penaltySeconds > 0
                              ? AppTheme.redAccent
                              : AppTheme.greenAccent,
                        ),
                        StatRow(label: 'Pit / Sensor Falls', value: '${result.falls}'),
                        StatRow(label: 'Rewinds', value: '${result.rewinds}'),
                        StatRow(label: 'Ghost Touches', value: '${result.ghostTouches}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (result.run1Timeline != null) ...[
                    PixelButton(
                      label: 'RESET RUN 2 ONLY',
                      icon: Icons.fast_rewind,
                      accentColor: AppTheme.amberAccent,
                      onPressed: () {
                        Navigator.of(context).pushReplacementNamed(
                          AppRoutes.game,
                          arguments: GameLaunchArgs(
                            entry: retryRun2Entry,
                            neutralX: result.neutralX,
                            neutralY: result.neutralY,
                            customLevel: result.customLevel,
                            isPlaytest: result.isPlaytest,
                            initialRun1Timeline: result.run1Timeline,
                            initialRun1TimeSeconds: result.run1TimeSeconds,
                            initialRun1Falls: result.run1Falls,
                            initialRun1Rewinds: result.run1Rewinds,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (result.isPlaytest) ...[
                    PixelButton(
                      label: 'BACK TO LEVEL MAKER',
                      icon: Icons.edit,
                      accentColor: AppTheme.greenAccent,
                      filled: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(height: 10),
                  ] else ...[
                    if (nextEntry != null) ...[
                      PixelButton(
                        label: 'NEXT CHAMBER',
                        icon: Icons.arrow_forward,
                        accentColor: AppTheme.greenAccent,
                        filled: true,
                        onPressed: () {
                          Navigator.of(context).pushReplacementNamed(
                            AppRoutes.calibration,
                            arguments: nextEntry,
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (currentEntry != null) ...[
                      PixelButton(
                        label: 'RETRY CHAMBER',
                        icon: Icons.replay,
                        accentColor: AppTheme.cyanAccent,
                        onPressed: () {
                          Navigator.of(context).pushReplacementNamed(
                            AppRoutes.game,
                            arguments: GameLaunchArgs(entry: currentEntry),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                  PixelButton(
                    label: 'MAIN MENU',
                    icon: Icons.home,
                    accentColor: AppTheme.amberAccent,
                    onPressed: () {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
