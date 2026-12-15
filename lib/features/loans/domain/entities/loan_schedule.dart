/// The schedule values the server works out for a loan (`schedule` in every
/// loan response). The app shows them as they are and never recomputes the
/// date rules; dates are India calendar dates with no time part.
class LoanSchedule {
  /// The day these values were worked out for.
  final DateTime asOf;

  /// The day to judge lateness on: the phone's today, or [asOf] if later.
  /// A saved answer (offline) has an old [asOf]; weeks due since then are
  /// late now, even though the server hasn't said so yet.
  DateTime get today {
    final now = DateTime.now();
    final local = DateTime(now.year, now.month, now.day);
    return local.isAfter(asOf) ? local : asOf;
  }

  /// ACTIVE, OVERDUE, PAID_OFF, CLOSED or DEFAULTED. ACTIVE becomes OVERDUE
  /// as soon as a week is late.
  final String stage;

  /// The term plus the grace weeks has ended with money still owed.
  final bool isOverdue;
  final int currentWeek;
  final DateTime? maturityDate;

  /// The week "Record payment" uses, and its due date. Null when the loan
  /// takes no payments.
  final int? collectWeek;
  final DateTime? collectDueDate;

  /// The oldest week with money left. Null when nothing is owed.
  final int? nextDueWeek;
  final DateTime? nextDueDate;

  /// The customer's next collection day (today included), or the next due
  /// date when they have no collection day.
  final DateTime? nextPaymentDate;
  final int daysLate;

  /// Money left on late weeks, never more than the outstanding amount.
  final double overdueAmount;
  final int overdueWeeks;
  final int paidWeeks;
  final int partialWeeks;
  final double outstandingAmount;

  /// Never 100 until the loan is fully paid.
  final int completedPercent;

  /// At least 1 when anything is late.
  final int overduePercent;

  const LoanSchedule({
    required this.asOf,
    required this.stage,
    required this.isOverdue,
    required this.currentWeek,
    required this.maturityDate,
    required this.collectWeek,
    required this.collectDueDate,
    required this.nextDueWeek,
    required this.nextDueDate,
    required this.nextPaymentDate,
    required this.daysLate,
    required this.overdueAmount,
    required this.overdueWeeks,
    required this.paidWeeks,
    required this.partialWeeks,
    required this.outstandingAmount,
    required this.completedPercent,
    required this.overduePercent,
  });

  /// For an answer that carries no schedule (only an older server or saved
  /// answer): nothing late, nothing to collect until the loan is re-read.
  factory LoanSchedule.missing({
    required String status,
    required double outstandingAmount,
  }) => LoanSchedule(
    asOf: DateTime.now(),
    stage: status,
    isOverdue: false,
    currentWeek: 1,
    maturityDate: null,
    collectWeek: null,
    collectDueDate: null,
    nextDueWeek: null,
    nextDueDate: null,
    nextPaymentDate: null,
    daysLate: 0,
    overdueAmount: 0,
    overdueWeeks: 0,
    paidWeeks: 0,
    partialWeeks: 0,
    outstandingAmount: outstandingAmount,
    completedPercent: 0,
    overduePercent: 0,
  );

  /// Loans that can still take payments.
  bool get isOpen => stage == 'ACTIVE' || stage == 'OVERDUE';

  bool get isLate => stage == 'OVERDUE';

  LoanSchedule copyWith({
    int? collectWeek,
    DateTime? collectDueDate,
    int? Function()? nextDueWeek,
    DateTime? Function()? nextDueDate,
    int? daysLate,
    double? overdueAmount,
    int? overdueWeeks,
    int? paidWeeks,
    int? partialWeeks,
    double? outstandingAmount,
    int? completedPercent,
    int? overduePercent,
  }) => LoanSchedule(
    asOf: asOf,
    stage: stage,
    isOverdue: isOverdue,
    currentWeek: currentWeek,
    maturityDate: maturityDate,
    collectWeek: collectWeek ?? this.collectWeek,
    collectDueDate: collectDueDate ?? this.collectDueDate,
    nextDueWeek: nextDueWeek != null ? nextDueWeek() : this.nextDueWeek,
    nextDueDate: nextDueDate != null ? nextDueDate() : this.nextDueDate,
    nextPaymentDate: nextPaymentDate,
    daysLate: daysLate ?? this.daysLate,
    overdueAmount: overdueAmount ?? this.overdueAmount,
    overdueWeeks: overdueWeeks ?? this.overdueWeeks,
    paidWeeks: paidWeeks ?? this.paidWeeks,
    partialWeeks: partialWeeks ?? this.partialWeeks,
    outstandingAmount: outstandingAmount ?? this.outstandingAmount,
    completedPercent: completedPercent ?? this.completedPercent,
    overduePercent: overduePercent ?? this.overduePercent,
  );
}
