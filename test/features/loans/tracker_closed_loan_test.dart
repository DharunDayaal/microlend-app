import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/features/loans/data/loan_providers.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan.dart';
import 'package:micro_lending_app/features/loans/presentation/screens/loan_tracker.dart';
import 'package:micro_lending_app/l10n/app_localizations.dart';
import 'package:micro_lending_app/shared/design_system/theme/theme.dart';

import 'fakes.dart';

LoanTrackModel partial(int week) => LoanTrackModel(
  id: 't$week',
  loanId: 'l1',
  weekNumber: week,
  totalCollected: 40,
  targetAmount: 100,
  status: 'PARTIAL',
  isOverdued: false,
  remainingBalance: 60,
);

void main() {
  Future<void> pump(WidgetTester tester, LoanModel l) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repo = FakeLoanRepository()..loans['l1'] = l;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          loanRepositoryProvider.overrideWithValue(repo),
          borrowerLookupProvider.overrideWithValue(FakeBorrowerLookup()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const LoanTrackerScreen(loanId: 'l1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2)); // calendar prefetch timer
    expect(tester.takeException(), isNull);
  }

  final recordButton = find.text('+ Record Weekly Payment');
  final collectButton = find.textContaining('Collect ₹');

  testWidgets('a paid-off loan shows its state instead of the button', (
    tester,
  ) async {
    await pump(
      tester,
      loan(
        'l1',
        status: 'PAID_OFF',
        outstanding: 0,
        tracks: [for (var w = 1; w <= 12; w++) track(w)],
      ),
    );
    expect(recordButton, findsNothing);
    expect(find.text('Loan paid off'), findsOneWidget);
    expect(
      find.text('No more payments can be recorded on this loan.'),
      findsOneWidget,
    );
    expect(collectButton, findsNothing);
  });

  testWidgets('a loan paid off early: no late weeks, nothing left', (
    tester,
  ) async {
    final now = DateTime.now();
    RepaymentRow week(int w, RepaymentRowState state, double collected) =>
        RepaymentRow(
          week: w,
          track: null,
          target: 100,
          collected: collected,
          due: DateTime(now.year, now.month, now.day - 70 + 7 * w),
          state: state,
          isExtension: false,
        );
    // the server sends weeks 3+ as MISSED; nothing is owed, so the app
    // shows them as covered by the earlier, larger payments
    final l = loan(
      'l1',
      status: 'PAID_OFF',
      outstanding: 0,
      tracks: [track(1), track(2)],
      weeks: RepaymentRow.settled([
        week(1, RepaymentRowState.paid, 600),
        week(2, RepaymentRowState.paid, 600),
        for (var w = 3; w <= 12; w++) week(w, RepaymentRowState.missed, 0),
      ], 0),
    );
    await pump(tester, l);
    expect(find.text('Fully repaid'), findsOneWidget);
    expect(find.text('0 weeks left'), findsOneWidget);
    // walk down the week list: covered weeks, never an unpaid one
    final list = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    var covered = 0;
    for (var i = 0; i < 8; i++) {
      covered += find.text('COVERED').evaluate().length;
      expect(find.text('UNPAID'), findsNothing);
      await tester.drag(list, const Offset(0, -500));
      await tester.pumpAndSettle();
    }
    expect(covered, greaterThan(0));
  });

  testWidgets('an active loan with nothing left owed is shown as paid off', (
    tester,
  ) async {
    await pump(tester, loan('l1', outstanding: 0));
    expect(recordButton, findsNothing);
    expect(find.text('Loan paid off'), findsOneWidget);
  });

  testWidgets('a defaulted loan hides the button and the Collect buttons', (
    tester,
  ) async {
    await pump(
      tester,
      loan('l1', status: 'DEFAULTED', outstanding: 600, tracks: [partial(1)]),
    );
    expect(recordButton, findsNothing);
    expect(find.textContaining('Loan status:'), findsOneWidget);
    expect(collectButton, findsNothing);
  });

  testWidgets('an open loan keeps the button and the Collect buttons', (
    tester,
  ) async {
    final now = DateTime.now();
    await pump(
      tester,
      loan(
        'l1',
        outstanding: 600,
        tracks: [partial(1)],
        // the server's week row for the partly paid week
        weeks: [
          RepaymentRow(
            week: 1,
            track: partial(1),
            target: 100,
            collected: 40,
            due: DateTime(now.year, now.month, now.day + 7),
            state: RepaymentRowState.partial,
            isExtension: false,
          ),
        ],
      ),
    );
    expect(recordButton, findsOneWidget);
    expect(find.text('Loan paid off'), findsNothing);
    await tester.scrollUntilVisible(collectButton.first, 300);
    expect(collectButton, findsWidgets);
  });
}
