import 'package:package_info_plus/package_info_plus.dart';

/// The running app's version, as the server sees it in `X-App-Version`
/// (for example "1.1.0+2"). Read once in bootstrap, before the first request.
abstract final class AppVersion {
  static String current = '';

  /// Never throws: the app must start even if the version can't be read.
  /// [current] then stays empty and the header isn't sent.
  static Future<void> load() async {
    try {
      final info = await PackageInfo.fromPlatform();
      current = '${info.version}+${info.buildNumber}';
    } catch (_) {
      current = '';
    }
  }

  /// [current] was read and is a version.
  static bool get isKnown => _parts(current) != null;

  /// "1.1.0+2" → [1, 1, 0]; null when it isn't a version.
  static List<int>? _parts(String version) {
    final parts = version.split('+').first.trim().split('.');
    if (parts.length != 3) return null;
    final numbers = parts.map(int.tryParse).toList();
    return numbers.contains(null) ? null : numbers.cast<int>();
  }

  /// True when [version] is older than [minimum]. An empty or unreadable
  /// [minimum] means nothing is required.
  static bool isOlderThan(String version, String minimum) {
    final min = _parts(minimum);
    if (min == null) return false;
    final have = _parts(version);
    if (have == null) return true;
    for (var i = 0; i < 3; i++) {
      if (have[i] != min[i]) return have[i] < min[i];
    }
    return false;
  }
}

/// Sent by the server with a 426 APP_UPDATE_REQUIRED, or found in the
/// settings at start: what the update screen shows.
class UpdateRequired {
  final String minVersion;
  final String androidUrl;
  final String iosUrl;

  const UpdateRequired({
    required this.minVersion,
    required this.androidUrl,
    required this.iosUrl,
  });

  factory UpdateRequired.fromJson(Map<String, dynamic> json) => UpdateRequired(
    minVersion: json['min_version']?.toString() ?? '',
    androidUrl: json['android_url']?.toString() ?? '',
    iosUrl: json['ios_url']?.toString() ?? '',
  );
}
