import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/core/network/body_unwrap.dart';
import 'package:micro_lending_app/core/utils/json_fields.dart';
import 'package:micro_lending_app/features/settings/data/settings_remote_data_source.dart';
import 'package:micro_lending_app/features/settings/domain/app_settings.dart';
import 'package:micro_lending_app/features/settings/domain/settings_repository.dart';

class SettingsRepositoryImpl implements SettingsRepository {
  final SettingsRemoteDataSource _remote;
  const SettingsRepositoryImpl(this._remote);

  @override
  Future<AppSettings> fetch() async =>
      AppSettings.fromJson(unwrapBody(await _remote.get()));

  @override
  Future<(int, AuthSettings, AppVersionSettings)> fetchPublicAuth() async {
    final body = unwrapBody(await _remote.getPublicAuth());
    return (
      jInt(body['version']),
      AuthSettings.fromJson(jMap(body['auth'])),
      AppVersionSettings.fromJson(jMap(body['app'])),
    );
  }

  @override
  Future<AppSettings> update(
    Map<String, dynamic> changes, {
    int? ifMatch,
  }) async {
    try {
      return AppSettings.fromJson(
        unwrapBody(await _remote.update(changes, ifMatch: ifMatch)),
      );
    } on ApiException catch (e) {
      final body = e.body ?? const <String, dynamic>{};
      if (e.code == 'SETTINGS_INVALID' ||
          (e.statusCode == 400 && body['errors'] is List)) {
        throw SettingsInvalid(e.message, [
          for (final m in jMaps(body['errors']))
            SettingsFieldError(
              field: jStr(m['field']),
              rule: jStr(m['rule']),
              message: jStr(m['message']),
            ),
        ]);
      }
      if (e.code == 'SETTINGS_VERSION_CONFLICT' || e.statusCode == 409) {
        throw SettingsConflict(
          e.message,
          AppSettings.fromJson(jMap(body['data'])),
        );
      }
      rethrow;
    }
  }
}
