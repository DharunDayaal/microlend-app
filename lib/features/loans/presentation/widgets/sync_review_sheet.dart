import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:micro_lending_app/core/utils/formatters/currency_formatter.dart';
import 'package:micro_lending_app/core/utils/formatters/date_formatter.dart';
import 'package:micro_lending_app/core/utils/formatters/text_formatter.dart';
import 'package:micro_lending_app/features/loans/data/payment_outbox.dart';
import 'package:micro_lending_app/features/loans/domain/entities/pending_payment.dart';
import 'package:micro_lending_app/features/loans/presentation/formatting/payment_flags.dart';
import 'package:micro_lending_app/l10n/l10n_ext.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';
import 'package:micro_lending_app/shared/design_system/styles/spacing_style.dart';

/// Payments from a sync that need the collector's eyes: rejected ones (not
/// recorded, with the server's reason) and flagged ones (recorded, but
/// marked for an admin to check).
Future<void> showSyncReviewSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSizes.radiusXl),
        ),
      ),
      builder: (_) => const SyncReviewSheet(),
    );

class SyncReviewSheet extends ConsumerWidget {
  const SyncReviewSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final outbox = ref.watch(paymentOutboxProvider);
    final failed = outbox.failed;
    final flagged = outbox.flagged;
    void dismiss(PendingPayment p) =>
        ref.read(paymentOutboxProvider.notifier).dismiss(p.key);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSizes.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (failed.isEmpty && flagged.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSizes.md),
              child: Text(l.syncNothingToReview, style: text.bodyMedium),
            ),
          if (failed.isNotEmpty) ...[
            Text(l.syncRejectedSection, style: text.headlineSmall),
            AppGap.h4,
            _Help(l.syncFailedHelp),
            for (final p in failed)
              _Item(
                p: p,
                reason: p.failure ?? '',
                color: AppColors.progressDanger,
                icon: Icons.error_outline_rounded,
                action: l.syncRemove,
                onAction: () => dismiss(p),
              ),
            AppGap.h16,
          ],
          if (flagged.isNotEmpty) ...[
            Text(l.syncFlaggedSection, style: text.headlineSmall),
            AppGap.h4,
            _Help(l.syncFlaggedHelp),
            for (final p in flagged)
              _Item(
                p: p,
                reason: paymentFlagsText(l, p.flags),
                color: AppColors.warning,
                icon: Icons.flag_outlined,
                action: l.syncOk,
                onAction: () => dismiss(p),
              ),
          ],
        ],
      ),
    );
  }
}

class _Help extends StatelessWidget {
  final String text;
  const _Help(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSizes.sm),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: AppColors.darkOnSurfaceMuted),
    ),
  );
}

class _Item extends StatelessWidget {
  final PendingPayment p;
  final String reason;
  final Color color;
  final IconData icon;
  final String action;
  final VoidCallback onAction;

  const _Item({
    required this.p,
    required this.reason,
    required this.color,
    required this.icon,
    required this.action,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(
        '${TextFormatter.dummyId(p.loanId, '#LN')} • '
        '${l.syncItemLine(CurrencyFormatter.format(p.amount), p.weekNumber, DateFormatter.dateTime(p.collectedAt))}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(reason, style: text.bodySmall?.copyWith(color: color)),
      trailing: TextButton(onPressed: onAction, child: Text(action)),
    );
  }
}
