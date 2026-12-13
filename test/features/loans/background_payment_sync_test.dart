import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/features/loans/data/background_payment_sync.dart';
import 'package:micro_lending_app/features/loans/domain/entities/payment_result.dart';
import 'package:micro_lending_app/features/loans/domain/entities/pending_payment.dart';

import 'fakes.dart';
import 'offline_fakes.dart';

PendingPayment q(String key, {String user = 'u1'}) => PendingPayment(
  key: key,
  collectorId: user,
  loanId: 'l1',
  weekNumber: 2,
  amount: 100,
  weekTarget: 100,
  collectedAt: DateTime(2026, 11, 24, 9),
);

/// Answers payments from [outcomes] (ApiException thrown, a list of flags,
/// or null = plain success). [during] runs while a request is in flight.
class _Repo extends FakeLoanRepository {
  final List<Object?> outcomes;
  final sent = <String>[];
  Future<void> Function()? during;
  _Repo([List<Object?>? o]) : outcomes = o ?? [];

  @override
  Future<PaymentResultModel> collectPayment({
    required String loanId,
    required int weekNumber,
    required double amount,
    required String idempotencyKey,
    required DateTime collectedAt,
  }) async {
    sent.add(idempotencyKey);
    await during?.call();
    final next = outcomes.isEmpty ? null : outcomes.removeAt(0);
    if (next is ApiException) throw next;
    return PaymentResultModel(
      track: track(weekNumber),
      loanStatus: 'ACTIVE',
      loanOutstandingAfter: 0,
      flags: next is List<String> ? next : const [],
    );
  }
}

void main() {
  Future<bool> run(
    MemoryOutboxStore store,
    _Repo repo, {
    String? user = 'u1',
    bool appOpen = false,
  }) => runBackgroundPaymentSync(
    store: store,
    repo: repo,
    collectorId: () async => user,
    appIsOpen: () async => appOpen,
  );

  test('sends the collector\'s waiting payments with their keys', () async {
    final store = MemoryOutboxStore([q('a'), q('b'), q('other', user: 'u2')]);
    final repo = _Repo();
    expect(await run(store, repo), true);
    expect(repo.sent, ['a', 'b']);
    expect(store.saved.single.key, 'other'); // not theirs: still waiting
  });

  test('does nothing while the app is open, or when signed out', () async {
    final store = MemoryOutboxStore([q('a')]);
    final repo = _Repo();
    expect(await run(store, repo, appOpen: true), true);
    expect(await run(store, repo, user: null), true);
    expect(repo.sent, isEmpty);
    expect(store.saved, hasLength(1));
  });

  test('no network: stops and asks the OS to try again later', () async {
    final store = MemoryOutboxStore([q('a'), q('b')]);
    final repo = _Repo([const ApiException(message: 'offline')]);
    expect(await run(store, repo), false);
    expect(repo.sent, ['a']); // stopped after the first failure
    expect(store.saved.first.attempts, 1);
  });

  test('rejected ones are kept for review; flagged ones too', () async {
    final store = MemoryOutboxStore([q('bad'), q('flag'), q('ok')]);
    final repo = _Repo([
      const ApiException(statusCode: 400, message: 'Amount too high'),
      ['WEEK_ALREADY_PAID'],
      null,
    ]);
    expect(await run(store, repo), true);
    expect(store.saved.map((p) => p.key), ['bad', 'flag']);
    expect(store.saved[0].failure, 'Amount too high');
    expect(store.saved[1].flags, ['WEEK_ALREADY_PAID']);
  });

  test('a payment saved meanwhile is not lost', () async {
    final store = MemoryOutboxStore([q('a')]);
    final repo = _Repo();
    // the app (another isolate) saves one while this request is out
    repo.during = () async {
      if (!store.saved.any((p) => p.key == 'new')) {
        store.saved = [...store.saved, q('new')];
      }
    };
    await run(store, repo);
    expect(repo.sent, ['a', 'new']); // sent too, nothing dropped
    expect(store.saved, isEmpty);
  });
}
