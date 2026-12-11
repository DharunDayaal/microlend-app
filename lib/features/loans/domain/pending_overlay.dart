import 'dart:math' as math;

import 'package:micro_lending_app/features/loans/domain/entities/loan.dart';
import 'package:micro_lending_app/features/loans/domain/entities/pending_payment.dart';

/// Shows payments that are saved on the phone but not synced yet on top of
/// what the server (or the offline cache) sent. Rejected
/// ([PendingPayment.isFailed]) ones are left out.
///
/// Only amounts change here. Dates, the stage and the overdue flag stay as
/// the server sent them until the payment syncs and the loan is re-read.
abstract final class PendingOverlay {
  /// [withTracks] is false for list rows, which carry no weekly tracks.
  static LoanModel apply(
    LoanModel loan,
    Iterable<PendingPayment> pending, {
    bool withTracks = true,
  }) {
    final mine =
        pending.where((p) => p.loanId == loan.id && p.isWaiting).toList()
          ..sort((a, b) => a.collectedAt.compareTo(b.collectedAt));
    if (mine.isEmpty) return loan;

    final added = mine.fold<double>(0, (sum, p) => sum + p.amount);
    final outstanding = math.max(loan.outstandingAmount - added, 0.0);
    final collected = loan.totalCollected + added;

    if (!withTracks) {
      return loan.copyWith(
        totalCollected: collected,
        outstandingAmount: outstanding,
        schedule: loan.schedule.copyWith(
          outstandingAmount: outstanding,
          completedPercent: _completedPercent(
            collected,
            loan.totalPayableAmount,
          ),
        ),
      );
    }

    final byWeek = {for (final t in loan.tracks) t.weekNumber: t};
    for (final p in mine) {
      byWeek[p.weekNumber] = track(byWeek[p.weekNumber], p);
    }
    final tracks = byWeek.values.toList()
      ..sort((a, b) => a.weekNumber.compareTo(b.weekNumber));
    final weeks = RepaymentRow.settled(
      _weeksWith(loan.weeks, tracks),
      outstanding,
    );

    return loan.copyWith(
      tracks: tracks,
      weeks: weeks,
      totalCollected: collected,
      outstandingAmount: outstanding,
      schedule: _scheduleWith(loan, weeks, mine, collected, outstanding),
    );
  }

  /// [current] (the server's week, if any) with [p] added to it.
  static LoanTrackModel track(LoanTrackModel? current, PendingPayment p) {
    final target = current?.targetAmount ?? p.weekTarget;
    final collected = (current?.totalCollected ?? 0) + p.amount;
    return LoanTrackModel(
      id: current?.id ?? 'pending-${p.key}',
      loanId: p.loanId,
      weekNumber: p.weekNumber,
      totalCollected: collected,
      targetAmount: target,
      status: collected >= target ? 'PAID' : 'PARTIAL',
      isOverdued: current?.isOverdued ?? false,
      remainingBalance: math.max(target - collected, 0),
      pendingSync: true,
    );
  }

  /// The server's week rows with the pending amounts in them. A pending week
  /// past the last row (paid ahead) gets a row of its own.
  static List<RepaymentRow> _weeksWith(
    List<RepaymentRow> weeks,
    List<LoanTrackModel> tracks,
  ) {
    if (weeks.isEmpty) return weeks;
    final rows = {for (final r in weeks) r.week: r};
    final first = weeks.first;

    for (final t in tracks.where((t) => t.pendingSync)) {
      final state = t.status == 'PAID'
          ? RepaymentRowState.paid
          : RepaymentRowState.partial;
      final row = rows[t.weekNumber];
      rows[t.weekNumber] = row != null
          ? row.copyWith(track: t, collected: t.totalCollected, state: state)
          : RepaymentRow(
              week: t.weekNumber,
              track: t,
              target: t.targetAmount,
              collected: t.totalCollected,
              // weeks are due 7 days apart
              due: first.due.add(
                Duration(days: 7 * (t.weekNumber - first.week)),
              ),
              state: state,
              isExtension: weeks.last.isExtension,
            );
    }
    return rows.values.toList()..sort((a, b) => a.week.compareTo(b.week));
  }

  /// The schedule amounts after the pending payments.
  static LoanSchedule _scheduleWith(
    LoanModel loan,
    List<RepaymentRow> weeks,
    List<PendingPayment> pending,
    double collected,
    double outstanding,
  ) {
    final s = loan.schedule;
    final completed = _completedPercent(collected, loan.totalPayableAmount);

    // "Record payment" moves past the latest week that now has money
    final latestPendingWeek = pending.map((p) => p.weekNumber).reduce(math.max);
    int? collectWeek = s.collectWeek;
    DateTime? collectDue = s.collectDueDate;
    if (collectWeek != null && latestPendingWeek >= collectWeek) {
      final moveBy = latestPendingWeek + 1 - collectWeek;
      collectWeek += moveBy;
      collectDue = collectDue?.add(Duration(days: 7 * moveBy));
    }

    // without week rows there is nothing to recount; keep the server's values
    if (weeks.isEmpty) {
      return s.copyWith(
        outstandingAmount: outstanding,
        completedPercent: completed,
        collectWeek: collectWeek,
        collectDueDate: collectDue,
      );
    }

    final owed = weeks.where((r) => r.isOwed).toList();
    final late = owed.where((r) => r.isLateOn(s.today)).toList();
    final overdue = math.min(
      late.fold<double>(0, (sum, r) => sum + r.remaining),
      outstanding,
    );
    final nextOwed = owed.firstOrNull;

    return s.copyWith(
      outstandingAmount: outstanding,
      completedPercent: completed,
      overdueAmount: overdue,
      overduePercent: _overduePercent(
        overdue,
        loan.totalPayableAmount,
        completed,
      ),
      overdueWeeks: late.length,
      daysLate: late.isEmpty
          ? 0
          : math.max(1, s.today.difference(late.first.due).inDays),
      nextDueWeek: () => nextOwed?.week,
      nextDueDate: () => nextOwed?.due,
      paidWeeks: weeks.where((r) => r.isPaid).length,
      partialWeeks: weeks
          .where((r) => r.state == RepaymentRowState.partial)
          .length,
      collectWeek: collectWeek,
      collectDueDate: collectDue,
    );
  }

  /// Same as the server: never 100 until fully paid.
  static int _completedPercent(double collected, double total) {
    if (total <= 0) return 0;
    if (collected >= total) return 100;
    return math.min(99, (collected / total * 100).round());
  }

  /// Same as the server: at least 1 when anything is late, and never more
  /// than what is left after the completed part.
  static int _overduePercent(double overdue, double total, int completed) {
    if (overdue <= 0 || total <= 0) return 0;
    final percent = math.max(1, (overdue / total * 100).round());
    return math.min(percent, 100 - completed);
  }
}
