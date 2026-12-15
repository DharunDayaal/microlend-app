import 'package:micro_lending_app/features/settings/domain/app_settings.dart';

abstract interface class SettingsRepository {
  /// GET /api/settings/get (any signed-in user).
  Future<AppSettings> fetch();

  /// GET /api/settings/public/auth (no token): the auth group and the
  /// settings version it belongs to.
  Future<(int, AuthSettings, AppVersionSettings)> fetchPublicAuth();

  /// PATCH /api/settings/update (SUPER_ADMIN). [changes] holds only the
  /// groups and keys that changed. [ifMatch] = the version being edited.
  ///
  /// Throws [SettingsInvalid] (400) or [SettingsConflict] (409); other
  /// failures come through as ApiException.
  Future<AppSettings> update(Map<String, dynamic> changes, {int? ifMatch});
}

/// One failed check from a 400 SETTINGS_INVALID answer.
class SettingsFieldError {
  /// Dotted path, e.g. `presets.upfront_fee_percent[3]` or `limits.min_months`.
  final String field;
  final String rule;
  final String message;

  const SettingsFieldError({
    required this.field,
    required this.rule,
    required this.message,
  });

  /// `presets.upfront_fee_percent[3]` -> `presets.upfront_fee_percent`, so the
  /// error lands on the field that holds the whole list.
  String get key => field.replaceFirst(RegExp(r'\[\d+\]$'), '');
}

/// The server refused the change; nothing was saved.
class SettingsInvalid implements Exception {
  final String message;
  final List<SettingsFieldError> errors;
  const SettingsInvalid(this.message, this.errors);

  @override
  String toString() => 'SettingsInvalid($message, $errors)';
}

/// Someone else saved first. [current] is what is saved now.
class SettingsConflict implements Exception {
  final String message;
  final AppSettings current;
  const SettingsConflict(this.message, this.current);

  @override
  String toString() => 'SettingsConflict($message)';
}
