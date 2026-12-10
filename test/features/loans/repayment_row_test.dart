import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/features/loans/domain/entities/repayment_row.dart';

RepaymentRow row(int week, RepaymentRowState state, {double collected = 0}) =>
    RepaymentRow(
      week: week,
      track: null,
      target: 110,
      collected: collected,
      due: DateTime(2026, 11, 3 + 7 * week),
      state: state,
      isExtension: false,
    );

void main() {
  group('RepaymentRow.settled', () {
    // paid off early: ₹200 then ₹900 on a ₹1,100 loan
    final rows = [
      row(1, RepaymentRowState.paid, collected: 200),
      row(2, RepaymentRowState.paid, collected: 900),
      row(3, RepaymentRowState.missed),
      row(4, RepaymentRowState.partial, collected: 50),
      row(5, RepaymentRowState.scheduled),
      row(6, RepaymentRowState.upcoming),
    ];

    test('with nothing owed, unpaid weeks are covered, not missed', () {
      final settled = RepaymentRow.settled(rows, 0);
      expect(settled.map((r) => r.state), [
        RepaymentRowState.paid,
        RepaymentRowState.paid,
        RepaymentRowState.covered,
        RepaymentRowState.covered,
        RepaymentRowState.covered,
        RepaymentRowState.covered,
      ]);
      expect(settled.where((r) => r.isOwed), isEmpty);
      expect(settled[2].remaining, 0);
    });

    test('while money is owed the rows are unchanged', () {
      expect(RepaymentRow.settled(rows, 10), same(rows));
      expect(rows[2].isOwed, true);
    });
  });
}
