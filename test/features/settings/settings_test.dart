import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/core/app_version/app_version.dart';
import 'package:micro_lending_app/core/network/api_client.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/core/storage/storage_providers.dart';
import 'package:micro_lending_app/core/utils/validators.dart';
import 'package:micro_lending_app/features/loans/domain/entities/pending_payment.dart';
import 'package:micro_lending_app/features/loans/domain/loan_helper.dart';
import 'package:micro_lending_app/features/settings/data/settings_remote_data_source.dart';
import 'package:micro_lending_app/features/settings/data/settings_repository_impl.dart';
import 'package:micro_lending_app/features/settings/domain/app_settings.dart';
import 'package:micro_lending_app/features/settings/domain/settings_repository.dart';
import 'package:micro_lending_app/features/settings/presentation/app_settings_controller.dart';
import 'package:micro_lending_app/features/settings/presentation/screens/org_settings_screen.dart';
import 'package:micro_lending_app/l10n/app_localizations.dart';
import 'package:micro_lending_app/shared/design_system/theme/theme.dart';
import 'package:micro_lending_app/shared/session/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/session/session_fakes.dart';

/// The GET /api/settings/get body from the API doc.
Map<String, dynamic> settingsBody({int version = 3}) => {
  'success': true,
  'message': 'Settings fetched successfully',
  'data': {
    'version': version,
    'updated_at': '2026-11-30T12:40:48.225Z',
    'updated_by': 'eb4bc22a',
    'limits': {
      'min_principal': 100,
      'max_principal': 1000000,
      'min_months': 0.5,
      'max_months': 12,
      'max_fee_percent': 70,
      'max_interest_percent': 100,
    },
    'loan_defaults': {
      'interest_percent': 12,
      'upfront_fee_percent': 4,
      'total_months': 3,
    },
    'presets': {
      'interest_percent': [15.5, 8, 10, 12.5],
      'upfront_fee_percent': [2.5, 5, 7.5, 10],
      'total_months': [2, 2.5, 3, 4],
      'preview_principal': 20000,
    },
    'schedule': {'weeks_per_month': 4.33, 'overdue_grace_weeks': 1},
    'offline': {'payment_max_age_days': 10, 'payment_warn_before_days': 3},
    'auth': {
      'otp_resend_seconds': 45,
      'otp_resend_step_seconds': 15,
      'password_min_length': 10,
      'password_require_upper': false,
      'password_require_number': true,
      'password_require_symbol': false,
      'approval_review_hours_min': 12,
      'approval_review_hours_max': 36,
    },
  },
};

AppSettings parsed({int version = 3}) => AppSettings.fromJson(
  Map<String, dynamic>.from(settingsBody(version: version)['data'] as Map),
);

class _NoApi extends Fake implements ApiClient {}

/// Answers the settings routes from fields; records what was sent.
class _FakeRemote extends SettingsRemoteDataSource {
  _FakeRemote() : super(_NoApi());
  Object updateReply = settingsBody(version: 4);
  Map<String, dynamic>? sent;
  int? sentIfMatch;

  @override
  Future<dynamic> get() async => settingsBody();

  @override
  Future<dynamic> getPublicAuth() async => {
    'success': true,
    'data': {
      'version': 3,
      'auth': {'otp_resend_seconds': 60},
    },
  };

  @override
  Future<dynamic> update(Map<String, dynamic> changes, {int? ifMatch}) async {
    sent = changes;
    sentIfMatch = ifMatch;
    final r = updateReply;
    if (r is Map) return r;
    throw r;
  }
}

class _FakeRepo implements SettingsRepository {
  AppSettings latest = parsed();
  Object? failWith;
  Map<String, dynamic>? sent;
  int? sentIfMatch;
  int fetches = 0;

  @override
  Future<AppSettings> fetch() async {
    fetches++;
    return latest;
  }

  @override
  Future<(int, AuthSettings, AppVersionSettings)> fetchPublicAuth() async =>
      (latest.version, latest.auth, latest.app);

  @override
  Future<AppSettings> update(
    Map<String, dynamic> changes, {
    int? ifMatch,
  }) async {
    sent = changes;
    sentIfMatch = ifMatch;
    if (failWith != null) throw failWith!;
    return latest = parsed(version: latest.version + 1);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => AppSettings.current = AppSettings.fallback);

  group('AppSettings parsing', () {
    test('reads every group of the documented answer', () {
      final s = parsed();
      expect(s.version, 3);
      expect(s.limits.maxFeePercent, 70);
      expect(s.loanDefaults.interestPercent, 12);
      expect(s.presets.interestPercent, [8, 10, 12.5, 15.5]); // sorted
      expect(s.presets.previewPrincipal, 20000);
      expect(s.schedule.weeksPerMonth, 4.33);
      expect(s.offline.paymentMaxAgeDays, 10);
      expect(s.auth.passwordRequireUpper, false);
      expect(s.auth.otpWaitAfter(2), 45 + 2 * 15);
    });

    test('missing or bad values fall back to the defaults', () {
      final s = AppSettings.fromJson({
        'schedule': {'weeks_per_month': 'abc'},
        'presets': {'total_months': <Object>[]},
        'auth': {'password_require_upper': 'yes'},
      });
      expect(s.version, 0);
      expect(s.schedule.weeksPerMonth, 4);
      expect(s.presets.totalMonths, [2, 2.5, 3, 4]);
      expect(s.auth.passwordRequireUpper, true);
      expect(s.limits.minPrincipal, ProfileLimits.fallback.minPrincipal);
    });

    test('a saved copy reads back the same', () {
      final s = parsed();
      final back = AppSettings.fromJson(s.toJson());
      expect(back.toJson(), s.toJson());
    });
  });

  group('SettingsRepositoryImpl.update', () {
    late _FakeRemote remote;
    late SettingsRepositoryImpl repo;
    setUp(() {
      remote = _FakeRemote();
      repo = SettingsRepositoryImpl(remote);
    });

    test(
      'sends only the changes with If-Match, returns the saved copy',
      () async {
        final s = await repo.update({
          'schedule': {'overdue_grace_weeks': 1},
        }, ifMatch: 3);
        expect(remote.sent, {
          'schedule': {'overdue_grace_weeks': 1},
        });
        expect(remote.sentIfMatch, 3);
        expect(s.version, 4);
      },
    );

    test('400 SETTINGS_INVALID becomes field errors', () async {
      remote.updateReply = const ApiException(
        statusCode: 400,
        code: 'SETTINGS_INVALID',
        message: 'Some settings are not valid',
        body: {
          'errors': [
            {
              'field': 'presets.upfront_fee_percent[3]',
              'rule': 'max',
              'message': 'presets.upfront_fee_percent[3] must be at most 8',
            },
          ],
        },
      );
      await expectLater(
        repo.update({}),
        throwsA(
          isA<SettingsInvalid>().having(
            (e) => e.errors.single.key,
            'key',
            'presets.upfront_fee_percent',
          ),
        ),
      );
    });

    test('409 becomes a conflict carrying the current settings', () async {
      remote.updateReply = ApiException(
        statusCode: 409,
        code: 'SETTINGS_VERSION_CONFLICT',
        message: 'Settings were changed by someone else',
        body: {'data': settingsBody(version: 5)['data']},
      );
      await expectLater(
        repo.update({}, ifMatch: 3),
        throwsA(
          isA<SettingsConflict>().having((e) => e.current.version, 'v', 5),
        ),
      );
    });

    test('other errors come through unchanged', () async {
      remote.updateReply = const ApiException(
        statusCode: 403,
        code: 'FORBIDDEN',
        message: 'no',
      );
      await expectLater(repo.update({}), throwsA(isA<ApiException>()));
    });
  });

  group('AppSettingsController', () {
    late _FakeRepo repo;
    ProviderContainer container({bool signedIn = true}) {
      repo = _FakeRepo();
      return ProviderContainer.test(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(repo),
          tokenStorageProvider.overrideWithValue(
            FakeTokenStorage(hasTokens: signedIn),
          ),
          sessionStorageProvider.overrideWithValue(
            FakeSessionStorage(signedIn ? adminUser() : null),
          ),
        ],
      );
    }

    test('refresh takes the server copy and updates the shared copy', () async {
      final c = container();
      await c.read(sessionProvider.notifier).restore();
      await c.read(appSettingsProvider.notifier).refresh();
      expect(c.read(appSettingsProvider).version, 3);
      expect(AppSettings.current.schedule.overdueGraceWeeks, 1);
    });

    test('an older copy never replaces a newer one', () async {
      final c = container();
      final n = c.read(appSettingsProvider.notifier);
      n.apply(parsed(version: 5));
      n.apply(parsed(version: 4));
      expect(c.read(appSettingsProvider).version, 5);
    });

    test('signed out, only the public auth group is fetched', () async {
      final c = container(signedIn: false);
      await c.read(sessionProvider.notifier).restore();
      await c.read(appSettingsProvider.notifier).refresh();
      expect(repo.fetches, 0);
      expect(c.read(appSettingsProvider).auth.otpResendSeconds, 45);
      expect(c.read(appSettingsProvider).limits.maxFeePercent, 20); // default
    });

    test('a saved copy is loaded on the next start', () async {
      final c = container();
      c.read(appSettingsProvider.notifier).apply(parsed(version: 7));
      await Future<void>.delayed(Duration.zero); // storage write
      AppSettings.current = AppSettings.fallback; // "restart"
      final c2 = container();
      await c2.read(appSettingsProvider.notifier).loadSaved();
      expect(c2.read(appSettingsProvider).version, 7);
    });

    test(
      'save sends the version on screen; a conflict takes the newer copy',
      () async {
        final c = container();
        final n = c.read(appSettingsProvider.notifier)..apply(parsed());
        repo.failWith = SettingsConflict('changed', parsed(version: 9));
        await expectLater(
          n.save({
            'schedule': {'overdue_grace_weeks': 2},
          }),
          throwsA(isA<SettingsConflict>()),
        );
        expect(repo.sentIfMatch, 3);
        expect(c.read(appSettingsProvider).version, 9);
      },
    );
  });

  group('rules follow the settings', () {
    test('weeks per month', () {
      expect(LoanHelper.totalWeeksFromMonths(2.5), 10);
      AppSettings.current = parsed(); // 4.33
      expect(LoanHelper.totalWeeksFromMonths(2.5), 11); // 10.825
    });

    test('offline payment window', () {
      expect(PendingPayment.syncDeadline, const Duration(days: 7));
      AppSettings.current = parsed();
      expect(PendingPayment.syncDeadline, const Duration(days: 10));
      expect(PendingPayment.warnBefore, const Duration(days: 3));
    });

    test('password rules', () {
      final v = AppValidators(lookupAppLocalizations(const Locale('en')));
      expect(v.password('abcdefg1'), isNotNull); // no upper, no symbol
      AppSettings.current = parsed(); // 10+ chars, a number, nothing else
      expect(v.password('abcdefghi1'), isNull);
      expect(v.password('abcdefgh1'), isNotNull); // 9 characters
    });
  });

  group('OrgSettingsScreen', () {
    late _FakeRepo repo;

    Future<ProviderContainer> pump(
      WidgetTester tester, {
      String role = 'SUPER_ADMIN',
    }) async {
      repo = _FakeRepo();
      final c = ProviderContainer.test(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(repo),
          tokenStorageProvider.overrideWithValue(
            FakeTokenStorage(hasTokens: true),
          ),
          sessionStorageProvider.overrideWithValue(
            FakeSessionStorage(adminUser(role: role)),
          ),
        ],
      );
      await c.read(sessionProvider.notifier).restore();
      await c.read(sessionProvider.notifier).setUser(adminUser(role: role));
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const OrgSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return c;
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);
    Finder list() => find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;

    testWidgets('shows the server values and saves only what changed', (
      tester,
    ) async {
      final c = await pump(tester);
      expect(repo.fetches, 1); // fetched the latest on open
      expect(find.text('12'), findsWidgets); // loan_defaults.interest_percent

      await tester.scrollUntilVisible(
        field('Overdue grace (weeks)'),
        300,
        scrollable: list(),
      );
      await tester.enterText(field('Overdue grace (weeks)'), '2');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(repo.sent, {
        'schedule': {'overdue_grace_weeks': 2},
      });
      expect(repo.sentIfMatch, 3);
      expect(c.read(appSettingsProvider).version, 4);
      expect(find.text('Settings saved'), findsOneWidget);
    });

    testWidgets('a server check shows under its field', (tester) async {
      await pump(tester);
      repo.failWith = const SettingsInvalid('bad', [
        SettingsFieldError(
          field: 'presets.upfront_fee_percent[1]',
          rule: 'max',
          message: 'presets.upfront_fee_percent[1] must be at most 4',
        ),
      ]);
      await tester.scrollUntilVisible(
        field('Upfront fee chips (%)'),
        300,
        scrollable: list(),
      );
      await tester.enterText(field('Upfront fee chips (%)'), '2, 5');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(
        find.text('presets.upfront_fee_percent[1] must be at most 4'),
        findsOneWidget,
      );
      expect(repo.sent, {
        'presets': {
          'upfront_fee_percent': [2.0, 5.0],
        },
      });
    });

    testWidgets('a bad list is caught before sending', (tester) async {
      await pump(tester);
      await tester.scrollUntilVisible(
        field('Term chips (months)'),
        300,
        scrollable: list(),
      );
      await tester.enterText(field('Term chips (months)'), '2, 2');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(repo.sent, isNull);
      expect(find.text('Use each value only once'), findsOneWidget);
    });

    group('app version', () {
      setUp(() => AppVersion.current = '1.1.0+2');

      Future<void> enter(WidgetTester tester, String label, String v) async {
        await tester.scrollUntilVisible(field(label), 300, scrollable: list());
        await tester.enterText(field(label), v);
        await tester.pump();
      }

      testWidgets('a new minimum is saved after confirming', (tester) async {
        await pump(tester);
        await enter(tester, 'Minimum version', '1.1.0');
        await enter(tester, 'Latest version', '1.1.0');
        await enter(tester, 'Play Store link', 'https://play.google.com/x');
        await enter(tester, 'App Store link', 'https://apps.apple.com/x');
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();

        expect(find.text('Require a new version?'), findsOneWidget);
        expect(repo.sent, isNull); // not before the admin confirms
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Save changes'),
          ),
        );
        await tester.pumpAndSettle();
        expect(repo.sent, {
          'app': {
            'min_version': '1.1.0',
            'latest_version': '1.1.0',
            'android_url': 'https://play.google.com/x',
            'ios_url': 'https://apps.apple.com/x',
          },
        });
      });

      testWidgets('a minimum above this phone is refused', (tester) async {
        await pump(tester);
        await enter(tester, 'Minimum version', '1.2.0');
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        expect(repo.sent, isNull);
        expect(
          find.text(
            'This phone has 1.1.0. Update it first, or this setting would '
            'block you too.',
          ),
          findsOneWidget,
        );
      });

      testWidgets('versions and links are checked', (tester) async {
        await pump(tester);
        await enter(tester, 'Latest version', '1.1');
        await enter(tester, 'App Store link', 'http://apps.apple.com/x');
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        expect(repo.sent, isNull);
        expect(find.text('Use the form 1.2.3, or leave it empty.'), findsOne);
        expect(
          find.text('Must start with https://, or leave it empty.'),
          findsOne,
        );
      });
    });

    testWidgets('only a super admin can edit', (tester) async {
      await pump(tester, role: 'ADMIN');
      expect(
        find.text('Only a super admin can change these settings.'),
        findsOneWidget,
      );
      expect(find.text('Save changes'), findsNothing);
    });
  });
}
