import 'package:micro_lending_app/core/utils/validators.dart';
import 'package:micro_lending_app/features/settings/domain/app_settings.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:micro_lending_app/l10n/l10n_ext.dart';
import 'package:micro_lending_app/shared/design_system/styles/spacing_style.dart';
import 'package:micro_lending_app/shared/widgets/app_button.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';
import 'package:micro_lending_app/core/utils/formatters/phone_formatter.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/shared/helpers/route_guard.dart';

Future<T?> showProfileSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.darkSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppSizes.radiusXl),
      ),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSizes.lg),
        child: builder(ctx),
      ),
    ),
  );
}

class _SheetTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  const _SheetTitle(this.title, [this.subtitle]);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: text.headlineSmall),
        if (subtitle != null)
          Text(
            subtitle!,
            style: text.labelLarge?.copyWith(
              color: AppColors.darkOnSurfaceMuted,
            ),
          ),
        AppGap.h16,
      ],
    );
  }
}

// =============== change password ===============

class ChangePasswordSheet extends StatefulWidget {
  final Future<String?> Function(String current, String next) onSubmit;
  const ChangePasswordSheet({super.key, required this.onSubmit});

  @override
  State<ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<ChangePasswordSheet> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _show = false;
  bool _saving = false;
  String? _currentErr;
  String? _err;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _err = null;
      _currentErr = null;
    });

    final err = await widget.onSubmit(_current.text, _next.text);
    if (!mounted) return;

    if (err == null) {
      context.popIfTop(true);
      return;
    }
    setState(() {
      _saving = false;
      if (err.toLowerCase().contains('current')) {
        _currentErr = err;
      } else {
        _err = err;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    InputDecoration deco(String label) => InputDecoration(
      labelText: label,
      suffixIcon: IconButton(
        tooltip: _show
            ? context.l10n.profHidePasswords
            : context.l10n.profShowPasswords,
        onPressed: () => setState(() => _show = !_show),
        icon: Icon(
          _show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        ),
      ),
    );

    return BusySheetGuard(
      busy: _saving,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SheetTitle(
              context.l10n.profChangePassword,
              context.l10n.profOtherDevicesSignedOut,
            ),
            TextFormField(
              controller: _current,
              enabled: !_saving,
              obscureText: !_show,
              forceErrorText: _currentErr,
              validator: (v) =>
                  (v ?? '').isEmpty ? context.l10n.profEnterCurrent : null,
              decoration: deco(context.l10n.profCurrentPassword),
            ),
            AppGap.h12,
            TextFormField(
              controller: _next,
              enabled: !_saving,
              obscureText: !_show,
              validator: (v) {
                final s = v ?? '';
                // the organization's password rules (settings.auth)
                final rules = context.validators.password(s);
                if (rules != null) return rules;
                if (s == _current.text) {
                  return context.l10n.profDifferentPassword;
                }
                return null;
              },
              decoration: deco(context.l10n.profNewPassword),
            ),
            AppGap.h12,
            TextFormField(
              controller: _confirm,
              enabled: !_saving,
              obscureText: !_show,
              validator: (v) =>
                  v == _next.text ? null : context.l10n.empPasswordsMismatch,
              decoration: deco(context.l10n.profConfirmNewPassword),
            ),
            if (_err != null) ...[
              AppGap.h8,
              Text(
                _err!,
                style: text.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            AppGap.h16,
            AppButton(
              label: context.l10n.profUpdatePassword,
              radius: AppSizes.md,
              isLoading: _saving,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

// =============== change phone: new number, OTP, save ===============

class ChangePhoneSheet extends StatefulWidget {
  final String currentPhone;
  final Future<void> Function(String phone) sendOtp;
  final Future<void> Function(String phone, String code) verifyOtp;
  final Future<String?> Function(String phone) save;

  const ChangePhoneSheet({
    super.key,
    required this.currentPhone,
    required this.sendOtp,
    required this.verifyOtp,
    required this.save,
  });

  @override
  State<ChangePhoneSheet> createState() => _ChangePhoneSheetState();
}

class _ChangePhoneSheetState extends State<ChangePhoneSheet> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  Timer? _timer;
  int _step = 0; // 0 = number, 1 = code
  int _cooldown = 0;
  int _sends = 0; // codes sent so far: each resend waits longer
  bool _busy = false;
  String? _err;
  String _target = '';

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _timer?.cancel();
    setState(() => _cooldown = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _cooldown <= 1) {
        t.cancel();
        if (mounted) setState(() => _cooldown = 0);
        return;
      }
      setState(() => _cooldown--);
    });
  }

  Future<void> _send() async {
    final digits = _phone.text.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.length < 10 || digits.length > 15) {
      setState(() => _err = context.l10n.empInvalidMobile);
      return;
    }
    final phone = PhoneFormatter.toE164(_phone.text);
    if (phone == widget.currentPhone) {
      setState(() => _err = context.l10n.profSamePhone);
      return;
    }

    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.sendOtp(phone);
      if (!mounted) return;
      _target = phone;
      _code.clear();
      setState(() => _step = 1);
      _startCooldown(AppSettings.current.auth.otpWaitAfter(_sends++));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _err = e.message);
      // too soon: count down the server's wait
      final wait = e.retryAfterSeconds;
      if (wait != null) _startCooldown(wait);
    } catch (_) {
      if (mounted) setState(() => _err = context.l10n.profSendCodeFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    if (_code.text.length != 6) {
      setState(() => _err = context.l10n.profEnterCode);
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.verifyOtp(_target, _code.text);
      final err = await widget.save(_target);
      if (!mounted) return;
      if (err == null) {
        context.popIfTop(true);
        return;
      }
      setState(() {
        _err = err;
        // a lapsed verification sends the user back to the code step
        if (err.toLowerCase().contains('verified')) _code.clear();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } catch (_) {
      if (mounted) setState(() => _err = context.l10n.profSomethingWrong);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return BusySheetGuard(
      busy: _busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SheetTitle(
            context.l10n.profChangePhone,
            _step == 0
                ? context.l10n.profWillSendCode
                : context.l10n.profCodeSentTo(PhoneFormatter.display(_target)),
          ),
          if (_step == 0)
            TextField(
              controller: _phone,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d+ ]')),
              ],
              decoration: InputDecoration(labelText: context.l10n.profNewPhone),
            )
          else
            TextField(
              controller: _code,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: context.l10n.profSixDigitCode,
                counterText: '',
              ),
            ),
          if (_err != null) ...[
            AppGap.h8,
            Text(
              _err!,
              style: text.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          AppGap.h16,
          AppButton(
            label: _step == 0
                ? context.l10n.profSendCode
                : context.l10n.profVerifyUpdate,
            radius: AppSizes.md,
            isLoading: _busy,
            onPressed: _step == 0 ? _send : _verify,
          ),
          if (_step == 1) ...[
            AppGap.h8,
            Row(
              children: [
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _step = 0;
                          _err = null;
                        }),
                  child: Text(context.l10n.profUseAnother),
                ),
                const Spacer(),
                TextButton(
                  onPressed: (_busy || _cooldown > 0) ? null : _send,
                  child: Text(
                    _cooldown > 0
                        ? context.l10n.profResendIn(_cooldown)
                        : context.l10n.profResendCode,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
