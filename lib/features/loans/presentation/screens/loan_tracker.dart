import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:micro_lending_app/features/loans/presentation/formatting/payment_flags.dart';
import 'package:micro_lending_app/l10n/l10n_ext.dart';
import 'package:micro_lending_app/core/utils/formatters/date_formatter.dart';
import 'package:micro_lending_app/shared/design_system/styles/spacing_style.dart';
import 'package:micro_lending_app/shared/widgets/app_button.dart';
import 'package:micro_lending_app/shared/widgets/app_icon_button.dart';
import 'package:micro_lending_app/shared/widgets/app_name_card.dart';
import 'package:micro_lending_app/features/loans/presentation/widgets/payment_sheet.dart';
import 'package:micro_lending_app/shared/widgets/app_skeleton.dart';
import 'package:micro_lending_app/shared/widgets/app_status_chip.dart';
import 'package:micro_lending_app/shared/widgets/recovery_progress_card.dart';
import 'package:micro_lending_app/features/loans/presentation/widgets/repayment_track_list.dart';
import 'package:micro_lending_app/shared/widgets/state_views.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan_stage.dart';
import 'package:micro_lending_app/l10n/l10n_labels.dart';
import 'package:micro_lending_app/features/loans/domain/entities/payment_result.dart';
import 'package:micro_lending_app/features/loans/presentation/controllers/loan_with_borrower_controller.dart';
import 'package:micro_lending_app/shared/design_system/constants/alphas.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';
import 'package:micro_lending_app/core/utils/formatters/currency_formatter.dart';
import 'package:micro_lending_app/core/utils/formatters/text_formatter.dart';
import 'package:micro_lending_app/features/loans/domain/loan_helper.dart';
import 'package:micro_lending_app/shared/helpers/snackbar_helper.dart';

class LoanTrackerScreen extends ConsumerStatefulWidget {
  final String loanId;
  const new({super.key, required this.loanId});

  @override
  ConsumerState<LoanTrackerScreen> createState() => _LoanTrackerScreenState();
}

class _LoanTrackerScreenState extends ConsumerState<LoanTrackerScreen> {
  /// A payment was recorded here, so the previous screen must reload.
  bool _changed = false;

  void _close() => context.pop(_changed);

  LoanWithBorrowerState get _h =>
      ref.read(loanWithBorrowerProvider(widget.loanId));
  LoanWithBorrowerController get _ctrl =>
      ref.read(loanWithBorrowerProvider(widget.loanId).notifier);

  Future<void> _retry() => _ctrl.load();

  Future<void> _applyPayment(PaymentResultModel result) async {
    if (_h.loan == null) return;
    _changed = true;
    if (mounted) {
      if (result.isQueued) {
        AppSnackbar.info(context, context.l10n.paySavedOffline);
      } else if (result.flags.isNotEmpty) {
        AppSnackbar.warning(
          context,
          context.l10n.payRecordedFlagged(
            paymentFlagsText(context.l10n, result.flags),
          ),
        );
      } else {
        AppSnackbar.success(context, context.l10n.trackerPaymentSuccess);
      }
    }
    await _ctrl.applyPayment(result);
  }

  Future<void> _recordNewPayment() async {
    final loan = _h.loan;
    if (loan == null) return;

    final status = loan.status.toUpperCase();
    if (status != 'ACTIVE' && status != 'OVERDUE') {
      AppSnackbar.info(context, context.l10n.trackerOnlyOpenLoans);
      return;
    }

    if (loan.outstandingAmount <= 0) {
      AppSnackbar.info(context, context.l10n.trackerNothingLeft);
      return;
    }

    // The server's collect week: the next scheduled week. Missed weeks are
    // not back-filled from here (use Collect on that week instead).
    final weekNumber = loan.schedule.collectWeek;
    if (weekNumber == null) {
      AppSnackbar.info(context, context.l10n.trackerOnlyOpenLoans);
      return;
    }
    if (loan.collectWeekIsAhead) return; // the bar says when it opens
    final result = await PaymentSheet.showForWeek(
      context,
      customerId: _h.borrower?.id ?? '',
      customerName: _h.borrower?.customerName ?? '',
      loan: loan,
      weekNumber: weekNumber,
    );

    if (result != null) await _applyPayment(result);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(loanWithBorrowerProvider(widget.loanId));
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final loan = _h.loan;

    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: AppIconButton(icon: Icons.arrow_back_ios, onPressed: _close),
          title: Text(context.l10n.commonBack, style: textTheme.bodyLarge),
          titleSpacing: 2,
        ),
        body: SafeArea(
          bottom: false, // the bottom bar handles the bottom inset
          child: _h.isLoading
              ? const _TrackerLoading()
              : loan == null
              ? Padding(
                  padding: const EdgeInsets.all(AppSizes.md),
                  child: ErrorView(
                    message: _h.error ?? context.l10n.loanLoadFailed,
                    onRetry: _retry,
                  ),
                )
              // One scroll view: the header scrolls away with the tracks,
              // so the page fits any screen height.
              : CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.all(AppSizes.md),
                      sliver: SliverMainAxisGroup(
                        slivers: [
                          SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _userDetailSection(textTheme),
                                AppGap.h16,
                                _loanStatsSection(),
                                AppGap.h16,
                                RecoveryProgressCard(
                                  progress: RecoveryProgress.of(loan.schedule),
                                ),
                                AppGap.h16,
                              ],
                            ),
                          ),
                          _RepaymentTracks(
                            loan: loan,
                            onCollect: !_takesPayments(loan)
                                ? null
                                : (row) async {
                                    final paymentResult =
                                        await PaymentSheet.showForWeek(
                                          context,
                                          customerId: _h.borrower?.id ?? '',
                                          customerName:
                                              _h.borrower?.customerName ?? '',
                                          loan: loan,
                                          weekNumber: row.week,
                                        );

                                    if (paymentResult != null) {
                                      await _applyPayment(paymentResult);
                                    }
                                  },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        bottomNavigationBar: ClipRect(
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(AppSizes.md),
                  // a closed or paid-off loan shows its state, not a button
                  child: loan != null && !_takesPayments(loan)
                      ? _ClosedLoanBar(loan: loan)
                      : loan != null && loan.collectWeekIsAhead
                      ? _WeekCollectedBar(loan: loan)
                      : AppButton(
                          label: context.l10n.trackerRecordWeekly,
                          onPressed: loan == null ? null : _recordNewPayment,
                          prefixIcon: Icons.credit_card_outlined,
                          radius: AppSizes.md,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One of the principal / total due / tenure figures. A third of the row
  /// each; the value scales down rather than overflow on narrow screens.
  Widget _figure(
    TextTheme textTheme,
    String label,
    String value,
    CrossAxisAlignment align,
  ) {
    return Expanded(
      child: Column(
        crossAxisAlignment: align,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelLarge?.copyWith(
              color: AppColors.darkOnSurfaceMuted,
            ),
          ),
          _Fit(
            alignment: switch (align) {
              CrossAxisAlignment.start => Alignment.centerLeft,
              CrossAxisAlignment.end => Alignment.centerRight,
              _ => Alignment.center,
            },
            child: Text(
              value,
              style: textTheme.titleLarge?.copyWith(
                color: AppColors.lightBorderStrong,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _userDetailSection(TextTheme textTheme) {
    return _WidgetContainer(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AppNameCard(name: _h.borrower?.customerName ?? ''),
              SizedBox(width: AppSizes.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _h.borrower?.customerName ?? '',
                      style: textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    AppGap.h4,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      spacing: AppSizes.sm,
                      children: [
                        Flexible(
                          child: AppChip(
                            label: context.l10n.trackerCycle(
                              _h.borrower?.creditHistory.totalLoans ?? 0,
                            ),
                            radius: AppSizes.sm,
                            backgroundColor: AppColors.darkHint.withAlpha(
                              AppAlphas.badgeFill,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                context.l10n.trackerActiveLoan,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  color: AppColors.darkOnSurfaceMuted,
                                ),
                              ),
                              Text(
                                TextFormatter.dummyId(_h.loan?.id ?? '', "#LN"),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              AppGap.w12,
              Flexible(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.l10n.trackerWeeklyTarget,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        color: AppColors.darkOnSurfaceMuted,
                      ),
                    ),
                    _Fit(
                      alignment: Alignment.centerRight,
                      child: Text(
                        CurrencyFormatter.format(
                          _h.loan?.weeklyPayableAmount ?? 0,
                        ),
                        style: textTheme.titleLarge?.copyWith(
                          color: AppColors.success,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          AppGap.h16,
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: AppColors.darkBackground,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              spacing: AppSizes.sm,
              children: [
                _figure(
                  textTheme,
                  context.l10n.trackerPrincipal,
                  CurrencyFormatter.format(_h.loan?.disbursedAmount),
                  CrossAxisAlignment.start,
                ),
                _figure(
                  textTheme,
                  context.l10n.trackerTotalDue,
                  CurrencyFormatter.format(_h.loan?.totalPayableAmount),
                  CrossAxisAlignment.center,
                ),
                _figure(
                  textTheme,
                  context.l10n.trackerTenure,
                  context.l10n.loanWeeksCount(_h.loan?.totalWeeks ?? 0),
                  CrossAxisAlignment.end,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _loanStatsSection() {
    final loan = _h.loan;
    final totalWeeks = loan?.totalWeeks ?? 0;
    final isOverdue = loan?.schedule.isOverdue ?? false;
    final outstanding = loan?.outstandingAmount ?? 0;
    final weekly = loan?.weeklyPayableAmount ?? 0;

    // nothing left to pay, however early or late it was paid
    final settled = loan != null && outstanding <= 0;

    // instalments still needed to clear the balance
    final weeksLeft = settled || weekly <= 0
        ? 0
        : (outstanding / weekly).ceil();
    final due = _nextDue(loan);

    String collectedFooter;
    Color? collectedFooterColor;
    if (settled) {
      collectedFooter = context.l10n.trackerFullyRepaid;
      collectedFooterColor = AppColors.success;
    } else if (isOverdue) {
      collectedFooter = context.l10n.payWeekOfTotal(
        loan!.schedule.currentWeek,
        totalWeeks,
      );
      collectedFooterColor = AppColors.danger;
    } else {
      // the week of the term we are in (the server's count)
      collectedFooter = context.l10n.payWeekOfTotal(
        math.min(loan?.schedule.currentWeek ?? 0, totalWeeks),
        totalWeeks,
      );
      collectedFooterColor = null;
    }

    return Row(
      spacing: AppSizes.md,
      children: [
        Expanded(
          child: _StatCard(
            title: context.l10n.trackerCollected,
            content: loan?.totalCollected ?? 0,
            contentColor: AppColors.synced,
            footerText: collectedFooter,
            footerColor: collectedFooterColor,
            icon: Icons.check_circle_outline,
            iconColor: AppColors.success,
          ),
        ),
        Expanded(
          child: _StatCard(
            title: context.l10n.loanOutstanding,
            content: loan?.outstandingAmount ?? 0,
            contentColor: AppColors.progressWarning,
            footerText: context.l10n.trackerWeeksLeft(weeksLeft),
            icon: Icons.hourglass_top_rounded,
            iconColor: AppColors.progressWarning,
          ),
        ),
        Expanded(
          child: _StatCard(
            title: due.title,
            titleColor: due.color,
            content: due.amount,
            footerText: due.footer,
            footerColor: due.color,
            icon: due.icon,
            iconColor: due.color ?? AppColors.darkOnSurfaceMuted,
          ),
        ),
      ],
    );
  }

  _DueInfo _nextDue(LoanModel? loan) {
    if (loan == null) {
      return _DueInfo(
        title: context.l10n.trackerNextDue,
        footer: "--",
        icon: Icons.event_outlined,
      );
    }

    final schedule = loan.schedule;
    final nextWeek = schedule.nextDueWeek ?? schedule.collectWeek;
    final dueDate = schedule.nextDueDate ?? schedule.collectDueDate;

    if (schedule.nextDueWeek == null && loan.outstandingAmount <= 0) {
      return _DueInfo(
        title: context.l10n.trackerAllPaid,
        footer: context.l10n.trackerLoanCompleted,
        icon: Icons.verified_outlined,
        color: AppColors.success,
      );
    }
    if (nextWeek == null || dueDate == null) {
      return _DueInfo(
        title: context.l10n.trackerNextDue,
        footer: "--",
        icon: Icons.event_outlined,
      );
    }

    // Weeks are late: show everything owed for them, not just the oldest week.
    if (schedule.overdueAmount > 0) {
      return _DueInfo(
        title: context.l10n.statusOverdue,
        footer: context.l10n.trackerOverdueWeeksLate(
          schedule.overdueWeeks,
          schedule.daysLate,
        ),
        icon: Icons.error_outline_rounded,
        color: AppColors.danger,
        amount: schedule.overdueAmount,
      );
    }

    final row = loan.weeks.where((r) => r.week == nextWeek).firstOrNull;
    final amount = (row != null && row.remaining > 0)
        ? row.remaining
        : loan.weeklyPayableAmount;

    // days from the server's "today" to the due date
    final diff = dueDate.difference(schedule.today).inDays;
    final label = context.l10n.trackerWeekShortDate(
      nextWeek,
      DateFormat('d MMM').format(dueDate),
    );

    if (schedule.isOverdue || diff < 0) {
      return _DueInfo(
        title: context.l10n.statusOverdue,
        footer: diff < 0
            ? context.l10n.trackerDaysLate(nextWeek, schedule.daysLate)
            : label,
        icon: Icons.error_outline_rounded,
        color: AppColors.danger,
        amount: amount,
      );
    }
    if (diff == 0) {
      return _DueInfo(
        title: context.l10n.trackerDueToday,
        footer: label,
        icon: Icons.ring_volume_rounded,
        color: AppColors.danger,
        amount: amount,
      );
    }
    if (diff == 1) {
      return _DueInfo(
        title: context.l10n.trackerDueTomorrow,
        footer: label,
        icon: Icons.notifications_active_outlined,
        color: AppColors.progressWarning,
        amount: amount,
      );
    }
    return _DueInfo(
      title: context.l10n.trackerNextDue,
      footer: label,
      icon: Icons.event_outlined,
      amount: amount,
    );
  }
}

class _WidgetContainer extends StatelessWidget {
  final Widget child;
  const _WidgetContainer({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.darkBorder.withAlpha(AppAlphas.badgeFill),
        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
      ),
      child: child,
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final num content;
  final String footerText;
  final Color? titleColor;
  final Color? contentColor;
  final Color? footerColor;
  final IconData icon;
  final Color iconColor;
  const _StatCard({
    required this.title,
    required this.content,
    required this.footerText,
    this.titleColor,
    this.contentColor,
    this.footerColor,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return _WidgetContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSizes.xs,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: textTheme.labelMedium?.copyWith(
                    color: titleColor ?? AppColors.darkOnSurfaceMuted,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(icon, size: AppSizes.lg, color: iconColor),
            ],
          ),
          Text(
            CurrencyFormatter.format(content),
            style: textTheme.headlineSmall?.copyWith(color: contentColor),
          ),
          Text(
            footerText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: footerColor ?? AppColors.darkOnSurfaceMuted,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _DueInfo {
  final String title;
  final String footer;
  final Color? color;
  final IconData icon;
  final num amount;
  const _DueInfo({
    required this.title,
    required this.footer,
    required this.icon,
    this.color,
    this.amount = 0,
  });
}

/// Only open loans (active or overdue) with money still owed take payments.
bool _takesPayments(LoanModel loan) {
  final stage = loanStageOf(loan.status);
  return (stage == LoanStage.active || stage == LoanStage.overdue) &&
      loan.outstandingAmount > 0;
}

/// Replaces "Record weekly payment" on a loan that can't take payments,
/// so a paid-off loan never looks like it still owes money.
class _ClosedLoanBar extends StatelessWidget {
  final LoanModel loan;
  const _ClosedLoanBar({required this.loan});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final stage = loanStageOf(loan.status);
    final paidOff = stage == LoanStage.paidOff || loan.outstandingAmount <= 0;

    final (Color color, IconData icon) = paidOff
        ? (AppColors.success, Icons.check_circle_rounded)
        : stage == LoanStage.defaulted
        ? (AppColors.progressDanger, Icons.block_rounded)
        : (AppColors.darkOnSurfaceMuted, Icons.lock_outline_rounded);

    return _StatusBar(
      color: color,
      icon: icon,
      title: paidOff
          ? l.trackerClosedPaidOff
          : l.trackerClosedStatus(stage.l10nLabel(context)),
      body: l.trackerClosedNoPayments,
    );
  }
}

/// Replaces "Record weekly payment" once this week already has money:
/// recording now would pay next week, which hasn't started.
class _WeekCollectedBar extends StatelessWidget {
  final LoanModel loan;
  const _WeekCollectedBar({required this.loan});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final next = loan.schedule.collectWeek!;
    final week = next - 1;
    final date = DateFormatter.dayMonth(loan.dueDateOf(next));
    final row = loan.weeks.where((r) => r.week == week).firstOrNull;
    // a partly paid week is finished from its own row (Collect)
    final partial = row != null && row.isOwed;

    return _StatusBar(
      color: partial ? AppColors.warning : AppColors.success,
      icon: partial ? Icons.schedule_rounded : Icons.check_circle_rounded,
      title: partial
          ? l.trackerWeekPartlyPaid(week)
          : l.trackerWeekCollected(week),
      body: partial
          ? l.trackerCollectRestBelow(week, next, date)
          : l.trackerNextWeekDue(next, date),
    );
  }
}

class _StatusBar extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String body;
  const _StatusBar({
    required this.color,
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSizes.md,
          vertical: AppSizes.sm + 4,
        ),
        decoration: BoxDecoration(
          color: color.withAlpha(AppAlphas.watermark),
          borderRadius: BorderRadius.circular(AppSizes.md),
          border: Border.all(color: color.withAlpha(AppAlphas.borderTint)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: AppSizes.iconMd),
            AppGap.w12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyLarge?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelMedium?.copyWith(
                      color: AppColors.darkOnSurfaceMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RepaymentTracks extends StatelessWidget {
  final LoanModel loan;

  /// Null when the loan can't take payments: no Collect buttons.
  final void Function(RepaymentRow row)? onCollect;
  const _RepaymentTracks({required this.loan, required this.onCollect});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final rows = loan.weeks;

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.l10n.trackerWeeklyTracks,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      context.l10n.trackerInstallmentsPlanned(loan.totalWeeks),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        color: AppColors.stepCurrentLabel,
                      ),
                    ),
                  ],
                ),
              ),
              AppGap.w8,
              AppChip(
                label: context.l10n.trackerLedger,
                backgroundColor: AppColors.darkBorder.withAlpha(
                  AppAlphas.badgeFill,
                ),
                textStyle: textTheme.labelMedium?.copyWith(
                  color: AppColors.stepCurrentLabel,
                ),
                leading: Icon(
                  Icons.receipt_long_outlined,
                  color: AppColors.stepCurrentLabel,
                  size: AppSizes.xl,
                ),
              ),
            ],
          ),
        ),
        const SliverToBoxAdapter(child: AppGap.h16),
        SliverList.separated(
          itemCount: rows.length,
          separatorBuilder: (_, _) => AppGap.h8,
          itemBuilder: (context, index) => RepaymentTrackCard(
            row: rows[index],
            totalWeeks: loan.totalWeeks,
            onCollect: onCollect == null ? null : () => onCollect!(rows[index]),
          ),
        ),
      ],
    );
  }
}

class _UserDetailSectionLoading extends StatelessWidget {
  const _UserDetailSectionLoading();

  @override
  Widget build(BuildContext context) {
    return _WidgetContainer(
      child: AppShimmer(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SkeletonBox(
                  width: 48,
                  height: 48,
                  radius: AppSizes.radiusLg,
                ),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SkeletonBox(width: 120, height: 16),
                      AppGap.h8,
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        spacing: AppSizes.sm,
                        children: [
                          const SkeletonBox(
                            width: 65,
                            height: 24,
                            radius: AppSizes.radiusSm,
                          ),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                SkeletonBox(width: 50, height: 10),
                                SizedBox(height: 4),
                                SkeletonBox(width: 65, height: 12),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                AppGap.w12,
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    SkeletonBox(width: 75, height: 12),
                    SizedBox(height: 6),
                    SkeletonBox(width: 60, height: 20),
                  ],
                ),
              ],
            ),
            AppGap.h16,
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSizes.md),
              decoration: BoxDecoration(
                color: AppColors.darkBackground,
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      SkeletonBox(width: 50, height: 12),
                      SizedBox(height: 6),
                      SkeletonBox(width: 70, height: 18),
                    ],
                  ),
                  const Spacer(),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      SkeletonBox(width: 55, height: 12),
                      SizedBox(height: 6),
                      SkeletonBox(width: 70, height: 18),
                    ],
                  ),
                  const Spacer(),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: const [
                      SkeletonBox(width: 45, height: 12),
                      SizedBox(height: 6),
                      SkeletonBox(width: 60, height: 18),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoanStatsSectionLoading extends StatelessWidget {
  const _LoanStatsSectionLoading();

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: AppSizes.md,
      children: const [
        Expanded(child: _StatCardLoading()),
        Expanded(child: _StatCardLoading()),
        Expanded(child: _StatCardLoading()),
      ],
    );
  }
}

class _StatCardLoading extends StatelessWidget {
  const _StatCardLoading();

  @override
  Widget build(BuildContext context) {
    return _WidgetContainer(
      child: AppShimmer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: AppSizes.xs,
          children: const [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: SkeletonBox(width: 60, height: 12)),
                SizedBox(width: AppSizes.sm),
                SkeletonBox(
                  width: AppSizes.lg,
                  height: AppSizes.lg,
                  radius: AppSizes.radiusSm,
                ),
              ],
            ),
            SkeletonBox(width: 80, height: 22),
            SkeletonBox(width: 70, height: 12),
          ],
        ),
      ),
    );
  }
}

class _RepaymentTracksSkeleton extends StatelessWidget {
  final int count;
  const _RepaymentTracksSkeleton({this.count = 6});

  static const _widths = [96.0, 120.0, 84.0, 110.0, 100.0, 90.0];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 24,
          child: AppShimmer(
            child: Row(
              children: const [
                SkeletonBox(width: 130, height: 14, radius: 4),
                SizedBox(width: AppSizes.sm),
                SkeletonBox(width: 44, height: 20, radius: AppSizes.radiusSm),
              ],
            ),
          ),
        ),
        AppGap.h12,
        for (var i = 0; i < count; i++) ...[
          if (i > 0) AppGap.h8,
          _TrackCardSkeleton(subWidth: _widths[i % _widths.length]),
        ],
      ],
    );
  }
}

class _TrackCardSkeleton extends StatelessWidget {
  final double subWidth;
  const _TrackCardSkeleton({required this.subWidth});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.md,
        vertical: AppSizes.sm + 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.darkRim.withAlpha(AppAlphas.badgeFill),
        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
      ),
      child: AppShimmer(
        // only layout widgets and SkeletonBox inside
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // row 1: week chip, amount + date, status chip
            SizedBox(
              height: 24,
              child: Row(
                children: [
                  const SkeletonBox(
                    width: 44,
                    height: 22,
                    radius: AppSizes.radiusSm,
                  ),
                  AppGap.w8,
                  const Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SkeletonBox(width: 150, height: 16, radius: 4),
                    ),
                  ),
                  AppGap.w8,
                  const SkeletonBox(
                    width: 64,
                    height: 20,
                    radius: AppSizes.radiusSm,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            // row 2: reference text on the left, status text on the right
            SizedBox(
              height: 16,
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SkeletonBox(
                        width: subWidth,
                        height: 10,
                        radius: 4,
                      ),
                    ),
                  ),
                  AppGap.w8,
                  const SkeletonBox(width: 72, height: 10, radius: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The loading layout. Not scrollable, but clipped, so a short screen just
/// shows less of it instead of overflowing.
class _TrackerLoading extends StatelessWidget {
  const _TrackerLoading();

  @override
  Widget build(BuildContext context) {
    return const SingleChildScrollView(
      physics: NeverScrollableScrollPhysics(),
      padding: EdgeInsets.all(AppSizes.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _UserDetailSectionLoading(),
          AppGap.h16,
          _LoanStatsSectionLoading(),
          AppGap.h16,
          RecoveryProgressCardSkeleton(),
          AppGap.h16,
          _RepaymentTracksSkeleton(count: 7),
        ],
      ),
    );
  }
}

/// Shrinks a single line (an amount) to fit, never grows it.
class _Fit extends StatelessWidget {
  final Widget child;
  final AlignmentGeometry alignment;
  const _Fit({required this.child, this.alignment = Alignment.centerLeft});

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: child);
}
