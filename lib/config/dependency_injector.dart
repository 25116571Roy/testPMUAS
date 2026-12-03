import '../providers/app_state_provider.dart';
import '../repositories/progress_repository.dart';
import '../repositories/progress_repository_impl.dart';
import '../repositories/settings_repository.dart';
import '../repositories/settings_repository_impl.dart';

/// Simple dependency container wiring repositories into [AppStateProvider] (MP-PM-06 Latihan 2).
class DependencyInjector {
  DependencyInjector({
    SettingsRepository? settingsRepository,
    ProgressRepository? progressRepository,
  })  : settingsRepository = settingsRepository ?? SettingsRepositoryImpl(),
        progressRepository = progressRepository ?? ProgressRepositoryImpl();

  final SettingsRepository settingsRepository;
  final ProgressRepository progressRepository;

  AppStateProvider createAppStateProvider() {
    return AppStateProvider(
      settingsRepository: settingsRepository,
      progressRepository: progressRepository,
    );
  }
}
