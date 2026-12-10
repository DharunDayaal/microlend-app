/// What the server would save for some loan terms issued today
/// (POST /api/loans/quote). Due dates are India calendar dates.
class LoanQuote {
  final double principal;
  final double months;
  final double feePercent;
  final double interestPercent;

  final double upfrontFee;
  final double disbursedAmount;
  final double interest;
  final double totalPayable;
  final double weeklyPayable;
  final int totalWeeks;
  final List<DateTime> dueDates;

  const LoanQuote({
    required this.principal,
    required this.months,
    required this.feePercent,
    required this.interestPercent,
    required this.upfrontFee,
    required this.disbursedAmount,
    required this.interest,
    required this.totalPayable,
    required this.weeklyPayable,
    required this.totalWeeks,
    required this.dueDates,
  });

  /// The quote is for exactly these terms (not for older ones still in
  /// flight while the user kept typing).
  bool isFor({
    required double principal,
    required double months,
    required double feePercent,
    required double interestPercent,
  }) =>
      this.principal == principal &&
      this.months == months &&
      this.feePercent == feePercent &&
      this.interestPercent == interestPercent;
}
