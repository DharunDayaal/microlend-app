import 'package:dio/dio.dart';
import 'package:micro_lending_app/core/app_version/app_version.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';

/// Sends `X-App-Version` on every request, and reports the server's
/// 426 APP_UPDATE_REQUIRED so the app can show its update screen.
class AppVersionInterceptor extends Interceptor {
  AppVersionInterceptor({required this.onUpdateRequired});

  final void Function(UpdateRequired update) onUpdateRequired;

  static const String code = 'APP_UPDATE_REQUIRED';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (AppVersion.current.isNotEmpty) {
      options.headers['X-App-Version'] = AppVersion.current;
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final body = err.response?.data;
    if (ApiException.codeFrom(body) == code) {
      final data = body is Map ? body['data'] : null;
      onUpdateRequired(
        data is Map<String, dynamic>
            ? UpdateRequired.fromJson(data)
            : const UpdateRequired(minVersion: '', androidUrl: '', iosUrl: ''),
      );
    }
    handler.next(err);
  }
}
