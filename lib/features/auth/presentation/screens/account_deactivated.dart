import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:micro_lending_app/l10n/l10n_ext.dart';
import 'package:micro_lending_app/shared/design_system/constants/assets.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';
import 'package:micro_lending_app/shared/design_system/styles/spacing_style.dart';
import 'package:micro_lending_app/shared/session/session_controller.dart';
import 'package:micro_lending_app/shared/widgets/app_button.dart';
import 'package:micro_lending_app/shared/widgets/auth_app_bar.dart';

/// Shown when the server answers ACCOUNT_DEACTIVATED, at login or on any
/// request. The session is already over (tokens cleared); the only way on
/// is back to sign in.
class AccountDeactivatedScreen extends ConsumerWidget {
  const AccountDeactivatedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(AppSizes.radiusXl);

    // the router follows the session and opens the login screen
    void backToSignIn() => ref.read(sessionProvider.notifier).signedOut();

    return PopScope(
      canPop: false, // there is nothing behind this screen to go back to
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) backToSignIn();
      },
      child: Scaffold(
        appBar: AuthAppBar(title: context.l10n.deactTitle),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(AppSizes.lg),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - AppSizes.lg * 2,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSizes.lg),
                      decoration: BoxDecoration(
                        color: AppColors.approvalBase,
                        borderRadius: radius,
                        border: Border.all(color: AppColors.darkBorder),
                        gradient: RadialGradient(
                          center: Alignment.topLeft,
                          radius: 2.4,
                          colors: [
                            AppColors.dangerContainer.withAlpha(70),
                            AppColors.approvalBase,
                          ],
                        ),
                      ),
                      child: Column(
                        spacing: AppSizes.lg,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 110,
                                height: 110,
                                padding: const EdgeInsets.all(20),
                                decoration: const BoxDecoration(
                                  color: AppColors.darkSurface,
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(24),
                                  ),
                                ),
                                child: Image.asset(
                                  Assets.logo,
                                  fit: BoxFit.contain,
                                ),
                              ),
                              Positioned(
                                bottom: -6,
                                right: -6,
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: const BoxDecoration(
                                    color: AppColors.danger,
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(12),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.block_rounded,
                                    size: 20,
                                    color: AppColors.darkBackground,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSizes.sm,
                              horizontal: AppSizes.lg,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.dangerContainer.withAlpha(40),
                              borderRadius: BorderRadius.circular(
                                AppSizes.radiusXl,
                              ),
                              border: Border.all(
                                color: AppColors.progressDanger.withAlpha(100),
                              ),
                            ),
                            child: Text(
                              context.l10n.deactBadge,
                              style: text.labelLarge?.copyWith(
                                color: AppColors.progressDanger,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          Text(
                            context.l10n.deactHeading,
                            style: text.headlineMedium,
                            textAlign: TextAlign.center,
                          ),
                          Text(
                            context.l10n.deactBody,
                            style: text.bodyMedium?.copyWith(
                              color: AppColors.darkOnSurfaceMuted,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    AppGap.h16,
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSizes.lg),
                      decoration: BoxDecoration(
                        color: AppColors.darkSurface,
                        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: AppSizes.md,
                        children: [
                          const Icon(
                            Icons.support_agent_rounded,
                            color: AppColors.stepCurrentLabel,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: AppSizes.xs,
                              children: [
                                Text(
                                  context.l10n.deactWhatNow,
                                  style: text.headlineSmall,
                                ),
                                Text(
                                  context.l10n.deactWhatNowBody,
                                  style: text.bodyMedium?.copyWith(
                                    color: AppColors.darkOnSurfaceMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppGap.h24,
                    AppButton(
                      label: context.l10n.deactBackToSignIn,
                      prefixIcon: Icons.login_rounded,
                      onPressed: backToSignIn,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
