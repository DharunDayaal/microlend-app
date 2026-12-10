import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:micro_lending_app/core/app_version/app_version.dart';
import 'package:micro_lending_app/core/network/api_endpoints.dart';
import 'package:micro_lending_app/core/network/app_version_interceptor.dart';
import 'package:micro_lending_app/core/storage/token_storage.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/core/network/api_log_interceptor.dart';
import 'package:micro_lending_app/core/network/auth_interceptor.dart';
import 'package:micro_lending_app/core/network/response_cache.dart';

/// What the client needs to know about the connection (kept here so core
/// networking doesn't depend on the connection monitor).
enum ConnectionHint { good, weak, offline }

class ApiClient {
  ApiClient._() {
    final options = BaseOptions(
      baseUrl: ApiEndpoints.baseUrl,
      connectTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 30),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    );

    _dio = Dio(options);

    final versionInterceptor = AppVersionInterceptor(
      onUpdateRequired: (update) => onUpdateRequired?.call(update),
    );

    final refreshDio = Dio(options.copyWith())
      ..interceptors.addAll([versionInterceptor, ApiLogInterceptor()]);

    _dio.interceptors.addAll([
      versionInterceptor,
      ApiLogInterceptor(),
      AuthInterceptor(
        dio: _dio,
        refreshDio: refreshDio,
        storage: TokenStorage.instance,
        onSessionExpired: () => onSessionExpired?.call(),
        onAccountDeactivated: () => onAccountDeactivated?.call(),
      ),
    ]);
  }

  static final ApiClient instance = ApiClient._();

  /// For tests: a client over [dio] with no interceptors.
  @visibleForTesting
  ApiClient.withDio(Dio dio) : _dio = dio;

  late final Dio _dio;

  /// Set in bootstrap. Told how long each request took and how it ended
  /// (null error = answered), to judge the connection.
  void Function(Duration elapsed, ApiException? error)? onResult;

  /// Set in bootstrap. Keeps the last answer to each GET so screens still
  /// open when the network is down.
  ResponseCache? cache;

  /// Set once in main(): send the user to the login screen.
  void Function()? onSessionExpired;

  /// Set once in main(): the server answered ACCOUNT_DEACTIVATED. The tokens
  /// are already cleared; show the deactivated screen.
  void Function()? onAccountDeactivated;

  /// Set once in main(): this app version is too old (426); show the update
  /// screen.
  void Function(UpdateRequired update)? onUpdateRequired;

  Options _opts(bool auth, [Map<String, String>? headers]) =>
      Options(extra: {kSkipAuth: !auth}, headers: headers);

  /// On a weak connection, how long a GET may take before the saved answer
  /// is shown instead (the request keeps going and refreshes it).
  Duration weakFallbackAfter = const Duration(seconds: 6);

  /// Set in bootstrap: how the connection looks right now. Null: assume good.
  ConnectionHint Function()? connection;

  /// Set in bootstrap: a saved answer was shown instead of a fresh one
  /// ([savedAt] is when it was saved), or a fresh one arrived (null).
  void Function(DateTime? savedAt)? onServed;

  /// Signed-in GETs use the saved answer when the server can't be reached:
  /// - offline: straight away, without trying the network;
  /// - weak: if the server takes longer than [weakFallbackAfter];
  /// - otherwise: when the request fails for network reasons.
  /// Server errors (4xx/5xx) always come through.
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    bool auth = true,
  }) async {
    Future<dynamic> fetch() => _send(
      () => _dio.get(path, queryParameters: query, options: _opts(auth)),
    );

    final store = auth ? cache : null; // only signed-in data is kept
    if (store == null) return fetch();
    final key = cacheKey(path, query);
    // read before the request: a sign-out meanwhile bumps it
    final generation = store.generation;
    final hint = connection?.call() ?? ConnectionHint.good;

    dynamic useSaved(SavedAnswer s) {
      onServed?.call(s.savedAt);
      return s.data;
    }

    if (hint == ConnectionHint.offline) {
      final saved = await store.read(key);
      if (saved != null) return useSaved(saved);
    }

    final network = fetch().then((data) {
      unawaited(store.write(key, data, generation: generation));
      onServed?.call(null);
      return data;
    });

    if (hint == ConnectionHint.weak) {
      final saved = await store.read(key);
      if (saved != null) {
        try {
          return await network.timeout(weakFallbackAfter);
        } on TimeoutException {
          network.ignore(); // still saves the answer when it arrives
          return useSaved(saved);
        } on ApiException catch (e) {
          if (!e.isNetworkError) rethrow;
          return useSaved(saved);
        }
      }
    }

    try {
      return await network;
    } on ApiException catch (e) {
      if (!e.isNetworkError) rethrow;
      final saved = await store.read(key);
      if (saved == null) rethrow;
      return useSaved(saved);
    }
  }

  /// Bumped when the shape of saved answers changes, so answers saved by an
  /// older app version are never read (v2: loans carry `schedule`).
  static const String _cacheVersion = 'v2';

  /// Path plus sorted query, so the same request always has the same key.
  @visibleForTesting
  static String cacheKey(String path, Map<String, dynamic>? query) {
    if (query == null || query.isEmpty) return '$_cacheVersion:$path';
    final keys = query.keys.toList()..sort();
    return '$_cacheVersion:$path?${keys.map((k) => '$k=${query[k]}').join('&')}';
  }

  Future<dynamic> post(
    String path, {
    Object? data,
    bool auth = true,
    Map<String, String>? headers,
  }) => _send(() => _dio.post(path, data: data, options: _opts(auth, headers)));

  Future<dynamic> put(String path, {Object? data, bool auth = true}) =>
      _send(() => _dio.put(path, data: data, options: _opts(auth)));

  Future<dynamic> patch(
    String path, {
    Object? data,
    bool auth = true,
    Map<String, String>? headers,
  }) =>
      _send(() => _dio.patch(path, data: data, options: _opts(auth, headers)));

  Future<dynamic> delete(String path, {Object? data, bool auth = true}) =>
      _send(() => _dio.delete(path, data: data, options: _opts(auth)));

  /// Returns the response body, or throws ApiException.
  Future<dynamic> _send(Future<Response<dynamic>> Function() call) async {
    final watch = Stopwatch()..start();
    try {
      final data = (await call()).data;
      onResult?.call(watch.elapsed, null);
      return data;
    } on DioException catch (e) {
      final error = ApiException.fromDio(e);
      onResult?.call(watch.elapsed, error);
      throw error;
    }
  }
}
