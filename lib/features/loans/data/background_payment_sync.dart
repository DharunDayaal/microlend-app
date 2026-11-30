import 'package:micro_lending_app/core/logging/app_logger.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/features/loans/data/payment_outbox.dart';
import 'package:micro_lending_app/features/loans/domain/entities/pending_payment.dart';
import 'package:micro_lending_app/features/loans/domain/loan_repository.dart';
import 'package:micro_lending_app/features/loans/domain/payment_outbox_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The background task's name (Android WorkManager / iOS BGTaskScheduler).
/// iOS also needs it in Info.plist `BGTaskSchedulerPermittedIdentifiers`
/// and AppDelegate.swift.
const kPaymentSyncTask = 'com.thavanai.paymentSync';

/// Says whether the app is open, so the background task and the app never
/// send (and rewrite the queue) at the same time. The app refreshes the
/// mark every few minutes while open; an old mark counts as closed.
class ForegroundMark {
  const ForegroundMark();

  static const _key = 'app_foreground_at';
  static const staleAfter = Duration(minutes: 10);

  Future<void> set() async => (await SharedPreferences.getInstance()).setInt(
    _key,
    DateTime.now().millisecondsSinceEpoch,
  );

  Future<void> clear() async =>
      (await SharedPreferences.getInstance()).remove(_key);

  Future<bool> isOpen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // written by the app, maybe in another isolate
    final at = prefs.getInt(_key);
    if (at == null) return false;
    final age = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(at),
    );
    return age < staleAfter;
  }
}

/// Sends the signed-in collector's waiting payments while the app is closed.
///
/// Returns true when done (or nothing to do), false to have the OS try again
/// later (no network, server trouble). The queue is read again before every
/// change and only the payment just sent is changed, so nothing the app
/// saved meanwhile is lost.
Future<bool> runBackgroundPaymentSync({
  required PaymentOutboxStore store,
  required LoanRepository repo,
  required Future<String?> Function() collectorId,
  required Future<bool> Function() appIsOpen,
}) async {
  if (await appIsOpen()) return true; // the app syncs itself
  final userId = await collectorId();
  if (userId == null) return true; // signed out: waits for the next sign-in

  final tried = <String>{};
  while (true) {
    final next = (await store.read())
        .where(
          (p) =>
              p.collectorId == userId && p.isWaiting && !tried.contains(p.key),
        )
        .firstOrNull;
    if (next == null) return true;
    tried.add(next.key);

    PendingPayment? Function(PendingPayment p) update;
    var retryLater = false;
    try {
      final res = await repo.collectPayment(
        loanId: next.loanId,
        weekNumber: next.weekNumber,
        amount: next.amount,
        idempotencyKey: next.key,
        collectedAt: next.collectedAt,
      );
      // flagged ones stay so the collector sees them; the rest are done
      update = (p) => res.flags.isEmpty ? null : p.copyWith(flags: res.flags);
    } on ApiException catch (e) {
      if (PaymentOutbox.isRetryable(e)) {
        update = (p) => p.copyWith(attempts: p.attempts + 1);
        retryLater = true;
      } else {
        update = (p) => p.copyWith(failure: e.message);
      }
    } catch (e, st) {
      AppLogger.error('Background payment sync failed', error: e, stack: st);
      update = (p) => p.copyWith(attempts: p.attempts + 1);
      retryLater = true;
    }

    final fresh = await store.read();
    await store.write([
      for (final p in fresh)
        if (p.key != next.key) p else ?update(p),
    ]);
    if (retryLater) return false;
  }
}
