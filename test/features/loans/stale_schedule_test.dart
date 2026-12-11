import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan_schedule.dart';
import 'package:micro_lending_app/features/loans/domain/entities/repayment_row.dart';
import 'package:micro_lending_app/features/loans/presentation/models/loan_snapshot.dart';

import 'fakes.dart';

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime daysAgo(int n) => DateTime(today.year, today.month, today.day - n);

  RepaymentRow week(int w, DateTime due, RepaymentRowState state) =>
      RepaymentRow(
        week: w,
        track: null,
        target: 100,
        collected: 0,
        due: due,
        state: state,
        isExtension: false,
      );

  test('a saved schedule judges lateness on the phone\'s today', () {
    // saved 3 days ago (offline since); week 1 fell due 2 days ago
    final l = loan(
      'l1',
      schedule: testSchedule(asOf: daysAgo(3)),
      weeks: [
        week(1, daysAgo(2), RepaymentRowState.scheduled),
        week(
          2,
          DateTime(today.year, today.month, today.day + 5),
          RepaymentRowState.upcoming,
        ),
      ],
    );
    expect(l.schedule.today, today);
    final s = LoanSnapshot.of(l);
    expect(s.pastDueRows.map((r) => r.week), [1]);
    expect(s.nextUpcoming?.week, 2);
  });

  test('a server date ahead of the phone is kept', () {
    final ahead = DateTime(today.year, today.month, today.day + 1);
    expect(testSchedule(asOf: ahead).today, ahead);
  });

  test('without the server\'s maturity date, the last week\'s due date', () {
    final l = loan(
      'l1',
      issuedAt: DateTime(2026, 12, 1),
      schedule: LoanSchedule.missing(status: 'ACTIVE', outstandingAmount: 1),
    );
    // 12 weeks after 1 Dec, not the issue date
    expect(LoanSnapshot.of(l).maturityDate, DateTime(2027, 2, 23));
  });
}
