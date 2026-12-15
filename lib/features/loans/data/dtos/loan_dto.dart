import 'package:micro_lending_app/core/utils/formatters/currency_formatter.dart';
import 'package:micro_lending_app/core/utils/formatters/date_formatter.dart';
import 'package:micro_lending_app/features/loans/domain/entities/collections_due.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan_quote.dart';
import 'package:micro_lending_app/features/loans/domain/entities/loan_terms.dart';
import 'package:micro_lending_app/features/loans/domain/entities/payment_result.dart';

/// JSON <-> entity mapping for the loans API. Field names and fallbacks are
/// unchanged from the old `fromJson` factories.
abstract final class LoanDto {
  static LoanModel fromJson(Map<String, dynamic> json) {
    final trackList = json['tracks'] as List? ?? [];
    final tracks = trackList
        .map((t) => LoanTrackDto.fromJson(t as Map<String, dynamic>))
        .toList();
    final status = json['status']?.toString() ?? 'UNKNOWN';
    final schedule = LoanScheduleDto.fromJson(
      json['schedule'],
      status: status,
      outstandingAmount: (json['outstanding_amount'] as num? ?? 0).toDouble(),
    );

    return LoanModel(
      id: json['id']?.toString() ?? '',
      customerId: json['customer_id']?.toString() ?? '',
      nominalAmount: (json['nominal_amount'] as num? ?? 0).toInt(),
      upfrontFee: (json['upfront_fee'] as num? ?? 0).toDouble(),
      disbursedAmount: (json['disbursed_amount'] as num? ?? 0).toDouble(),
      totalPayableAmount: (json['total_payable_amount'] as num? ?? 0)
          .toDouble(),
      weeklyPayableAmount: (json['weekly_payable_amount'] as num? ?? 0)
          .toDouble(),
      totalMonths: (json['total_months'] as num? ?? 0).toDouble(),
      totalWeeks: (json['total_weeks'] as num? ?? 0).toInt(),
      status: json['status']?.toString() ?? 'UNKNOWN',
      issuedAt: json['issued_at'] != null
          ? DateTime.parse(json['issued_at'].toString())
          : DateTime.now(),
      issuedByAdminId: json['issued_by_admin_id']?.toString() ?? '',
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'].toString())
          : DateTime.now(),
      owningAdminId: json['owning_admin_id']?.toString() ?? '',
      closedAt: json['closed_at'] != null
          ? DateTime.parse(json['closed_at'].toString())
          : null,

      totalCollected: (json['total_collected'] as num? ?? 0).toDouble(),
      paidWeeks: schedule.paidWeeks,
      partialWeeks: schedule.partialWeeks,
      tracks: tracks,
      outstandingAmount: schedule.outstandingAmount,
      preferredPaymentDay: json['preferred_payment_day']?.toString() ?? '',
      isOverdue: json['is_overdue'] as bool? ?? false,
      customerName: json['customer_name']?.toString(),
      phoneNumber: json['phone_number']?.toString(),
      schedule: schedule,
      weeks: RepaymentRow.settled(
        ScheduleWeekDto.listFromJson(json['weeks'], tracks),
        schedule.outstandingAmount,
      ),
    );
  }

  /// List rows: no tracks and no week rows; the amounts come from `schedule`.
  static LoanModel fromListJson(Map<String, dynamic> json) {
    final double totalPayable = (json['total_payable_amount'] as num? ?? 0)
        .toDouble();
    final double collected = (json['total_collected'] as num? ?? 0).toDouble();
    final status = json['status']?.toString() ?? 'UNKNOWN';
    final schedule = LoanScheduleDto.fromJson(
      json['schedule'],
      status: status,
      outstandingAmount: totalPayable - collected,
    );

    return LoanModel(
      id: json['id']?.toString() ?? '',
      customerId: json['customer_id']?.toString() ?? '',
      nominalAmount: (json['nominal_amount'] as num? ?? 0).toInt(),
      upfrontFee: (json['upfront_fee'] as num? ?? 0).toDouble(),
      disbursedAmount: (json['disbursed_amount'] as num? ?? 0).toDouble(),
      totalPayableAmount: totalPayable,
      weeklyPayableAmount: (json['weekly_payable_amount'] as num? ?? 0)
          .toDouble(),
      totalMonths: (json['total_months'] as num? ?? 0).toDouble(),
      totalWeeks: (json['total_weeks'] as num? ?? 0).toInt(),
      status: json['status']?.toString() ?? 'UNKNOWN',
      issuedAt: json['issued_at'] != null
          ? DateTime.parse(json['issued_at'].toString())
          : DateTime.now(),
      issuedByAdminId: json['issued_by_admin_id']?.toString() ?? '',
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'].toString())
          : DateTime.now(),
      owningAdminId: json['owning_admin_id']?.toString() ?? '',
      closedAt: json['closed_at'] != null
          ? DateTime.parse(json['closed_at'].toString())
          : null,
      totalCollected: collected,
      preferredPaymentDay: json['preferred_payment_day']?.toString() ?? '',
      isOverdue: json['is_overdue'] as bool? ?? false,
      paidWeeks: schedule.paidWeeks,
      partialWeeks: schedule.partialWeeks,
      tracks: const [],
      outstandingAmount: schedule.outstandingAmount,
      customerName: json['customer_name']?.toString() ?? 'N/A',
      phoneNumber: json['phone_number']?.toString() ?? '',
      schedule: schedule,
    );
  }
}

/// `schedule` on a loan. Dates are India calendar dates ("2026-12-17"),
/// read as plain days so no time zone can move them.
abstract final class LoanScheduleDto {
  static LoanSchedule fromJson(
    Object? raw, {
    required String status,
    required double outstandingAmount,
  }) {
    if (raw is! Map<String, dynamic>) {
      return LoanSchedule.missing(
        status: status,
        outstandingAmount: outstandingAmount,
      );
    }
    int i(String key) => (raw[key] as num? ?? 0).toInt();
    int? maybeInt(String key) => (raw[key] as num?)?.toInt();
    double d(String key) => (raw[key] as num? ?? 0).toDouble();

    return LoanSchedule(
      asOf: calendarDate(raw['as_of']) ?? DateTime.now(),
      stage: raw['stage']?.toString() ?? status,
      isOverdue: raw['is_overdue'] as bool? ?? false,
      currentWeek: i('current_week'),
      maturityDate: calendarDate(raw['maturity_date']),
      collectWeek: maybeInt('collect_week'),
      collectDueDate: calendarDate(raw['collect_due_date']),
      nextDueWeek: maybeInt('next_due_week'),
      nextDueDate: calendarDate(raw['next_due_date']),
      nextPaymentDate: calendarDate(raw['next_payment_date']),
      daysLate: i('days_late'),
      overdueAmount: d('overdue_amount'),
      overdueWeeks: i('overdue_weeks'),
      paidWeeks: i('paid_weeks'),
      partialWeeks: i('partial_weeks'),
      outstandingAmount: d('outstanding_amount'),
      completedPercent: i('completed_percent'),
      overduePercent: i('overdue_percent'),
    );
  }

  /// "2026-12-17" → DateTime(2026, 12, 17), a local date with no time.
  static DateTime? calendarDate(Object? value) {
    final parts = value?.toString().split('-');
    if (parts == null || parts.length != 3) return null;
    final [y, m, d] = parts.map(int.tryParse).toList();
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }
}

/// `weeks` on a loan: one row per week the tracker shows.
abstract final class ScheduleWeekDto {
  static List<RepaymentRow> listFromJson(
    Object? raw,
    List<LoanTrackModel> tracks,
  ) {
    if (raw is! List) return const [];
    final trackById = {for (final t in tracks) t.id: t};
    return [
      for (final w in raw.whereType<Map<String, dynamic>>())
        RepaymentRow(
          week: (w['week'] as num? ?? 0).toInt(),
          track: trackById[w['track_id']?.toString()],
          target: (w['target'] as num? ?? 0).toDouble(),
          collected: (w['collected'] as num? ?? 0).toDouble(),
          due: LoanScheduleDto.calendarDate(w['due_date']) ?? DateTime.now(),
          state: RepaymentRowState.fromApi(w['state']?.toString() ?? ''),
          isExtension: w['is_extension'] as bool? ?? false,
        ),
    ];
  }
}

abstract final class LoanTrackDto {
  static LoanTrackModel fromJson(Map<String, dynamic> json) {
    return LoanTrackModel(
      id: json['id']?.toString() ?? '',
      loanId: json['loan_id']?.toString() ?? '',
      weekNumber: (json['week_number'] as num? ?? 0).toInt(),
      totalCollected: (json['total_collected'] as num? ?? 0).toDouble(),
      targetAmount: (json['target_amount'] as num? ?? 0).toDouble(),
      status: json['status']?.toString() ?? 'UNPAID',
      isOverdued: json['is_overdued'] as bool? ?? false,
      remainingBalance: (json['remaining_balance'] as num? ?? 0).toDouble(),
    );
  }
}

abstract final class PaymentDto {
  static PaymentModel fromJson(Map<String, dynamic> json) {
    return PaymentModel(
      id: json['id']?.toString() ?? '',
      trackId: json['track_id']?.toString() ?? '',
      loanId: json['loan_id']?.toString() ?? '',
      amountPaid: CurrencyFormatter.toNum(json['amount_paid']).toDouble(),
      paidAt: DateFormatter.parse(json['paid_at']),
      collectedByAdminId: json['collected_by_admin_id']?.toString() ?? '',
      weekNumber: CurrencyFormatter.toNum(json['week_number']).toInt(),
      flags: [for (final f in json['flags'] as List? ?? const []) f.toString()],
    );
  }
}

abstract final class PaymentResultDto {
  static PaymentResultModel fromJson(Map<String, dynamic> json) {
    final loan = json['loan'] as Map<String, dynamic>;

    final schedule = loan['schedule'];

    return PaymentResultModel(
      track: LoanTrackDto.fromJson(json['track'] as Map<String, dynamic>),
      loanStatus: loan['status'] as String,
      // the server's schedule includes this payment
      loanOutstandingAfter: schedule is Map<String, dynamic>
          ? (schedule['outstanding_amount'] as num? ?? 0).toDouble()
          : ((loan['total_payable_amount'] as num) -
                    (loan['total_collected'] as num? ?? 0))
                .toDouble(),
      replayed: json['replayed'] as bool? ?? false,
      flags: [for (final f in json['flags'] as List? ?? const []) f.toString()],
    );
  }
}

abstract final class CollectionsSummaryDto {
  static Summary fromJson(Map<String, dynamic> json) {
    int i(String key) => CurrencyFormatter.toNum(json[key]).toInt();

    return Summary(
      totalCustomers: i("total_customers"),
      totalActiveLoans: i("active_loans"),
      totalOverdueLoans: i("overdue_loans"),
      totalReferredCustomers: i("referred_customers"),
    );
  }
}

abstract final class LoanQuoteDto {
  static LoanQuote fromJson(Map<String, dynamic> json) {
    double d(String key) => (json[key] as num? ?? 0).toDouble();
    return LoanQuote(
      principal: d('nominal_amount'),
      months: d('total_months'),
      feePercent: d('upfront_fee_percentage'),
      interestPercent: d('interest_percentage'),
      upfrontFee: d('upfront_fee'),
      disbursedAmount: d('disbursed_amount'),
      interest: d('interest'),
      totalPayable: d('total_payable_amount'),
      weeklyPayable: d('weekly_payable_amount'),
      totalWeeks: (json['total_weeks'] as num? ?? 0).toInt(),
      dueDates: [
        for (final day in json['due_dates'] as List? ?? const [])
          ?LoanScheduleDto.calendarDate(day),
      ],
    );
  }
}

abstract final class LoanTermsDto {
  /// Body for the issue-loan call. Optional fields are omitted when null.
  static Map<String, dynamic> issuePayload(
    LoanTerms terms, {
    required String customerId,
    DateTime? issuedAt,
  }) => {
    'customer_id': customerId,
    'nominal_amount': terms.principal,
    'total_months': terms.months,
    'upfront_fee_percentage': terms.feePercent,
    'interest_percentage': terms.interestPercent,
    if (issuedAt != null) 'issued_at': issuedAt.toUtc().toIso8601String(),
  };

  /// Body for the quote call: the same terms, without the customer.
  static Map<String, dynamic> quotePayload(LoanTerms terms) => {
    'nominal_amount': terms.principal,
    'total_months': terms.months,
    'upfront_fee_percentage': terms.feePercent,
    'interest_percentage': terms.interestPercent,
  };
}
