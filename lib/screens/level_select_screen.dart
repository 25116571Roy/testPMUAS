import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/routes.dart';
import '../app/theme.dart';
import '../data/level_catalog.dart';
import '../models/run_result.dart';
import '../providers/app_state_provider.dart';

/// Chamber selection screen using [ListView.separated] and [Provider] (MP-PM-04 & MP-PM-05).
class LevelSelectScreen extends StatelessWidget {
  const LevelSelectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final progress = context.watch<AppStateProvider>().progress;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'SELECT CHAMBER',
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            letterSpacing: 1.4,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: LevelCatalog.entries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final entry = LevelCatalog.entries[index];
            final unlocked = progress.isUnlocked(entry.order);
            final bestMs = progress.bestTimeFor(entry.id);

            return PixelPanel(
              borderColor: unlocked
                  ? AppTheme.cyanAccent
                  : AppTheme.panelBorder.withValues(alpha: 0.5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: unlocked
                                ? AppTheme.amberAccent
                                : AppTheme.textMuted,
                          ),
                        ),
                        child: Text(
                          '0${entry.order}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            color: unlocked
                                ? AppTheme.amberAccent
                                : AppTheme.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.name,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: unlocked
                                    ? AppTheme.textPrimary
                                    : AppTheme.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              entry.subtitle,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        unlocked ? Icons.lock_open : Icons.lock,
                        color: unlocked
                            ? AppTheme.greenAccent
                            : AppTheme.textMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        bestMs != null
                            ? 'BEST: ${RunResult.formatDuration(bestMs / 1000.0)}'
                            : (unlocked ? 'NO RECORD YET' : 'LOCKED'),
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: bestMs != null
                              ? AppTheme.greenAccent
                              : AppTheme.textMuted,
                        ),
                      ),
                      PixelButton(
                        label: unlocked ? 'START' : 'LOCKED',
                        compact: true,
                        filled: unlocked,
                        accentColor: unlocked
                            ? AppTheme.greenAccent
                            : AppTheme.textMuted,
                        onPressed: unlocked
                            ? () {
                                Navigator.of(context).pushNamed(
                                  AppRoutes.calibration,
                                  arguments: entry,
                                );
                              }
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
