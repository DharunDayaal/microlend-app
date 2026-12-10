import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:micro_lending_app/core/logging/app_logger.dart';
import 'package:micro_lending_app/core/network/network_providers.dart';
import 'package:micro_lending_app/features/settings/data/settings_remote_data_source.dart';
import 'package:micro_lending_app/features/settings/data/settings_repository_impl.dart';
import 'package:micro_lending_app/features/settings/data/settings_storage.dart';
import 'package:micro_lending_app/features/settings/domain/app_settings.dart';
import 'package:micro_lending_app/features/settings/domain/settings_repository.dart';
import 'package:micro_lending_app/features/app_update/presentation/app_update_controller.dart';
import 'package:micro_lending_app/shared/session/session_controller.dart';

final settingsRemoteDataSourceProvider = Provider<SettingsRemoteDataSource>(
  (ref) => SettingsRemoteDataSource(ref.watch(apiClientProvider)),
);

/// Override in tests: `settingsRepositoryProvider.overrideWithValue(fake)`.
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepositoryImpl(ref.watch(settingsRemoteDataSourceProvider)),
);

final settingsStorageProvider = Provider<SettingsStorage>(
  (ref) => const SettingsStorage(),
);

/// The organization settings in use. Starts with the saved copy (or the
/// built-in defaults) and follows the server: on start, after sign-in, on
/// every GET /api/me and after a save.
final appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettings>(
      AppSettingsController.new,
    );

class AppSettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => AppSettings.current;

  void _set(AppSettings s, {bool persist = true}) {
    AppSettings.current = s; // for loan maths and checks outside widgets
    state = s;
    // a newer minimum version than this app: show the update screen
    ref.read(appUpdateProvider.notifier).checkMinimum(s.app);
    if (persist) {
      unawaited(
        ref
            .read(settingsStorageProvider)
            .save(s)
            .catchError(
              (Object e) => AppLogger.error('Saving settings failed', error: e),
            ),
      );
    }
  }

  /// Called once on start, before the first screen.
  Future<void> loadSaved() async {
    final saved = await ref.read(settingsStorageProvider).read();
    if (saved != null && saved.version >= state.version) {
      _set(saved, persist: false);
    }
  }

  /// A full copy from the server. An older version than ours is ignored
  /// (answers can arrive out of order).
  void apply(AppSettings s) {
    if (s.version < state.version) return;
    _set(s);
  }

  /// The auth and app groups from the public route, before sign-in.
  void applyPublicAuth(int version, AuthSettings auth, AppVersionSettings app) {
    if (version < state.version) return;
    _set(state.copyWith(auth: auth, app: app));
  }

  /// Fetches the latest. Offline or failing: keeps what we have.
  Future<void> refresh() async {
    final repo = ref.read(settingsRepositoryProvider);
    try {
      if (ref.read(sessionProvider).isLoggedIn) {
        apply(await repo.fetch());
      } else {
        final (version, auth, app) = await repo.fetchPublicAuth();
        applyPublicAuth(version, auth, app);
      }
    } catch (e) {
      AppLogger.info('Settings not refreshed: $e', tag: 'Settings');
    }
  }

  /// SUPER_ADMIN: saves [changes] (only the changed groups and keys) against
  /// the version on screen. Throws [SettingsInvalid], [SettingsConflict]
  /// (after taking in the newer settings) or ApiException.
  Future<AppSettings> save(Map<String, dynamic> changes) async {
    try {
      final saved = await ref
          .read(settingsRepositoryProvider)
          .update(changes, ifMatch: state.version > 0 ? state.version : null);
      _set(saved);
      return saved;
    } on SettingsConflict catch (c) {
      if (c.current.version > 0) _set(c.current);
      rethrow;
    }
  }
}
