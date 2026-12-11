import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/features/loans/data/loan_providers.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan.dart';
import 'package:micro_lending_app/features/loans/presentation/screens/loan_tracker.dart';
import 'package:micro_lending_app/features/loans/presentation/widgets/payment_sheet.dart';
import 'package:micro_lending_app/l10n/app_localizations.dart';
import 'package:micro_lending_app/shared/design_system/theme/theme.dart';

import 'fakes.dart';

/// "Record weekly payment" books the week the server chose
/// (`schedule.collect_week`). The rule itself is tested on the server.
void main() {
  List<LoanTrackModel> paidUpTo(int last) => [
    for (var w = 1; w <= last; w++) track(w),
  ];

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  Future<void> openRecordSheet(WidgetTester tester, LoanModel l) async {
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
    await tester.tap(find.text('+ Record Weekly Payment'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  // the stats card behind the sheet also says "Week N of M", so look only
  // inside the sheet
  Finder inSheet(String t) => find.descendant(
    of: find.byType(PaymentSheet),
    matching: find.textContaining(t),
  );

  testWidgets('the button opens the server\'s collect week', (tester) async {
    await openRecordSheet(
      tester,
      loan(
        'l1',
        tracks: paidUpTo(4),
        // week 5 was missed; the server says collect week 6
        schedule: testSchedule(
          collectWeek: 6,
          collectDueDate: today.add(const Duration(days: 2)),
        ),
      ),
    );
    expect(inSheet('Week 6 of 12'), findsOneWidget);
    expect(inSheet('Week 5 '), findsNothing);
  });

  testWidgets('past the term the new week is shown as overdue', (tester) async {
    await openRecordSheet(
      tester,
      loan(
        'l1',
        tracks: paidUpTo(12),
        isOverdue: true,
        schedule: testSchedule(
          isOverdue: true,
          collectWeek: 15,
          collectDueDate: today.add(const Duration(days: 3)),
        ),
      ),
    );
    expect(inSheet('Week 15 of 12'), findsOneWidget);
    expect(inSheet('Overdue — past the 12-week term'), findsOneWidget);
  });

  group('this week already collected', () {
    Future<void> pump(WidgetTester tester, LoanModel l) async {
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
      await tester.pump(const Duration(seconds: 2)); // calendar prefetch
      expect(tester.takeException(), isNull);
    }

    RepaymentRow row(int w, double collected, RepaymentRowState state) =>
        RepaymentRow(
          week: w,
          track: track(w),
          target: 100,
          collected: collected,
          due: today.add(Duration(days: 3 - 7 * (10 - w))),
          state: state,
          isExtension: false,
        );

    // week 10 is due in 3 days and already has money, so the server's
    // collect week is 11: a week that hasn't started
    LoanModel paidThisWeek({double week10 = 100}) => loan(
      'l1',
      tracks: paidUpTo(10),
      weeks: [
        for (var w = 1; w <= 9; w++) row(w, 100, RepaymentRowState.paid),
        row(
          10,
          week10,
          week10 >= 100 ? RepaymentRowState.paid : RepaymentRowState.partial,
        ),
        row(11, 0, RepaymentRowState.scheduled),
        row(12, 0, RepaymentRowState.upcoming),
      ],
      schedule: testSchedule(
        collectWeek: 11,
        collectDueDate: today.add(const Duration(days: 10)),
      ),
    );

    testWidgets('no record button for next week; says when it is due', (
      tester,
    ) async {
      await pump(tester, paidThisWeek());
      expect(find.text('+ Record Weekly Payment'), findsNothing);
      expect(find.text('Week 10 collected'), findsOneWidget);
      expect(find.textContaining('Week 11 is due on'), findsOneWidget);
    });

    testWidgets('a partly paid week points to its own Collect', (tester) async {
      await pump(tester, paidThisWeek(week10: 40));
      expect(find.text('+ Record Weekly Payment'), findsNothing);
      expect(find.text('Week 10 partly paid'), findsOneWidget);
    });

    testWidgets('once week 10 is over, week 11 can be recorded', (
      tester,
    ) async {
      // week 10 fell due yesterday: week 11 is this week
      await openRecordSheet(
        tester,
        loan(
          'l1',
          tracks: paidUpTo(10),
          schedule: testSchedule(
            collectWeek: 11,
            collectDueDate: today.add(const Duration(days: 6)),
          ),
        ),
      );
      expect(inSheet('Week 11 of 12'), findsOneWidget);
    });
  });
}
