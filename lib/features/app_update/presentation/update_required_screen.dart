import 'dart:io';

import 'package:flutter/material.dart';
import 'package:micro_lending_app/core/app_version/app_version.dart';
import 'package:micro_lending_app/core/device/launcher_utils.dart';
import 'package:micro_lending_app/l10n/l10n_ext.dart';
import 'package:micro_lending_app/shared/design_system/constants/assets.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';
import 'package:micro_lending_app/shared/design_system/styles/spacing_style.dart';
import 'package:micro_lending_app/shared/widgets/app_button.dart';
import 'package:micro_lending_app/shared/helpers/snackbar_helper.dart';

/// Shown over the whole app when this version is too old (the server
/// answered 426, or the settings require a newer version). There is no way
/// past it except updating. Payments saved offline stay on the phone and
/// sync after the update.
class UpdateRequiredScreen extends StatelessWidget {
  final UpdateRequired update;
  const UpdateRequiredScreen({super.key, required this.update});

  /// The screen for [MaterialApp.builder], which replaces the Navigator. It
  /// gets its own Overlay so its snackbars (store unavailable) can show.
  static Widget standalone(UpdateRequired update) => Overlay(
    // a new update replaces the screen; initialEntries are read only once
    key: ObjectKey(update),
    initialEntries: [
      OverlayEntry(builder: (_) => UpdateRequiredScreen(update: update)),
    ],
  );

  String get _storeUrl =>
      (Platform.isIOS ? update.iosUrl : update.androidUrl).trim();

  Future<void> _openStore(BuildContext context) async {
    final opened = await LauncherUtils.openLink(_storeUrl);
    if (!opened && context.mounted) {
      AppSnackbar.error(context, context.l10n.updateStoreUnavailable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    final current = AppVersion.current.split('+').first;

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: Column(
                spacing: AppSizes.lg,
                children: [
                  // same logo tile as the login screen
                  Container(
                    width: 90,
                    height: 90,
                    padding: const EdgeInsets.all(AppSizes.sm),
                    decoration: BoxDecoration(
                      color: AppColors.darkSurface,
                      borderRadius: BorderRadius.circular(AppSizes.radiusLg),
                    ),
                    child: Image.asset(Assets.logo, fit: BoxFit.cover),
                  ),
                  Text(
                    l.updateHeading,
                    style: text.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    l.updateBody,
                    style: text.bodyMedium?.copyWith(
                      color: AppColors.darkOnSurfaceMuted,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSizes.lg),
                    decoration: BoxDecoration(
                      color: AppColors.darkSurface,
                      borderRadius: BorderRadius.circular(AppSizes.radiusLg),
                    ),
                    child: Column(
                      spacing: AppSizes.sm,
                      children: [
                        _VersionRow(label: l.updateYourVersion, value: current),
                        if (update.minVersion.isNotEmpty)
                          _VersionRow(
                            label: l.updateRequiredVersion,
                            value: update.minVersion,
                          ),
                      ],
                    ),
                  ),
                  AppGap.h8,
                  // without a store link (not set in the settings yet) a
                  // button could only fail, so say who to ask instead
                  if (_storeUrl.isEmpty)
                    Text(
                      l.updateAskAdmin,
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.warning,
                      ),
                      textAlign: TextAlign.center,
                    )
                  else
                    AppButton(
                      label: l.updateButton,
                      prefixIcon: Icons.system_update_rounded,
                      onPressed: () => _openStore(context),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VersionRow extends StatelessWidget {
  final String label;
  final String value;
  const _VersionRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: text.bodyMedium?.copyWith(color: AppColors.darkOnSurfaceMuted),
        ),
        Text(value, style: text.titleMedium),
      ],
    );
  }
}
