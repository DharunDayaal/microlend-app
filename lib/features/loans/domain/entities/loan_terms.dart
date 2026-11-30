import 'package:micro_lending_app/features/settings/domain/app_settings.dart';
import 'package:micro_lending_app/shared/session/models/user_role.dart';
import 'package:micro_lending_app/core/utils/formatters/currency_formatter.dart';
import 'package:micro_lending_app/features/loans/domain/loan_helper.dart';

class LoanTerms {
  static const double defaultPrincipal = 10000;

  // Starting values when the user has no defaults of their own: the
  // organization's loan defaults.
  static double get fallbackFeePercent =>
      AppSettings.current.loanDefaults.upfrontFeePercent;
  static double get fallbackInterestPercent =>
      AppSettings.current.loanDefaults.interestPercent;
  static double get fallbackMonths =>
      AppSettings.current.loanDefaults.totalMonths;

  final double principal;
  final double months;
  final double feePercent;
  final double interestPercent;

  /// The organization's loan limits (settings). The form is checked against
  /// these, and the server checks them again.
  final ProfileLimits limits;

  const LoanTerms({
    required this.principal,
    required this.months,
    required this.feePercent,
    required this.interestPercent,
    this.limits = ProfileLimits.fallback,
  });

  /// The logged-in user's saved defaults, inside the current limits.
  factory LoanTerms.fromDefaults(
    AdminUser? user, {
    double principal = defaultPrincipal,
  }) {
    final limits = AppSettings.current.limits;
    return LoanTerms(
      // keeps the starting amount inside the allowed range
      principal: principal
          .clamp(limits.minPrincipal, limits.maxPrincipal)
          .toDouble(),
      months: user?.defaultTotalMonths ?? fallbackMonths,
      feePercent: user?.defaultUpfrontFeePercentage ?? fallbackFeePercent,
      interestPercent:
          user?.defaultInterestPercentage ?? fallbackInterestPercent,
      limits: limits,
    );
  }

  // ----- derived: all of it comes from LoanHelper, so the formula lives once -----

  int get totalWeeks => LoanHelper.totalWeeksFromMonths(months);

  LoanBreakdown get breakdown => LoanHelper.breakdown(
    principal: principal,
    feePercent: feePercent,
    interestPercent: interestPercent,
    totalWeeks: totalWeeks,
  );

  double get upfrontFee => breakdown.upfrontFee;
  double get netDisbursed => breakdown.disbursedAmount;
  double get interest => breakdown.totalInterest;
  double get totalPayable => breakdown.totalPayable;
  double get weeklyInstallment => breakdown.weeklyPayable;

  static String _n(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toString();

  String? get error {
    final l = limits;
    if (principal < l.minPrincipal) {
      return 'Minimum amount is ${CurrencyFormatter.format(l.minPrincipal)}';
    }
    if (principal > l.maxPrincipal) {
      return 'Maximum amount is ${CurrencyFormatter.format(l.maxPrincipal)}';
    }
    if (months < l.minMonths) {
      return 'Term must be at least ${_n(l.minMonths)} months';
    }
    if (months > l.maxMonths) {
      return 'Term can be at most ${_n(l.maxMonths)} months';
    }
    if (feePercent < 0 || feePercent > l.maxFeePercent) {
      return 'Processing fee must be between 0% and ${_n(l.maxFeePercent)}%';
    }
    if (interestPercent < 0 || interestPercent > l.maxInterestPercent) {
      return 'Interest must be between 0% and ${_n(l.maxInterestPercent)}%';
    }
    return null;
  }

  bool get isValid => error == null;

  bool sameRatesAs(LoanTerms o) =>
      feePercent == o.feePercent &&
      interestPercent == o.interestPercent &&
      months == o.months;

  LoanTerms copyWith({
    double? principal,
    double? months,
    double? feePercent,
    double? interestPercent,
  }) {
    return LoanTerms(
      principal: principal ?? this.principal,
      months: months ?? this.months,
      feePercent: feePercent ?? this.feePercent,
      interestPercent: interestPercent ?? this.interestPercent,
      limits: limits,
    );
  }
}
