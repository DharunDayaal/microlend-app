import 'dart:math' as math;

import 'package:micro_lending_app/features/loans/domain/entities/loan.dart';

/// The server's state for one week (`weeks[].state`).
enum RepaymentRowState {
  paid,
  partial,
  missed,

  /// The first unpaid week that isn't late yet.
  scheduled,
  upcoming,

  /// Nothing is owed on the loan any more: earlier (larger) payments
  /// cleared this week too. Set on the phone, see [RepaymentRow.settled].
  covered;

  static RepaymentRowState fromApi(String value) =>
      switch (value.toUpperCase()) {
        'PAID' => paid,
        'PARTIAL' => partial,
        'MISSED' => missed,
        'SCHEDULED' => scheduled,
        _ => upcoming,
      };
}

/// One week of a loan as the tracker shows it, from the server's `weeks`.
/// [track] is null for a week that has no track yet.
class RepaymentRow {
  final int week;
  final LoanTrackModel? track;
  final double target;
  final double collected;
  final DateTime due;
  final RepaymentRowState state;

  /// The week is past the loan's term.
  final bool isExtension;

  const RepaymentRow({
    required this.week,
    required this.track,
    required this.target,
    required this.collected,
    required this.due,
    required this.state,
    required this.isExtension,
  });

  double get remaining =>
      state == RepaymentRowState.covered ? 0 : math.max(0, target - collected);

  bool get isPaid => state == RepaymentRowState.paid;

  /// Money is still owed on this week.
  bool get isOwed => !isPaid && remaining > 0;

  /// Late on [asOf] (the day the server worked the schedule out for).
  bool isLateOn(DateTime asOf) => isExtension || due.isBefore(asOf);

  /// [rows] of a loan with [outstanding] left. Once nothing is owed, a week
  /// that wasn't paid on its own is covered, not missed: a borrower who
  /// paid ahead has no late weeks.
  static List<RepaymentRow> settled(
    List<RepaymentRow> rows,
    double outstanding,
  ) {
    if (outstanding > 0) return rows;
    return [
      for (final r in rows)
        r.isPaid ? r : r.copyWith(state: RepaymentRowState.covered),
    ];
  }

  RepaymentRow copyWith({
    LoanTrackModel? track,
    double? collected,
    RepaymentRowState? state,
  }) => RepaymentRow(
    week: week,
    track: track ?? this.track,
    target: target,
    collected: collected ?? this.collected,
    due: due,
    state: state ?? this.state,
    isExtension: isExtension,
  );
}
