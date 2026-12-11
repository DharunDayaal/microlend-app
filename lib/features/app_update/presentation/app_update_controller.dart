import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:micro_lending_app/core/app_version/app_version.dart';
import 'package:micro_lending_app/features/settings/domain/app_settings.dart';

/// Non-null once this app version may no longer be used. The app then shows
/// [UpdateRequiredScreen] over everything until the user updates.
final appUpdateProvider =
    NotifierProvider<AppUpdateController, UpdateRequired?>(
      AppUpdateController.new,
    );

class AppUpdateController extends Notifier<UpdateRequired?> {
  @override
  UpdateRequired? build() => null;

  /// The block came from the settings (not from the server's 426).
  bool _fromSettings = false;

  /// The server answered 426 APP_UPDATE_REQUIRED. Kept until the app
  /// restarts: the server refuses this version whatever the settings say.
  void required(UpdateRequired update) {
    _fromSettings = false;
    state = update;
  }

  /// From the settings, at start and after each refresh: block this version
  /// if it is older than the minimum, and lift a block the settings made
  /// once the minimum is lowered again (an admin's mistake undone).
  void checkMinimum(AppVersionSettings app) {
    // unknown version: don't block on the phone; the server still checks
    if (!AppVersion.isKnown) return;
    if (AppVersion.isOlderThan(AppVersion.current, app.minVersion)) {
      if (state != null && !_fromSettings) return; // the server's 426 wins
      _fromSettings = true;
      state = UpdateRequired(
        minVersion: app.minVersion,
        androidUrl: app.androidUrl,
        iosUrl: app.iosUrl,
      );
    } else if (_fromSettings) {
      _fromSettings = false;
      state = null;
    }
  }
}
