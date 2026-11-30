import 'dart:convert';

import 'package:micro_lending_app/features/settings/domain/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The last settings the server sent, so the app starts (and works offline)
/// with them. Organization-wide, not per account, so they stay on sign-out.
class SettingsStorage {
  const SettingsStorage();

  static const _key = 'app_settings_v1';

  Future<void> save(AppSettings s) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(s.toJson()));
  }

  Future<AppSettings?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return null;
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      await prefs.remove(_key); // corrupt: start from the defaults
      return null;
    }
  }
}
