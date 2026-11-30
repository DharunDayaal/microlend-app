import 'package:micro_lending_app/core/network/api_client.dart';
import 'package:micro_lending_app/core/network/api_endpoints.dart';

/// Raw HTTP calls for the organization settings.
class SettingsRemoteDataSource {
  final ApiClient _api;
  const SettingsRemoteDataSource(this._api);

  Future<dynamic> get() => _api.get(ApiEndpoints.settingsGet);

  Future<dynamic> getPublicAuth() =>
      _api.get(ApiEndpoints.settingsPublicAuth, auth: false);

  Future<dynamic> update(Map<String, dynamic> changes, {int? ifMatch}) =>
      _api.patch(
        ApiEndpoints.settingsUpdate,
        data: changes,
        headers: ifMatch == null ? null : {'If-Match': '"$ifMatch"'},
      );
}
