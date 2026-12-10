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

  /// The server answered 426 APP_UPDATE_REQUIRED.
  void required(UpdateRequired update) => state = update;

  /// From the settings, at start and after each refresh: block this version
  /// if it is older than the minimum. Never un-blocks: only an update does.
  void checkMinimum(AppVersionSettings app) {
    if (!AppVersion.isOlderThan(AppVersion.current, app.minVersion)) return;
    state = UpdateRequired(
      minVersion: app.minVersion,
      androidUrl: app.androidUrl,
      iosUrl: app.iosUrl,
    );
  }
}
