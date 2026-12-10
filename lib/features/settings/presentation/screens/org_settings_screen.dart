import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:micro_lending_app/core/app_version/app_version.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/core/utils/formatters/date_formatter.dart';
import 'package:micro_lending_app/features/profile/presentation/widgets/profile_widgets.dart';
import 'package:micro_lending_app/features/settings/domain/app_settings.dart';
import 'package:micro_lending_app/features/settings/domain/settings_repository.dart';
import 'package:micro_lending_app/features/settings/presentation/app_settings_controller.dart';
import 'package:micro_lending_app/l10n/app_localizations.dart';
import 'package:micro_lending_app/l10n/l10n_ext.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';
import 'package:micro_lending_app/shared/helpers/dialog_helper.dart';
import 'package:micro_lending_app/shared/helpers/snackbar_helper.dart';
import 'package:micro_lending_app/shared/session/session_controller.dart';
import 'package:micro_lending_app/shared/widgets/app_button.dart';
import 'package:micro_lending_app/shared/widgets/app_icon_button.dart';
import 'package:micro_lending_app/shared/widgets/state_views.dart';

enum _Kind { decimal, integer, list, toggle, version, link }

class _Field {
  final String group;
  final String key;
  final _Kind kind;
  final String Function(AppLocalizations l) label;
  final String Function(AppLocalizations l)? help;

  const _Field(this.group, this.key, this.kind, this.label, [this.help]);

  /// Same dotted path the server uses in its errors.
  String get path => '$group.$key';
}

class _Section {
  final IconData icon;
  final Color color;
  final String Function(AppLocalizations l) title;
  final String Function(AppLocalizations l) help;
  final List<_Field> fields;

  const _Section(this.icon, this.color, this.title, this.help, this.fields);
}

final _sections = <_Section>[
  _Section(
    Icons.rule_rounded,
    AppColors.warning,
    (l) => l.setSecLimits,
    (l) => l.setSecLimitsHelp,
    [
      _Field(
        'limits',
        'min_principal',
        _Kind.decimal,
        (l) => l.profMinPrincipal,
      ),
      _Field(
        'limits',
        'max_principal',
        _Kind.decimal,
        (l) => l.profMaxPrincipal,
      ),
      _Field('limits', 'min_months', _Kind.decimal, (l) => l.profMinTerm),
      _Field('limits', 'max_months', _Kind.decimal, (l) => l.profMaxTerm),
      _Field('limits', 'max_fee_percent', _Kind.decimal, (l) => l.profMaxFee),
      _Field(
        'limits',
        'max_interest_percent',
        _Kind.decimal,
        (l) => l.profMaxInterest,
      ),
    ],
  ),
  _Section(
    Icons.tune_rounded,
    AppColors.stepCurrentLabel,
    (l) => l.setSecDefaults,
    (l) => l.setSecDefaultsHelp,
    [
      _Field(
        'loan_defaults',
        'interest_percent',
        _Kind.decimal,
        (l) => l.setDefInterest,
      ),
      _Field(
        'loan_defaults',
        'upfront_fee_percent',
        _Kind.decimal,
        (l) => l.setDefFee,
      ),
      _Field(
        'loan_defaults',
        'total_months',
        _Kind.decimal,
        (l) => l.setDefMonths,
      ),
    ],
  ),
  _Section(
    Icons.view_week_outlined,
    AppColors.active,
    (l) => l.setSecPresets,
    (l) => l.setSecPresetsHelp,
    [
      _Field(
        'presets',
        'interest_percent',
        _Kind.list,
        (l) => l.setPreInterest,
      ),
      _Field('presets', 'upfront_fee_percent', _Kind.list, (l) => l.setPreFee),
      _Field('presets', 'total_months', _Kind.list, (l) => l.setPreMonths),
      _Field(
        'presets',
        'preview_principal',
        _Kind.decimal,
        (l) => l.setPrePreview,
      ),
    ],
  ),
  _Section(
    Icons.calendar_month_outlined,
    AppColors.success,
    (l) => l.setSecSchedule,
    (l) => l.setSecScheduleHelp,
    [
      _Field(
        'schedule',
        'weeks_per_month',
        _Kind.decimal,
        (l) => l.setWeeksPerMonth,
        (l) => l.setWeeksPerMonthHelp,
      ),
      _Field(
        'schedule',
        'overdue_grace_weeks',
        _Kind.integer,
        (l) => l.setGraceWeeks,
        (l) => l.setGraceWeeksHelp,
      ),
    ],
  ),
  _Section(
    Icons.cloud_off_rounded,
    AppColors.syncing,
    (l) => l.setSecOffline,
    (l) => l.setSecOfflineHelp,
    [
      _Field(
        'offline',
        'payment_max_age_days',
        _Kind.integer,
        (l) => l.setMaxAge,
        (l) => l.setMaxAgeHelp,
      ),
      _Field(
        'offline',
        'payment_warn_before_days',
        _Kind.integer,
        (l) => l.setWarnBefore,
        (l) => l.setWarnBeforeHelp,
      ),
    ],
  ),
  _Section(
    Icons.lock_outline_rounded,
    AppColors.danger,
    (l) => l.setSecAuth,
    (l) => l.setSecAuthHelp,
    [
      _Field(
        'auth',
        'otp_resend_seconds',
        _Kind.integer,
        (l) => l.setOtpWait,
        (l) => l.setOtpWaitHelp,
      ),
      _Field(
        'auth',
        'otp_resend_step_seconds',
        _Kind.integer,
        (l) => l.setOtpStep,
        (l) => l.setOtpStepHelp,
      ),
      _Field(
        'auth',
        'password_min_length',
        _Kind.integer,
        (l) => l.setPwMin,
        (l) => l.setPwMinHelp,
      ),
      _Field(
        'auth',
        'password_require_upper',
        _Kind.toggle,
        (l) => l.setPwUpper,
      ),
      _Field(
        'auth',
        'password_require_number',
        _Kind.toggle,
        (l) => l.setPwNumber,
      ),
      _Field(
        'auth',
        'password_require_symbol',
        _Kind.toggle,
        (l) => l.setPwSymbol,
      ),
      _Field(
        'auth',
        'approval_review_hours_min',
        _Kind.integer,
        (l) => l.setReviewMin,
      ),
      _Field(
        'auth',
        'approval_review_hours_max',
        _Kind.integer,
        (l) => l.setReviewMax,
        (l) => l.setReviewHelp,
      ),
    ],
  ),
  _Section(
    Icons.system_update_rounded,
    AppColors.progressWarning,
    (l) => l.setSecApp,
    (l) => l.setSecAppHelp,
    [
      _Field(
        'app',
        'min_version',
        _Kind.version,
        (l) => l.setAppMinVersion,
        (l) => l.setAppMinVersionHelp,
      ),
      _Field(
        'app',
        'latest_version',
        _Kind.version,
        (l) => l.setAppLatestVersion,
        (l) => l.setAppLatestVersionHelp,
      ),
      _Field('app', 'android_url', _Kind.link, (l) => l.setAppAndroidUrl),
      _Field('app', 'ios_url', _Kind.link, (l) => l.setAppIosUrl),
    ],
  ),
];

/// SUPER_ADMIN: edits the organization settings. Saves only what changed,
/// against the version on screen, and shows the server's checks per field.
class OrgSettingsScreen extends ConsumerStatefulWidget {
  const OrgSettingsScreen({super.key});

  @override
  ConsumerState<OrgSettingsScreen> createState() => _OrgSettingsScreenState();
}

class _OrgSettingsScreenState extends ConsumerState<OrgSettingsScreen> {
  final _form = GlobalKey<FormState>();
  final _text = <String, TextEditingController>{};
  final _toggles = <String, bool>{};
  Map<String, String> _serverErrors = {};

  /// What the server has now; the form is compared against it.
  late AppSettings _base;
  bool _loading = true;
  bool _saving = false;

  static Iterable<_Field> get _fields => _sections.expand((s) => s.fields);

  @override
  void initState() {
    super.initState();
    for (final f in _fields) {
      if (f.kind != _Kind.toggle) {
        _text[f.path] = TextEditingController()..addListener(_changed);
      }
    }
    _reset(ref.read(appSettingsProvider));
    _fetchLatest();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _fetchLatest() async {
    await ref.read(appSettingsProvider.notifier).refresh();
    if (!mounted) return;
    setState(() => _loading = false);
    // nothing typed yet: show what the server has now
    if (!_dirty) _reset(ref.read(appSettingsProvider));
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  // ---------- values ----------

  static dynamic _valueOf(AppSettings s, _Field f) =>
      (s.toJson()[f.group] as Map<String, dynamic>)[f.key];

  static String _fmt(num v) {
    final d = v.toDouble();
    return d == d.truncateToDouble() ? d.toInt().toString() : d.toString();
  }

  void _reset(AppSettings s) {
    _base = s;
    for (final f in _fields) {
      final v = _valueOf(s, f);
      switch (f.kind) {
        case _Kind.toggle:
          _toggles[f.path] = v == true;
        case _Kind.list:
          _text[f.path]!.text = (v as List)
              .map((e) => _fmt(e as num))
              .join(', ');
        case _Kind.decimal || _Kind.integer:
          _text[f.path]!.text = _fmt(v as num);
        case _Kind.version || _Kind.link:
          _text[f.path]!.text = v?.toString() ?? '';
      }
    }
    _serverErrors = {};
    if (mounted) setState(() {});
  }

  /// The typed value, or null when it can't be read.
  dynamic _parse(_Field f) {
    if (f.kind == _Kind.toggle) return _toggles[f.path];
    final raw = _text[f.path]!.text.trim();
    switch (f.kind) {
      case _Kind.decimal:
        final n = double.tryParse(raw);
        return (n == null || !n.isFinite) ? null : n;
      case _Kind.integer:
        return int.tryParse(raw);
      case _Kind.list:
        final parts = raw
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty);
        final out = <double>[];
        for (final p in parts) {
          final n = double.tryParse(p);
          if (n == null || !n.isFinite) return null;
          out.add(n);
        }
        return out..sort();
      case _Kind.version || _Kind.link:
        return raw; // empty is allowed: "not set"
      case _Kind.toggle:
        return null; // handled above
    }
  }

  String _textOf(String path) => _text[path]!.text.trim();

  static bool _same(dynamic a, dynamic b) {
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if ((a[i] as num).toDouble() != (b[i] as num).toDouble()) return false;
      }
      return true;
    }
    if (a is num && b is num) return a.toDouble() == b.toDouble();
    return a == b;
  }

  /// Only the changed groups and keys, as the server wants them.
  Map<String, dynamic> _changes() {
    final out = <String, Map<String, dynamic>>{};
    for (final f in _fields) {
      final v = _parse(f);
      if (v == null || _same(v, _valueOf(_base, f))) continue;
      (out[f.group] ??= {})[f.key] = v;
    }
    return out;
  }

  bool get _dirty => _fields.any((f) {
    final v = _parse(f);
    return v == null || !_same(v, _valueOf(_base, f));
  });

  String? _validate(_Field f, AppLocalizations l) {
    final server = _serverErrors[f.path];
    if (server != null) return server;
    final raw = _text[f.path]!.text.trim();
    switch (f.kind) {
      case _Kind.decimal:
        return double.tryParse(raw) == null ? l.setEnterNumber : null;
      case _Kind.integer:
        return int.tryParse(raw) == null ? l.setWholeNumber : null;
      case _Kind.list:
        final v = _parse(f) as List<double>?;
        if (v == null || v.isEmpty || v.length > 6) return l.setListFormat;
        if (v.toSet().length != v.length) return l.setListDuplicate;
        return null;
      case _Kind.version:
        if (raw.isEmpty) return null;
        if (!_isVersion(raw)) return l.setVersionFormat;
        if (f.key == 'min_version' &&
            AppVersion.isOlderThan(AppVersion.current, raw)) {
          // saving it would block this phone too, with no way back in
          return l.setMinAboveOwn(AppVersion.current.split('+').first);
        }
        final min = _textOf('app.min_version');
        if (f.key == 'latest_version' &&
            _isVersion(min) &&
            AppVersion.isOlderThan(raw, min)) {
          return l.setLatestBelowMin;
        }
        return null;
      case _Kind.link:
        return raw.isEmpty || raw.startsWith('https://')
            ? null
            : l.setHttpsLink;
      case _Kind.toggle:
        return null;
    }
  }

  static bool _isVersion(String v) => RegExp(r'^\d+\.\d+\.\d+$').hasMatch(v);

  /// Raising the minimum blocks every older app until it updates, so the
  /// admin confirms it (and hears about missing store links first).
  Future<bool> _confirmMinimum(Map<String, dynamic> changes) async {
    final min = (changes['app'] as Map<String, dynamic>?)?['min_version'];
    if (min is! String || min.isEmpty) return true;
    final l = context.l10n;
    final missingLink =
        _textOf('app.android_url').isEmpty || _textOf('app.ios_url').isEmpty;
    return DialogHelper.confirm(
      context,
      title: l.setMinConfirmTitle,
      message: [
        l.setMinConfirmBody(min),
        if (missingLink) l.setMinConfirmNoLink,
      ].join('\n\n'),
      confirmText: l.setSave,
      cancelText: l.empKeepEditing,
    );
  }

  // ---------- save ----------

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _serverErrors = {});
    if (!(_form.currentState?.validate() ?? false)) return;
    final changes = _changes();
    if (changes.isEmpty) return;
    if (!await _confirmMinimum(changes) || !mounted) return;

    final l = context.l10n;
    setState(() => _saving = true);
    try {
      final saved = await ref.read(appSettingsProvider.notifier).save(changes);
      if (!mounted) return;
      _reset(saved);
      AppSnackbar.success(context, l.setSaved);
    } on SettingsInvalid catch (e) {
      if (!mounted) return;
      final paths = _fields.map((f) => f.path).toSet();
      setState(() {
        _serverErrors = {
          for (final err in e.errors)
            if (paths.contains(err.key)) err.key: err.message,
        };
      });
      _form.currentState?.validate();
      // errors that have no field here (an unknown key) still need saying
      final shown = e.errors.every((err) => paths.contains(err.key));
      AppSnackbar.error(
        context,
        e.errors.length == 1 || !shown ? e.message : l.setFixErrors,
      );
    } on SettingsConflict catch (e) {
      if (!mounted) return;
      _reset(e.current.version > 0 ? e.current : ref.read(appSettingsProvider));
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.setConflictTitle),
          content: Text(l.setConflictBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l.commonOk),
            ),
          ],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmLeave() async {
    final l = context.l10n;
    final leave = await DialogHelper.confirm(
      context,
      title: l.profDiscardChanges,
      message: l.profUnsavedEdits,
      confirmText: l.empDiscard,
      cancelText: l.empKeepEditing,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final isSuper = ref.watch(sessionProvider.select((s) => s.isSuperAdmin));

    // a newer copy arrived (another screen, a refresh): take it unless the
    // admin has typed something
    ref.listen(appSettingsProvider, (_, next) {
      if (!_dirty && !_saving && next.version != _base.version) _reset(next);
    });

    final dirty = _dirty;
    return PopScope(
      canPop: !dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: AppIconButton(
            icon: Icons.arrow_back_ios,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(l.setTitle),
          bottom: _loading
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              : null,
        ),
        body: SafeArea(
          child: !isSuper
              ? EmptyView(
                  icon: Icons.lock_outline_rounded,
                  message: l.setNotAllowed,
                )
              : _body(l),
        ),
        bottomNavigationBar: !isSuper
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.lg,
                    AppSizes.sm,
                    AppSizes.lg,
                    AppSizes.md,
                  ),
                  child: AppButton(
                    label: l.setSave,
                    prefixIcon: Icons.save_outlined,
                    isLoading: _saving,
                    onPressed: dirty && !_loading ? _save : null,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _body(AppLocalizations l) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.darkOnSurfaceMuted);

    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.lg,
          AppSizes.md,
          AppSizes.lg,
          AppSizes.xl,
        ),
        children: [
          Text(l.setIntro, style: text.bodyMedium),
          if (_base.version > 0) ...[
            const SizedBox(height: AppSizes.xs),
            Text(
              l.setVersion(
                _base.version,
                DateFormatter.dateTime(_base.updatedAt),
              ),
              style: muted,
            ),
          ],
          for (final s in _sections) ...[
            const SizedBox(height: AppSizes.lg),
            ProfileCard(
              icon: s.icon,
              color: s.color,
              title: s.title(l),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.help(l), style: muted),
                  if (s.fields.first.group == 'app') ...[
                    const SizedBox(height: AppSizes.xs),
                    Text(
                      l.setThisPhoneVersion(AppVersion.current),
                      style: muted,
                    ),
                  ],
                  const SizedBox(height: AppSizes.md),
                  for (final f in s.fields) _fieldWidget(f, l),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _fieldWidget(_Field f, AppLocalizations l) {
    if (f.kind == _Kind.toggle) {
      // its own Material: the card's background would hide the ink
      return Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.label(l)),
          value: _toggles[f.path] ?? false,
          onChanged: _saving
              ? null
              : (v) => setState(() {
                  _toggles[f.path] = v;
                  _serverErrors.remove(f.path);
                }),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSizes.md),
      child: TextFormField(
        controller: _text[f.path],
        enabled: !_saving,
        keyboardType: switch (f.kind) {
          _Kind.integer => TextInputType.number,
          _Kind.decimal ||
          _Kind.version => const TextInputType.numberWithOptions(decimal: true),
          _Kind.link => TextInputType.url,
          _ => TextInputType.text, // lists need commas
        },
        autocorrect: f.kind != _Kind.link,
        validator: (_) => _validate(f, l),
        autovalidateMode: AutovalidateMode.onUserInteraction,
        onChanged: (_) {
          if (_serverErrors.remove(f.path) != null) setState(() {});
        },
        decoration: InputDecoration(
          labelText: f.label(l),
          helperText: f.help?.call(l),
          helperMaxLines: 3,
          errorMaxLines: 3,
        ),
      ),
    );
  }
}
