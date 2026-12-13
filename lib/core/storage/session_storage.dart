import 'dart:convert';

import 'package:micro_lending_app/core/logging/app_logger.dart';
import 'package:micro_lending_app/core/storage/data_cipher.dart';
import 'package:micro_lending_app/shared/session/models/user_role.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saves the signed-in profile so the app knows the role after a restart.
/// Encrypted with [DataCipher]: it holds the user's phone and email.
class SessionStorage {
  const SessionStorage(this._cipher);

  final DataCipher _cipher;

  static const _key = 'session_user_v2'; // sealed, base64
  static const _plainKey = 'session_user_v1'; // before encryption

  Future<void> save(AdminUser user) async {
    final prefs = await SharedPreferences.getInstance();
    final sealed = await _cipher.sealString(jsonEncode(user.toJson()));
    await prefs.setString(_key, base64Encode(sealed));
    await prefs.remove(_plainKey);
  }

  Future<AdminUser?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return _migratePlain(prefs);

    try {
      final json = await _cipher.openString(base64Decode(raw));
      return AdminUser.fromJson(jsonDecode(json) as Map<String, dynamic>);
    } catch (e) {
      // changed, or a lost key: start clean
      AppLogger.warning('Saved profile could not be opened', error: e);
      await prefs.remove(_key);
      return null;
    }
  }

  /// A profile saved before encryption: read it once and save it sealed, so
  /// updating the app doesn't sign anyone out.
  Future<AdminUser?> _migratePlain(SharedPreferences prefs) async {
    final raw = prefs.getString(_plainKey);
    if (raw == null) return null;
    try {
      final user = AdminUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      await save(user); // also removes the plain copy
      return user;
    } catch (_) {
      await prefs.remove(_plainKey); // corrupt data: start clean
      return null;
    }
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    await prefs.remove(_plainKey);
  }
}
