import 'package:micro_lending_app/features/loans/domain/entities/loan_schedule.dart';
import 'package:micro_lending_app/features/settings/domain/app_settings.dart';

/// The money in a loan with some terms.
class LoanBreakdown {
  final double principal;
  final double upfrontFee;
  final double disbursedAmount;
  final double totalInterest;
  final double totalPayable;
  final double weeklyPayable;

  const LoanBreakdown({
    required this.principal,
    required this.upfrontFee,
    required this.disbursedAmount,
    required this.totalInterest,
    required this.totalPayable,
    required this.weeklyPayable,
  });
}

/// The recovery bar, from the server's schedule.
class RecoveryProgress {
  final int completedPercent;
  final int overduePercent;

  /// Money left on late weeks.
  final double overdue;

  const RecoveryProgress({
    required this.completedPercent,
    required this.overduePercent,
    required this.overdue,
  });

  factory RecoveryProgress.of(LoanSchedule schedule) => RecoveryProgress(
    completedPercent: schedule.completedPercent,
    overduePercent: schedule.overduePercent,
    overdue: schedule.overdueAmount,
  );

  double get collectedFraction => completedPercent / 100;
  double get overdueFraction => overduePercent / 100;
}

/// Sample loan previews for the default-terms screens (register, profile,
/// create employee), which show illustrative numbers while the user types.
/// A real loan is previewed with the quote API (POST /api/loans/quote), so
/// what is shown there is exactly what gets saved.
class LoanHelper {
  LoanHelper._();

  /// Same rule as the server:
  /// total_weeks = round(total_months × settings.schedule.weeks_per_month).
  static int totalWeeksFromMonths(double months, {double? weeksPerMonth}) =>
      (months * (weeksPerMonth ?? AppSettings.current.schedule.weeksPerMonth))
          .round();

  /// Same maths as the server: the fee and the interest are a percentage of
  /// the principal, rounded to whole rupees; the weekly amount rounds up.
  static LoanBreakdown breakdown({
    required double principal,
    required double feePercent,
    required double interestPercent,
    required int totalWeeks,
  }) {
    final fee = (principal * feePercent / 100).roundToDouble();
    final interest = (principal * interestPercent / 100).roundToDouble();
    final payable = principal + interest;
    return LoanBreakdown(
      principal: principal,
      upfrontFee: fee,
      disbursedAmount: principal - fee,
      totalInterest: interest,
      totalPayable: payable,
      weeklyPayable: totalWeeks > 0 ? (payable / totalWeeks).ceilToDouble() : 0,
    );
  }
}
