import 'package:micro_lending_app/features/settings/domain/app_settings.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:micro_lending_app/shared/helpers/route_guard.dart';
import 'package:micro_lending_app/l10n/l10n_ext.dart';
import 'package:micro_lending_app/shared/widgets/app_button.dart';
import 'package:micro_lending_app/shared/widgets/app_icon_button.dart';
import 'package:micro_lending_app/shared/widgets/app_otp_input.dart';
import 'package:micro_lending_app/features/auth/data/auth_providers.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';
import 'package:micro_lending_app/core/device/device_utils.dart';
import 'package:micro_lending_app/core/utils/formatters/phone_formatter.dart';
import 'package:micro_lending_app/shared/helpers/snackbar_helper.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';

/// Bottom sheet that verifies an OTP that was already sent.
/// Returns true when the code was verified, false if the user closed it.
class OtpVerificationSheet extends ConsumerStatefulWidget {
  final String phoneNumber; // +91XXXXXXXXXX
  final String purpose;
  final int length;

  /// Seconds before the first resend; null = settings.auth.otp_resend_seconds.
  final int? initialCooldown;

  const OtpVerificationSheet({
    super.key,
    required this.phoneNumber,
    required this.purpose,
    this.length = 6,
    this.initialCooldown,
  });

  static Future<bool> show(
    BuildContext context, {
    required String phoneNumber,
    required String purpose,
  }) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true, // lets the sheet rise above the keyboard
      enableDrag: false, // can't be swiped away mid-request
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSizes.radiusXl),
        ),
      ),
      builder: (_) =>
          OtpVerificationSheet(phoneNumber: phoneNumber, purpose: purpose),
    );
    return result ?? false;
  }

  @override
  ConsumerState<OtpVerificationSheet> createState() =>
      _OtpVerificationSheetState();
}

class _OtpVerificationSheetState extends ConsumerState<OtpVerificationSheet> {
  final _otp = TextEditingController();
  Timer? _timer;
  int _secondsRemaining = 0;
  int _cooldown = 0; // grows by settings.auth.otp_resend_step_seconds
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cooldown =
        widget.initialCooldown ?? AppSettings.current.auth.otpResendSeconds;
    _secondsRemaining = _cooldown; // the code was sent just before opening
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        t.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining--);
      }
    });
  }

  Future<void> _verify(String code) async {
    if (_loading) return;
    if (code.length != widget.length) {
      setState(() => _error = context.l10n.otpEnterComplete(widget.length));
      return;
    }

    DeviceUtils.hideKeyboard(context);
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await ref
          .read(authRepositoryProvider)
          .verifyOtpCode(
            phoneNumber: widget.phoneNumber,
            purpose: widget.purpose,
            otpCode: code,
          );
      if (mounted) context.popIfTop(true);
    } on ApiException catch (e) {
      DeviceUtils.error();
      _otp.clear(); // so they can retype straight away
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    if (_secondsRemaining > 0 || _loading) return;
    setState(() => _loading = true);

    try {
      final res = await ref
          .read(authRepositoryProvider)
          .sendOtpCode(
            phoneNumber: widget.phoneNumber,
            purpose: widget.purpose,
          );
      if (!mounted) return;

      if (!res.success) {
        setState(() => _error = res.message);
        return;
      }

      _otp.clear();
      setState(() {
        _error = null;
        _cooldown += AppSettings.current.auth.otpResendStepSeconds;
        _secondsRemaining = _cooldown;
      });
      _startTimer();
      AppSnackbar.success(context, context.l10n.otpNewCodeSent);
    } on ApiException catch (e) {
      DeviceUtils.error();
      if (!mounted) return;
      setState(() => _error = e.message);
      // too soon: count down the server's wait instead of ours
      final wait = e.retryAfterSeconds;
      if (wait != null) {
        setState(() => _secondsRemaining = wait);
        _startTimer();
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: !_loading, // back button is blocked while verifying
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSizes.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSizes.lg,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.l10n.otpVerifyPhone,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineSmall,
                      ),
                    ),
                    AppIconButton(
                      icon: Icons.close,
                      color: AppColors.darkOnSurface,
                      onPressed: () => _loading
                          ? null
                          : () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
                Text(
                  context.l10n.otpEnterCodeSentTo(
                    widget.length,
                    PhoneFormatter.masked(widget.phoneNumber),
                  ),
                  style: textTheme.bodyMedium,
                ),
                AppOtpInput(
                  controller: _otp,
                  length: widget.length,
                  autofocus: true,
                  errorText: _error,
                  enabled: !_loading,
                  filledColor: AppColors.darkBorder,
                  focusedColor: AppColors.darkRim,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onCompleted: _verify,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: _secondsRemaining > 0
                      ? Text(
                          context.l10n.otpResendIn(_secondsRemaining),
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.darkOnSurfaceMuted,
                          ),
                        )
                      : TextButton(
                          onPressed: _loading ? null : _resend,
                          child: Text(
                            context.l10n.otpResend,
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.success,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                ),
                AppButton(
                  label: context.l10n.commonContinue,
                  suffixIcon: Icons.arrow_forward,
                  isLoading: _loading,
                  onPressed: () => _verify(_otp.text.trim()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
