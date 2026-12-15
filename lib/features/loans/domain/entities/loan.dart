import 'package:micro_lending_app/features/loans/domain/entities/loan_schedule.dart';
import 'package:micro_lending_app/features/loans/domain/entities/repayment_row.dart';

export 'package:micro_lending_app/features/loans/domain/entities/loan_schedule.dart';
export 'package:micro_lending_app/features/loans/domain/entities/repayment_row.dart';

/// Loan entities used across the app. Plain Dart: no JSON here.
/// Parsing lives in `features/loans/data/dtos/loan_dto.dart`.
class LoanModel {
  final String id;
  final String customerId;
  final int nominalAmount;
  final double upfrontFee;
  final double disbursedAmount;
  final double totalPayableAmount;
  final double weeklyPayableAmount;
  final double totalMonths;
  final int totalWeeks;
  final String status;
  final DateTime issuedAt;
  final String issuedByAdminId;
  final DateTime updatedAt;
  final String owningAdminId;
  final DateTime? closedAt;
  final double totalCollected;
  final int paidWeeks;
  final int partialWeeks;
  final List<LoanTrackModel> tracks;
  final double outstandingAmount;
  final String preferredPaymentDay;
  final bool isOverdue;
  final String? customerName;
  final String? phoneNumber;

  /// Stage, overdue, next due, progress: worked out by the server.
  final LoanSchedule schedule;

  /// Every week row the tracker shows. Sent with loan details and
  /// collections due; empty on list rows.
  final List<RepaymentRow> weeks;

  const LoanModel({
    required this.id,
    required this.customerId,
    required this.nominalAmount,
    required this.upfrontFee,
    required this.disbursedAmount,
    required this.totalPayableAmount,
    required this.weeklyPayableAmount,
    required this.totalMonths,
    required this.totalWeeks,
    required this.status,
    required this.issuedAt,
    required this.issuedByAdminId,
    required this.updatedAt,
    required this.owningAdminId,
    this.closedAt,
    required this.totalCollected,
    required this.paidWeeks,
    required this.partialWeeks,
    required this.tracks,
    required this.outstandingAmount,
    required this.preferredPaymentDay,
    required this.isOverdue,
    this.customerName,
    this.phoneNumber,
    required this.schedule,
    this.weeks = const [],
  });

  /// The week "Record payment" would book hasn't started yet: the week
  /// before it is still this week (due today or later) and already has
  /// money. Recording now would pay a future week, so the app doesn't offer
  /// it until that week begins.
  bool get collectWeekIsAhead {
    final week = schedule.collectWeek;
    if (week == null || week <= 1) return false;
    return !dueDateOf(week - 1).isBefore(schedule.today);
  }

  /// The due date of [week], from the server's week rows. A week past the
  /// rows steps on from the server's collect week (weeks are 7 days apart).
  DateTime dueDateOf(int week) {
    for (final row in weeks) {
      if (row.week == week) return row.due;
    }
    final s = schedule;
    if (s.collectWeek != null && s.collectDueDate != null) {
      return s.collectDueDate!.add(Duration(days: 7 * (week - s.collectWeek!)));
    }
    if (weeks.isNotEmpty) {
      return weeks.last.due.add(Duration(days: 7 * (week - weeks.last.week)));
    }
    final issued = issuedAt.toLocal();
    return DateTime(issued.year, issued.month, issued.day + 7 * week);
  }

  LoanModel copyWith({
    List<LoanTrackModel>? tracks,
    double? totalCollected,
    double? outstandingAmount,
    String? status,
    bool? isOverdue,
    LoanSchedule? schedule,
    List<RepaymentRow>? weeks,
  }) {
    return LoanModel(
      id: id,
      customerId: customerId,
      nominalAmount: nominalAmount,
      upfrontFee: upfrontFee,
      disbursedAmount: disbursedAmount,
      totalPayableAmount: totalPayableAmount,
      weeklyPayableAmount: weeklyPayableAmount,
      totalMonths: totalMonths,
      totalWeeks: totalWeeks,
      status: status ?? this.status,
      issuedAt: issuedAt,
      issuedByAdminId: issuedByAdminId,
      updatedAt: updatedAt,
      owningAdminId: owningAdminId,
      closedAt: closedAt,
      totalCollected: totalCollected ?? this.totalCollected,
      paidWeeks: paidWeeks,
      partialWeeks: partialWeeks,
      tracks: tracks ?? this.tracks,
      outstandingAmount: outstandingAmount ?? this.outstandingAmount,
      preferredPaymentDay: preferredPaymentDay,
      isOverdue: isOverdue ?? this.isOverdue,
      customerName: customerName,
      phoneNumber: phoneNumber,
      schedule: schedule ?? this.schedule,
      weeks: weeks ?? this.weeks,
    );
  }
}

class LoanTrackModel {
  final String id;
  final String loanId;
  final int weekNumber;
  final double totalCollected;
  final double targetAmount;
  final String status;
  final bool isOverdued;
  final double remainingBalance;
  final bool? success;

  /// Includes a payment saved on this phone that hasn't synced yet.
  final bool pendingSync;

  const LoanTrackModel({
    required this.id,
    required this.loanId,
    required this.weekNumber,
    required this.totalCollected,
    required this.targetAmount,
    required this.status,
    required this.isOverdued,
    required this.remainingBalance,
    this.success,
    this.pendingSync = false,
  });
}

class PaymentModel {
  final String id;
  final String trackId;
  final String loanId;
  final double amountPaid;
  final DateTime? paidAt;
  final String collectedByAdminId;
  final int weekNumber;

  /// Server review flags (e.g. `WEEK_ALREADY_PAID`); empty for most.
  final List<String> flags;

  const PaymentModel({
    required this.id,
    required this.trackId,
    required this.loanId,
    required this.amountPaid,
    required this.paidAt,
    required this.collectedByAdminId,
    required this.weekNumber,
    this.flags = const [],
  });
}
