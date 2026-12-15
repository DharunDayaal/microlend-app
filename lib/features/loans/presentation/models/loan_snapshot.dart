import 'dart:math' as math;

export 'package:micro_lending_app/features/loans/domain/entities/loan_stage.dart';

import 'package:flutter/material.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan_stage.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';

/// How a stage looks. The one place that maps status to label, colour and icon.
class LoanStatusView {
  final String label;
  final Color color;
  final IconData icon;

  /// Open loans (active or overdue) are the ones that take payments.
  final bool isOpen;

  const LoanStatusView({
    required this.label,
    required this.color,
    required this.icon,
    required this.isOpen,
  });

  static LoanStatusView of(LoanStage stage) => switch (stage) {
    LoanStage.active => const LoanStatusView(
      label: 'ACTIVE',
      color: AppColors.success,
      icon: Icons.autorenew_rounded,
      isOpen: true,
    ),
    LoanStage.overdue => const LoanStatusView(
      label: 'OVERDUE',
      color: AppColors.progressDanger,
      icon: Icons.error_outline,
      isOpen: true,
    ),
    LoanStage.paidOff => const LoanStatusView(
      label: 'PAID OFF',
      color: AppColors.success,
      icon: Icons.verified_outlined,
      isOpen: false,
    ),
    LoanStage.closed => const LoanStatusView(
      label: 'CLOSED',
      color: AppColors.darkOnSurfaceMuted,
      icon: Icons.lock_outline,
      isOpen: false,
    ),
    LoanStage.defaulted => const LoanStatusView(
      label: 'DEFAULTED',
      color: AppColors.progressDanger,
      icon: Icons.cancel_outlined,
      isOpen: false,
    ),
    LoanStage.unknown => const LoanStatusView(
      label: 'UNKNOWN',
      color: AppColors.darkOnSurfaceMuted,
      icon: Icons.help_outline,
      isOpen: false,
    ),
  };
}

/// Everything the detail screen shows, read from the server's `schedule`
/// and `weeks` for one loan. Only the choice of rows to show is made here.
class LoanSnapshot {
  final LoanModel loan;
  final LoanStage stage;
  final List<RepaymentRow> rows;
  final List<RepaymentRow> owedRows; // open loans only: weeks with money left
  final List<RepaymentRow> pastDueRows; // owed weeks whose date has passed
  final RepaymentRow? nextUpcoming; // first owed week that isn't due yet
  final double overdueAmount; // capped at the outstanding balance
  final int daysLate;
  final int paidWeeks;

  const LoanSnapshot._({
    required this.loan,
    required this.stage,
    required this.rows,
    required this.owedRows,
    required this.pastDueRows,
    required this.nextUpcoming,
    required this.overdueAmount,
    required this.daysLate,
    required this.paidWeeks,
  });

  factory LoanSnapshot.of(LoanModel loan) {
    final schedule = loan.schedule;
    final rows = loan.weeks;
    final stage = loanStageOf(schedule.stage);

    final owed = LoanStatusView.of(stage).isOpen
        ? rows.where((r) => r.isOwed).toList()
        : <RepaymentRow>[];
    bool isLate(RepaymentRow r) => r.isLateOn(schedule.today);

    return LoanSnapshot._(
      loan: loan,
      stage: stage,
      rows: rows,
      owedRows: owed,
      pastDueRows: owed.where(isLate).toList(),
      nextUpcoming: owed.where((r) => !isLate(r)).firstOrNull,
      overdueAmount: schedule.overdueAmount,
      daysLate: schedule.daysLate,
      paidWeeks: schedule.paidWeeks,
    );
  }

  LoanStatusView get view => LoanStatusView.of(stage);
  bool get isOpen => view.isOpen;

  /// Oldest week that still has money left. The primary button collects on it.
  RepaymentRow? get firstOwed => owedRows.isEmpty ? null : owedRows.first;

  bool get hasBanner => stage != LoanStage.active && stage != LoanStage.unknown;

  /// The last week's due date; without the server's date, worked out from
  /// the weeks (not the issue date).
  DateTime get maturityDate =>
      loan.schedule.maturityDate ?? loan.dueDateOf(loan.totalWeeks);

  int get hiddenPastDue => math.max(0, pastDueRows.length - 3);

  /// The few rows worth showing on the detail page: what is overdue, what is
  /// next, and the last paid week for context. Closed loans show the last 3.
  List<RepaymentRow> get previewRows {
    if (rows.isEmpty) return const [];
    if (!isOpen) return rows.length <= 3 ? rows : rows.sublist(rows.length - 3);

    final weeks = <int>{};
    for (final r in pastDueRows.take(3)) {
      weeks.add(r.week);
    }
    if (nextUpcoming != null) weeks.add(nextUpcoming!.week);
    if (weeks.length < 3) {
      final lastPaid = rows
          .where((r) => r.state == RepaymentRowState.paid)
          .lastOrNull;
      if (lastPaid != null) weeks.add(lastPaid.week);
    }
    if (weeks.isEmpty) {
      return rows.length <= 3 ? rows : rows.sublist(rows.length - 3);
    }

    return rows.where((r) => weeks.contains(r.week)).toList();
  }
}
