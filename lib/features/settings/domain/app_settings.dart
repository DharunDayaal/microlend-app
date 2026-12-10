import 'package:micro_lending_app/core/utils/formatters/date_formatter.dart';
import 'package:micro_lending_app/shared/session/models/profile_limits.dart';

export 'package:micro_lending_app/shared/session/models/profile_limits.dart';

/// The organization-wide settings (GET /api/settings/get). Every signed-in
/// user reads them; only a SUPER_ADMIN changes them.
///
/// Missing or malformed keys fall back to the values below, which match the
/// server's defaults, so an older server or a partial answer still works.
class AppSettings {
  /// 0 = nothing from the server yet (built-in defaults).
  final int version;
  final DateTime? updatedAt;
  final String? updatedBy;
  final ProfileLimits limits;
  final LoanDefaultsSettings loanDefaults;
  final PresetSettings presets;
  final ScheduleSettings schedule;
  final OfflineSettings offline;
  final AuthSettings auth;
  final AppVersionSettings app;

  const AppSettings({
    this.version = 0,
    this.updatedAt,
    this.updatedBy,
    this.limits = ProfileLimits.fallback,
    this.loanDefaults = const LoanDefaultsSettings(),
    this.presets = const PresetSettings(),
    this.schedule = const ScheduleSettings(),
    this.offline = const OfflineSettings(),
    this.auth = const AuthSettings(),
    this.app = const AppVersionSettings(),
  });

  static const fallback = AppSettings();

  /// The settings in use right now, for plain Dart code outside the widget
  /// tree (loan maths, the offline payment window, password checks).
  /// Only [AppSettingsController] sets it; widgets watch the provider.
  static AppSettings current = fallback;

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    version: _int(j['version'], 0),
    updatedAt: DateFormatter.parse(j['updated_at']),
    updatedBy: j['updated_by']?.toString(),
    limits: ProfileLimits.fromJson(_map(j['limits'])),
    loanDefaults: LoanDefaultsSettings.fromJson(_map(j['loan_defaults'])),
    presets: PresetSettings.fromJson(_map(j['presets'])),
    schedule: ScheduleSettings.fromJson(_map(j['schedule'])),
    offline: OfflineSettings.fromJson(_map(j['offline'])),
    auth: AuthSettings.fromJson(_map(j['auth'])),
    app: AppVersionSettings.fromJson(_map(j['app'])),
  );

  Map<String, dynamic> toJson() => {
    'version': version,
    'updated_at': updatedAt?.toUtc().toIso8601String(),
    'updated_by': updatedBy,
    'limits': limits.toJson(),
    'loan_defaults': loanDefaults.toJson(),
    'presets': presets.toJson(),
    'schedule': schedule.toJson(),
    'offline': offline.toJson(),
    'auth': auth.toJson(),
    'app': app.toJson(),
  };

  AppSettings copyWith({AuthSettings? auth, AppVersionSettings? app}) =>
      AppSettings(
        version: version,
        updatedAt: updatedAt,
        updatedBy: updatedBy,
        limits: limits,
        loanDefaults: loanDefaults,
        presets: presets,
        schedule: schedule,
        offline: offline,
        auth: auth ?? this.auth,
        app: app ?? this.app,
      );
}

/// Starting loan terms for accounts registered after a change.
class LoanDefaultsSettings {
  final double interestPercent;
  final double upfrontFeePercent;
  final double totalMonths;

  const LoanDefaultsSettings({
    this.interestPercent = 10,
    this.upfrontFeePercent = 5,
    this.totalMonths = 2.5,
  });

  static const _d = LoanDefaultsSettings();

  factory LoanDefaultsSettings.fromJson(Map<String, dynamic> j) =>
      LoanDefaultsSettings(
        interestPercent: _dbl(j['interest_percent'], _d.interestPercent),
        upfrontFeePercent: _dbl(j['upfront_fee_percent'], _d.upfrontFeePercent),
        totalMonths: _dbl(j['total_months'], _d.totalMonths),
      );

  Map<String, dynamic> toJson() => {
    'interest_percent': interestPercent,
    'upfront_fee_percent': upfrontFeePercent,
    'total_months': totalMonths,
  };
}

/// Quick-pick chips and the sample loan in previews. Display only.
class PresetSettings {
  final List<double> interestPercent;
  final List<double> upfrontFeePercent;
  final List<double> totalMonths;
  final double previewPrincipal;

  const PresetSettings({
    this.interestPercent = const [8, 10, 12.5, 15.5],
    this.upfrontFeePercent = const [2.5, 5, 7.5, 10],
    this.totalMonths = const [2, 2.5, 3, 4],
    this.previewPrincipal = 10000,
  });

  static const _d = PresetSettings();

  factory PresetSettings.fromJson(Map<String, dynamic> j) => PresetSettings(
    interestPercent: _list(j['interest_percent'], _d.interestPercent),
    upfrontFeePercent: _list(j['upfront_fee_percent'], _d.upfrontFeePercent),
    totalMonths: _list(j['total_months'], _d.totalMonths),
    previewPrincipal: _dbl(j['preview_principal'], _d.previewPrincipal),
  );

  Map<String, dynamic> toJson() => {
    'interest_percent': interestPercent,
    'upfront_fee_percent': upfrontFeePercent,
    'total_months': totalMonths,
    'preview_principal': previewPrincipal,
  };
}

/// Loan maths shared with the server.
class ScheduleSettings {
  /// total_weeks = round(total_months × weeksPerMonth)
  final double weeksPerMonth;

  /// Weeks after the last instalment before a loan counts as overdue.
  final int overdueGraceWeeks;

  const ScheduleSettings({this.weeksPerMonth = 4, this.overdueGraceWeeks = 0});

  static const _d = ScheduleSettings();

  factory ScheduleSettings.fromJson(Map<String, dynamic> j) => ScheduleSettings(
    weeksPerMonth: _dbl(j['weeks_per_month'], _d.weeksPerMonth),
    overdueGraceWeeks: _int(j['overdue_grace_weeks'], _d.overdueGraceWeeks),
  );

  Map<String, dynamic> toJson() => {
    'weeks_per_month': weeksPerMonth,
    'overdue_grace_weeks': overdueGraceWeeks,
  };
}

/// Payments recorded without a connection.
class OfflineSettings {
  /// The server refuses a payment whose collected_at is older than this.
  final int paymentMaxAgeDays;

  /// Collectors are warned this many days before that.
  final int paymentWarnBeforeDays;

  const OfflineSettings({
    this.paymentMaxAgeDays = 7,
    this.paymentWarnBeforeDays = 2,
  });

  static const _d = OfflineSettings();

  factory OfflineSettings.fromJson(Map<String, dynamic> j) => OfflineSettings(
    paymentMaxAgeDays: _int(j['payment_max_age_days'], _d.paymentMaxAgeDays),
    paymentWarnBeforeDays: _int(
      j['payment_warn_before_days'],
      _d.paymentWarnBeforeDays,
    ),
  );

  Map<String, dynamic> toJson() => {
    'payment_max_age_days': paymentMaxAgeDays,
    'payment_warn_before_days': paymentWarnBeforeDays,
  };
}

/// Sign-in, register and approval. Also served without a token
/// (GET /api/settings/public/auth).
class AuthSettings {
  final int otpResendSeconds;
  final int otpResendStepSeconds;
  final int passwordMinLength;
  final bool passwordRequireUpper;
  final bool passwordRequireNumber;
  final bool passwordRequireSymbol;
  final int approvalReviewHoursMin;
  final int approvalReviewHoursMax;

  const AuthSettings({
    this.otpResendSeconds = 30,
    this.otpResendStepSeconds = 30,
    this.passwordMinLength = 8,
    this.passwordRequireUpper = true,
    this.passwordRequireNumber = true,
    this.passwordRequireSymbol = true,
    this.approvalReviewHoursMin = 24,
    this.approvalReviewHoursMax = 48,
  });

  static const _d = AuthSettings();

  /// Wait before the next code, after [resends] resends.
  int otpWaitAfter(int resends) =>
      otpResendSeconds + resends * otpResendStepSeconds;

  factory AuthSettings.fromJson(Map<String, dynamic> j) => AuthSettings(
    otpResendSeconds: _int(j['otp_resend_seconds'], _d.otpResendSeconds),
    otpResendStepSeconds: _int(
      j['otp_resend_step_seconds'],
      _d.otpResendStepSeconds,
    ),
    passwordMinLength: _int(j['password_min_length'], _d.passwordMinLength),
    passwordRequireUpper: _bool(
      j['password_require_upper'],
      _d.passwordRequireUpper,
    ),
    passwordRequireNumber: _bool(
      j['password_require_number'],
      _d.passwordRequireNumber,
    ),
    passwordRequireSymbol: _bool(
      j['password_require_symbol'],
      _d.passwordRequireSymbol,
    ),
    approvalReviewHoursMin: _int(
      j['approval_review_hours_min'],
      _d.approvalReviewHoursMin,
    ),
    approvalReviewHoursMax: _int(
      j['approval_review_hours_max'],
      _d.approvalReviewHoursMax,
    ),
  );

  Map<String, dynamic> toJson() => {
    'otp_resend_seconds': otpResendSeconds,
    'otp_resend_step_seconds': otpResendStepSeconds,
    'password_min_length': passwordMinLength,
    'password_require_upper': passwordRequireUpper,
    'password_require_number': passwordRequireNumber,
    'password_require_symbol': passwordRequireSymbol,
    'approval_review_hours_min': approvalReviewHoursMin,
    'approval_review_hours_max': approvalReviewHoursMax,
  };
}

/// The forced update. Also served without a token
/// (GET /api/settings/public/auth). An empty [minVersion] blocks nothing.
class AppVersionSettings {
  final String minVersion;
  final String latestVersion;
  final String androidUrl;
  final String iosUrl;

  const AppVersionSettings({
    this.minVersion = '',
    this.latestVersion = '',
    this.androidUrl = '',
    this.iosUrl = '',
  });

  factory AppVersionSettings.fromJson(Map<String, dynamic> j) =>
      AppVersionSettings(
        minVersion: j['min_version']?.toString() ?? '',
        latestVersion: j['latest_version']?.toString() ?? '',
        androidUrl: j['android_url']?.toString() ?? '',
        iosUrl: j['ios_url']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
    'min_version': minVersion,
    'latest_version': latestVersion,
    'android_url': androidUrl,
    'ios_url': iosUrl,
  };
}

// ---- lenient readers: a bad value falls back instead of failing ----

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

double _dbl(dynamic v, double fallback) {
  final n = v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
  return (n == null || !n.isFinite) ? fallback : n;
}

int _int(dynamic v, int fallback) {
  final n = v is num ? v : num.tryParse('${v ?? ''}');
  return n == null ? fallback : n.round();
}

bool _bool(dynamic v, bool fallback) => v is bool ? v : fallback;

List<double> _list(dynamic v, List<double> fallback) {
  if (v is! List) return fallback;
  final out = [
    for (final e in v)
      if (e is num && e.isFinite) e.toDouble(),
  ];
  return out.isEmpty ? fallback : (out..sort());
}
