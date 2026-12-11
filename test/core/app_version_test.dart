import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/core/app_version/app_version.dart';
import 'package:micro_lending_app/core/network/app_version_interceptor.dart';
import 'package:micro_lending_app/features/app_update/presentation/app_update_controller.dart';
import 'package:micro_lending_app/features/app_update/presentation/update_required_screen.dart';
import 'package:micro_lending_app/features/settings/domain/app_settings.dart';
import 'package:micro_lending_app/l10n/app_localizations.dart';
import 'package:micro_lending_app/shared/design_system/theme/theme.dart';

/// Answers every request with [status] and [body], and keeps the headers.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);
  final int status;
  final Map<String, dynamic> body;
  Map<String, dynamic> sentHeaders = {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    sentHeaders = options.headers;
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

/// The body the server sends when min_version is 1.1.0.
const _updateBody = {
  'success': false,
  'message': 'Please update the app to continue.',
  'code': 'APP_UPDATE_REQUIRED',
  'data': {
    'current_version': '1.0.0',
    'min_version': '1.1.0',
    'latest_version': '1.1.0',
    'android_url': 'https://play.google.com/store/apps/details?id=x',
    'ios_url': 'https://apps.apple.com/app/id1',
  },
};

void main() {
  group('AppVersion.isOlderThan', () {
    test('compares major, minor and patch as numbers', () {
      expect(AppVersion.isOlderThan('1.0.0+1', '1.1.0'), true);
      expect(AppVersion.isOlderThan('1.1.0+2', '1.1.0'), false);
      expect(AppVersion.isOlderThan('1.10.0', '1.9.0'), false);
      expect(AppVersion.isOlderThan('2.0.0', '1.9.9'), false);
    });

    test('no minimum set means nothing is required', () {
      expect(AppVersion.isOlderThan('1.0.0', ''), false);
      expect(AppVersion.isOlderThan('1.0.0', 'abc'), false);
    });

    test('an unreadable version is treated as too old', () {
      expect(AppVersion.isOlderThan('', '1.0.0'), true);
    });
  });

  group('AppVersionInterceptor', () {
    Future<(UpdateRequired?, _Adapter)> send(
      int status,
      Map<String, dynamic> body,
    ) async {
      AppVersion.current = '1.0.0+1';
      UpdateRequired? reported;
      final adapter = _Adapter(status, body);
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = adapter
        ..interceptors.add(
          AppVersionInterceptor(onUpdateRequired: (u) => reported = u),
        );
      try {
        await dio.get('/loans');
      } on DioException {
        // the error still reaches the caller
      }
      return (reported, adapter);
    }

    test('sends the version on every request', () async {
      final (_, adapter) = await send(200, {'success': true});
      expect(adapter.sentHeaders['X-App-Version'], '1.0.0+1');
    });

    test('a 426 APP_UPDATE_REQUIRED reports what to show', () async {
      final (update, _) = await send(426, _updateBody);
      expect(update?.minVersion, '1.1.0');
      expect(update?.iosUrl, 'https://apps.apple.com/app/id1');
    });

    test('other errors are not an update', () async {
      final (update, _) = await send(500, {'success': false, 'code': 'X'});
      expect(update, isNull);
    });
  });

  group('AppUpdateController', () {
    const tooNew = AppVersionSettings(minVersion: '9.0.0');
    const ok = AppVersionSettings(minVersion: '1.0.0');

    test('lowering the minimum again lifts the settings block', () {
      AppVersion.current = '1.0.0+1';
      final c = ProviderContainer.test();
      final updates = c.read(appUpdateProvider.notifier);
      updates.checkMinimum(tooNew);
      expect(c.read(appUpdateProvider)?.minVersion, '9.0.0');
      updates.checkMinimum(ok);
      expect(c.read(appUpdateProvider), isNull);
    });

    test('an unreadable app version is not blocked on the phone', () {
      AppVersion.current = '';
      final c = ProviderContainer.test();
      c.read(appUpdateProvider.notifier).checkMinimum(tooNew);
      expect(c.read(appUpdateProvider), isNull);
    });

    test("the server's 426 stays, whatever the settings say", () {
      AppVersion.current = '1.0.0+1';
      final c = ProviderContainer.test();
      final updates = c.read(appUpdateProvider.notifier);
      updates.required(
        const UpdateRequired(minVersion: '1.1.0', androidUrl: '', iosUrl: ''),
      );
      updates.checkMinimum(ok);
      updates.checkMinimum(tooNew);
      expect(c.read(appUpdateProvider)?.minVersion, '1.1.0');
    });
  });

  group('UpdateRequiredScreen', () {
    Future<void> pump(WidgetTester tester, UpdateRequired update) async {
      AppVersion.current = '1.0.0+1';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: UpdateRequiredScreen(update: update),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows both versions and the update button', (tester) async {
      await pump(
        tester,
        UpdateRequired.fromJson(_updateBody['data']! as Map<String, dynamic>),
      );
      expect(find.text('Update required'), findsOneWidget);
      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.text('1.1.0'), findsOneWidget);
      expect(find.text('Update now'), findsOneWidget);
    });

    testWidgets('in place of the app, a store that won\'t open says so', (
      tester,
    ) async {
      AppVersion.current = '1.0.0+1';
      // mounted like app.dart does: the builder replaces the Navigator
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, _) => UpdateRequiredScreen.standalone(
            // no app handles this link, so opening it fails
            const UpdateRequired(
              minVersion: '1.1.0',
              androidUrl: 'nostore://x',
              iosUrl: 'nostore://x',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // the launcher answers over a platform channel: let it run for real
      await tester.runAsync(() async {
        await tester.tap(find.text('Update now'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text(
          "Couldn't open the store. Please update the app from the store.",
        ),
        findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('without a store link it asks for the admin instead', (
      tester,
    ) async {
      await pump(
        tester,
        const UpdateRequired(minVersion: '1.1.0', androidUrl: '', iosUrl: ''),
      );
      expect(find.text('Update now'), findsNothing);
      expect(
        find.text('Ask your admin for the latest version of the app.'),
        findsOneWidget,
      );
    });
  });
}
