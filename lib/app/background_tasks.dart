import 'dart:io';
import 'dart:ui';

import 'package:micro_lending_app/core/app_version/app_version.dart';
import 'package:micro_lending_app/core/logging/app_logger.dart';
import 'package:micro_lending_app/core/network/api_client.dart';
import 'package:micro_lending_app/core/storage/data_cipher.dart';
import 'package:micro_lending_app/core/storage/session_storage.dart';
import 'package:micro_lending_app/core/storage/token_storage.dart';
import 'package:micro_lending_app/features/loans/data/background_payment_sync.dart';
import 'package:micro_lending_app/features/loans/data/file_payment_outbox_store.dart';
import 'package:micro_lending_app/features/loans/data/loan_repository_impl.dart';
import 'package:micro_lending_app/features/loans/data/sources/loan_remote_data_source.dart';
import 'package:workmanager/workmanager.dart';

/// Runs in a background isolate started by the OS (app closed or in the
/// background). Must be a top-level function.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, _) async {
    DartPluginRegistrant.ensureInitialized();
    if (task != kPaymentSyncTask) return true;
    await AppVersion.load(); // sent with every request
    final cipher = DataCipher(const SecureDataKeyStore());
    try {
      return await runBackgroundPaymentSync(
        store: FilePaymentOutboxStore(cipher),
        repo: LoanRepositoryImpl(LoanRemoteDataSource(ApiClient.instance)),
        collectorId: () async {
          if (!await TokenStorage.instance.hasSession) return null;
          return (await SessionStorage(cipher).read())?.id;
        },
        appIsOpen: const ForegroundMark().isOpen,
      );
    } catch (e, st) {
      AppLogger.error('Background task failed', error: e, stack: st);
      return false; // try again later
    }
  });
}

/// Background work only exists on phones.
bool get _supported => Platform.isAndroid || Platform.isIOS;

Future<void> initBackgroundTasks() async {
  if (!_supported) return;
  await Workmanager().initialize(backgroundDispatcher);
}

/// Asks the OS to send waiting payments once there's a network, even if
/// the app is closed. iOS decides when it runs (often within hours, sooner
/// while charging); Android usually runs it soon after a network appears.
Future<void> schedulePaymentSync() async {
  if (!_supported) return;
  final network = Constraints(networkType: NetworkType.connected);
  try {
    if (Platform.isIOS) {
      await Workmanager().registerProcessingTask(
        kPaymentSyncTask,
        kPaymentSyncTask,
        constraints: network,
      );
    } else {
      await Workmanager().registerOneOffTask(
        kPaymentSyncTask,
        kPaymentSyncTask,
        constraints: network,
        existingWorkPolicy: ExistingWorkPolicy.replace,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 1),
      );
    }
  } catch (e, st) {
    AppLogger.error('Could not schedule payment sync', error: e, stack: st);
  }
}
