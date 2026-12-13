import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/features/loans/data/payment_outbox.dart';
import 'package:micro_lending_app/features/loans/domain/entities/pending_payment.dart';
import 'package:micro_lending_app/features/loans/presentation/widgets/sync_review_sheet.dart';
import 'package:micro_lending_app/l10n/app_localizations.dart';
import 'package:micro_lending_app/shared/design_system/theme/theme.dart';

import 'fakes.dart';
import 'offline_fakes.dart';

PendingPayment item(
  String key, {
  String? failure,
  List<String> flags = const [],
}) => PendingPayment(
  key: key,
  collectorId: 'u1',
  loanId: 'loan-$key',
  weekNumber: 2,
  amount: 100,
  weekTarget: 100,
  collectedAt: DateTime(2026, 11, 28, 10),
  failure: failure,
  flags: flags,
);

void main() {
  Future<(ProviderContainer, MemoryOutboxStore)> open(
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = MemoryOutboxStore([
      item('bad', failure: 'Amount too high'),
      item('flag', flags: ['WEEK_ALREADY_PAID']),
      item('waiting'),
    ]);
    final c = await offlineContainer(
      repo: FakeLoanRepository(),
      store: store,
      offline: true,
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: SyncReviewSheet()),
        ),
      ),
    );
    await tester.pump();
    return (c, store);
  }

  Future<void> swipeLeft(WidgetTester tester, String key) async {
    await tester.drag(
      find.byKey(ValueKey('review-$key')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('swipe a rejected payment away; Undo brings it back in place', (
    tester,
  ) async {
    final (c, store) = await open(tester);
    await swipeLeft(tester, 'bad');
    expect(c.read(paymentOutboxProvider).failed, isEmpty);
    expect(find.text('Removed from the list'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(c.read(paymentOutboxProvider).failed.single.key, 'bad');
    expect(store.saved.map((p) => p.key), ['bad', 'flag', 'waiting']);
    expect(find.byKey(const ValueKey('review-bad')), findsOneWidget);
  });

  testWidgets('swipe a flagged payment to mark it reviewed', (tester) async {
    final (c, store) = await open(tester);
    await swipeLeft(tester, 'flag');
    expect(c.read(paymentOutboxProvider).flagged, isEmpty);
    expect(find.text('Marked as reviewed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6)); // Undo window passes
    await tester.pumpAndSettle();
    expect(store.saved.map((p) => p.key), ['bad', 'waiting']);
  });

  testWidgets('the button does the same, with Undo too', (tester) async {
    final (c, _) = await open(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Remove'));
    await tester.pumpAndSettle();
    expect(c.read(paymentOutboxProvider).failed, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(c.read(paymentOutboxProvider).failed, hasLength(1));
  });

  test('restore never duplicates an item that is already back', () async {
    final store = MemoryOutboxStore([item('a', failure: 'x')]);
    final c = await offlineContainer(
      repo: FakeLoanRepository(),
      store: store,
      offline: true,
    );
    final box = c.read(paymentOutboxProvider.notifier);
    final p = store.saved.single;
    await box.restore(p, at: 0);
    expect(store.saved, hasLength(1));
  });
}
