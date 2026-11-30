import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/core/network/api_endpoints.dart';
import 'package:micro_lending_app/core/network/auth_interceptor.dart';
import 'package:micro_lending_app/core/storage/token_storage.dart';

/// Answers each request with what [answer] returns for its path.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.answer);
  final (int, Map<String, dynamic>) Function(String path) answer;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final (status, body) = answer(options.path);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Tokens extends Fake implements TokenStorage {
  bool has = true;

  @override
  Future<String?> get accessToken async => has ? 'a1' : null;
  @override
  Future<String?> get refreshToken async => has ? 'r1' : null;
  @override
  Future<bool> get hasSession async => has;
  @override
  Future<void> clear() async => has = false;
}

void main() {
  late _Tokens tokens;
  late int expired;
  late int deactivated;

  Dio client((int, Map<String, dynamic>) Function(String path) answer) {
    tokens = _Tokens();
    expired = 0;
    deactivated = 0;
    final adapter = _Adapter(answer);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = adapter;
    final refreshDio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        refreshDio: refreshDio,
        storage: tokens,
        onSessionExpired: () => expired++,
        onAccountDeactivated: () => deactivated++,
      ),
    );
    return dio;
  }

  const deactivatedBody = {
    'success': false,
    'message': 'Your account has been deactivated',
    'code': 'ACCOUNT_DEACTIVATED',
  };

  test('a 403 ACCOUNT_DEACTIVATED on any request ends the session', () async {
    final dio = client((_) => (403, deactivatedBody));
    await expectLater(dio.get('/loans/list'), throwsA(isA<DioException>()));
    expect(tokens.has, false);
    expect(deactivated, 1);
    expect(expired, 0);
  });

  test('also when the token refresh is refused as deactivated', () async {
    final dio = client(
      (path) => path == ApiEndpoints.refreshToken
          ? (403, deactivatedBody)
          : (401, {'success': false, 'code': 'TOKEN_EXPIRED'}),
    );
    await expectLater(dio.get('/me'), throwsA(isA<DioException>()));
    expect(tokens.has, false);
    expect(deactivated, 1);
    expect(expired, 0);
  });

  test('a broken token still just signs out', () async {
    final dio = client(
      (_) => (401, {'success': false, 'code': 'TOKEN_INVALID'}),
    );
    await expectLater(dio.get('/me'), throwsA(isA<DioException>()));
    expect(expired, 1);
    expect(deactivated, 0);
  });

  test('other 403s leave the session alone', () async {
    final dio = client((_) => (403, {'success': false, 'code': 'FORBIDDEN'}));
    await expectLater(dio.get('/admins'), throwsA(isA<DioException>()));
    expect(tokens.has, true);
    expect(expired + deactivated, 0);
  });
}
