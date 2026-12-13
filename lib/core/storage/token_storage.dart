import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores tokens in the Android Keystore / iOS Keychain, not plain prefs.
class TokenStorage {
  TokenStorage._();
  static final TokenStorage instance = TokenStorage._();

  /// Readable after the phone's first unlock (as the data key is), so the
  /// background payment sync can send while the phone is locked. Tokens
  /// saved before this change move to it at the next refresh.
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  static const _accessKey = 'access_token';
  static const _refreshKey = 'refresh_token';

  Future<String?> get accessToken => _storage.read(key: _accessKey);
  Future<String?> get refreshToken => _storage.read(key: _refreshKey);

  /// Use at app start to decide between login screen and home.
  Future<bool> get hasSession async => (await refreshToken) != null;

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _accessKey, value: accessToken);
    await _storage.write(key: _refreshKey, value: refreshToken);
  }

  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }
}
