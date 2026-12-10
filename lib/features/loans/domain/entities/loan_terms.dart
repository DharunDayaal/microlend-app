import 'package:micro_lending_app/features/settings/domain/app_settings.dart';
import 'package:micro_lending_app/shared/session/models/user_role.dart';
import 'package:micro_lending_app/core/utils/formatters/currency_formatter.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan_quote.dart';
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

  /// The server's numbers for these terms, once they arrive.
  final LoanQuote? quote;

  const LoanTerms({
    required this.principal,
    required this.months,
    required this.feePercent,
    required this.interestPercent,
    this.limits = ProfileLimits.fallback,
    this.quote,
  });

  /// These terms with the server's [quote], if it is for these terms.
  LoanTerms withQuote(LoanQuote? quote) {
    final matches =
        quote != null &&
        quote.isFor(
          principal: principal,
          months: months,
          feePercent: feePercent,
          interestPercent: interestPercent,
        );
    return LoanTerms(
      principal: principal,
      months: months,
      feePercent: feePercent,
      interestPercent: interestPercent,
      limits: limits,
      quote: matches ? quote : null,
    );
  }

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

  // ----- the numbers: the server's quote, or the same maths locally while
  // the quote is on its way (the two always agree) -----

  int get totalWeeks =>
      quote?.totalWeeks ?? LoanHelper.totalWeeksFromMonths(months);

  LoanBreakdown get _preview => LoanHelper.breakdown(
    principal: principal,
    feePercent: feePercent,
    interestPercent: interestPercent,
    totalWeeks: totalWeeks,
  );

  double get upfrontFee => quote?.upfrontFee ?? _preview.upfrontFee;
  double get netDisbursed => quote?.disbursedAmount ?? _preview.disbursedAmount;
  double get interest => quote?.interest ?? _preview.totalInterest;
  double get totalPayable => quote?.totalPayable ?? _preview.totalPayable;
  double get weeklyInstallment =>
      quote?.weeklyPayable ?? _preview.weeklyPayable;

  /// The due date of [week] for a loan issued today: the server's date, or
  /// today + 7 days per week until the quote arrives.
  DateTime dueDate(int week) {
    final dates = quote?.dueDates ?? const <DateTime>[];
    if (week >= 1 && week <= dates.length) return dates[week - 1];
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + 7 * week);
  }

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
