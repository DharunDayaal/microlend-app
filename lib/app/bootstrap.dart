import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:micro_lending_app/app/app.dart';
import 'package:micro_lending_app/app/app_overrides.dart';
import 'package:micro_lending_app/app/background_tasks.dart';
import 'package:micro_lending_app/core/app_version/app_version.dart';
import 'package:micro_lending_app/core/device/device_utils.dart';
import 'package:micro_lending_app/features/app_update/presentation/app_update_controller.dart';
import 'package:micro_lending_app/core/logging/app_logger.dart';
import 'package:micro_lending_app/core/connectivity/connection_monitor.dart';
import 'package:micro_lending_app/core/network/api_client.dart';
import 'package:micro_lending_app/core/network/response_cache.dart';
import 'package:micro_lending_app/core/network/saved_data.dart';
import 'package:micro_lending_app/core/storage/storage_providers.dart';
import 'package:micro_lending_app/features/loans/data/background_payment_sync.dart';
import 'package:micro_lending_app/features/loans/data/payment_outbox.dart';
import 'package:micro_lending_app/shared/session/session_state.dart';
import 'package:micro_lending_app/features/profile/data/profile_providers.dart';
import 'package:micro_lending_app/features/settings/presentation/app_settings_controller.dart';
import 'package:micro_lending_app/l10n/locale_controller.dart';
import 'package:micro_lending_app/shared/session/session_controller.dart';

/// Keeps the lifecycle listener alive for the whole app run.
AppLifecycleListener? _lifecycle;

/// Offline-first wiring: connection quality from every request, the saved
/// copy of GET answers, and the payment queue that syncs on its own.
void _startOffline(ProviderContainer container) {
  final api = ApiClient.instance;
  final monitor = container.read(connectionProvider.notifier);

  api.onResult = (elapsed, error) {
    if (error == null || error.statusCode != null) {
      monitor.report(elapsed, NetworkOutcome.reached); // the server answered
    } else if (error.code == 'TIMEOUT') {
      monitor.report(elapsed, NetworkOutcome.timedOut);
    } else if (error.code == 'NO_INTERNET') {
      monitor.report(elapsed, NetworkOutcome.unreachable);
    }
  };

  final cache = FileResponseCache(container.read(dataCipherProvider));
  api.cache = cache;
  api.connection = () => switch (container.read(connectionProvider)) {
    ConnectionQuality.good => ConnectionHint.good,
    ConnectionQuality.weak => ConnectionHint.weak,
    ConnectionQuality.offline => ConnectionHint.offline,
  };
  api.onServed = container.read(savedDataProvider.notifier).served;
  // nothing from this account may stay on the phone after logout
  container.listen(sessionProvider.select((s) => s.status), (_, status) {
    if (status.hasEnded) unawaited(cache.clear());
  });

  container.read(paymentOutboxProvider); // loads saved payments, syncs them
  monitor.start(); // listens to the phone's network; no check if all is well

  _lifecycle?.dispose(); // only one listener, even after a hot restart
  // While the app is open it syncs payments itself; the background task
  // (backgroundDispatcher) only runs while it's closed.
  const mark = ForegroundMark();
  Timer? markRefresh;
  void markOpen() {
    unawaited(mark.set());
    markRefresh?.cancel();
    markRefresh = Timer.periodic(
      const Duration(minutes: 5),
      (_) => unawaited(mark.set()),
    );
  }

  markOpen();
  unawaited(initBackgroundTasks());

  _lifecycle = AppLifecycleListener(
    onResume: () async {
      markOpen();
      monitor.start(); // re-checks only if we were offline
      unawaited(container.read(appSettingsProvider.notifier).refresh());
      final outbox = container.read(paymentOutboxProvider.notifier);
      // background sync may have sent or changed payments meanwhile
      await outbox.reloadFromDisk();
      unawaited(outbox.syncNow());
    },
    onPause: () {
      monitor.pause();
      markRefresh?.cancel();
      unawaited(mark.clear());
      // anything still waiting is sent from the background
      if (container.read(paymentOutboxProvider).waiting.isNotEmpty) {
        unawaited(schedulePaymentSync());
      }
    },
  );
}

/// Everything that must happen before the first frame: error hooks, saved
/// session, locale. Then the app starts with the shared [ProviderContainer].
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  DeviceUtils.lockPortrait();
  await AppVersion.load(); // sent with every request as X-App-Version

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLogger.error(
      details.exceptionAsString(),
      tag: 'Flutter',
      error: details.exception,
      stack: details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.error(
      'Uncaught error',
      tag: 'Platform',
      error: error,
      stack: stack,
    );
    return true;
  };

  // One container for the whole app; startup code below reads it directly.
  final container = ProviderContainer(overrides: appOverrides);

  final session = container.read(sessionProvider.notifier);
  await session.restore();

  // Organization settings: the saved copy first, so loan maths, limits and
  // checks are right from the first screen, even offline.
  final settings = container.read(appSettingsProvider.notifier);
  await settings.loadSaved();
  // The login answer carries no settings: fetch them after every sign-in.
  container.listen(sessionProvider.select((s) => s.status), (prev, status) {
    if (status == AuthStatus.signedIn && prev != AuthStatus.signedIn) {
      unawaited(settings.refresh());
    }
  });

  // When the refresh token is rejected, move the user to login. This also
  // clears the saved profile (signedOut does it) and the router's redirect
  // opens the login screen.
  ApiClient.instance.onSessionExpired = session.signedOut;
  ApiClient.instance.onAccountDeactivated = session.deactivated;
  ApiClient.instance.onUpdateRequired = container
      .read(appUpdateProvider.notifier)
      .required;

  _startOffline(container);

  // call /api/me on every start; it also brings the settings. Signed out,
  // fetch the public auth settings for the sign-in screens.
  if (container.read(sessionProvider).isLoggedIn) {
    unawaited(refreshSessionProfile(container));
  } else {
    unawaited(settings.refresh());
  }
  await container.read(localeProvider.notifier).init();
  runApp(UncontrolledProviderScope(container: container, child: const App()));
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => showDeviceLanguageNotice(container),
  );
}
