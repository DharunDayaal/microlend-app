import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:micro_lending_app/app/router/router_provider.dart';
import 'package:micro_lending_app/core/connectivity/connection_monitor.dart';
import 'package:micro_lending_app/core/network/saved_data.dart';
import 'package:micro_lending_app/core/utils/formatters/date_formatter.dart';
import 'package:micro_lending_app/features/loans/data/payment_outbox.dart';
import 'package:micro_lending_app/features/loans/presentation/widgets/sync_review_sheet.dart';
import 'package:micro_lending_app/l10n/l10n_ext.dart';
import 'package:micro_lending_app/l10n/l10n_labels.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';

/// What the app tells the user about the network, once per change.
enum NoticeKind {
  offline,
  weak,
  backOnline,
  syncing,
  synced,
  failed,
  flagged,
  expiring,
  savedData,
}

/// The parts of the network, payment queue and saved data that notices
/// depend on.
@immutable
class NetSnapshot {
  final ConnectionQuality quality;
  final bool syncing;
  final int waiting;
  final int failed;
  final int flagged;

  /// Waiting payments close to the server's age limit (settings.offline), and the earliest
  /// of their deadlines.
  final int expiring;
  final DateTime? firstDeadline;

  /// When the saved data on screen was saved (null: fresh).
  final DateTime? savedAt;

  const NetSnapshot({
    this.quality = ConnectionQuality.good,
    this.syncing = false,
    this.waiting = 0,
    this.failed = 0,
    this.flagged = 0,
    this.expiring = 0,
    this.firstDeadline,
    this.savedAt,
  });

  factory NetSnapshot.of(
    ConnectionQuality q,
    PaymentOutboxState o, {
    DateTime? savedAt,
    DateTime? now,
  }) {
    final expiring = o.expiringAt(now ?? DateTime.now());
    return NetSnapshot(
      quality: q,
      syncing: o.syncing && o.waiting.isNotEmpty,
      waiting: o.waiting.length,
      failed: o.failed.length,
      flagged: o.flagged.length,
      expiring: expiring.length,
      firstDeadline: expiring.isEmpty
          ? null
          : expiring
                .map((p) => p.deadline)
                .reduce((a, b) => a.isBefore(b) ? a : b),
      savedAt: savedAt,
    );
  }
}

abstract final class ConnectionNotices {
  /// How long a notice stays before hiding itself. Null: it stays until the
  /// situation changes or the user dismisses it.
  static Duration? lifetime(NoticeKind k) => switch (k) {
    NoticeKind.weak || NoticeKind.savedData => const Duration(seconds: 4),
    NoticeKind.backOnline ||
    NoticeKind.synced => const Duration(milliseconds: 2500),
    NoticeKind.offline ||
    NoticeKind.syncing ||
    NoticeKind.failed ||
    NoticeKind.flagged ||
    NoticeKind.expiring => null,
  };

  /// Notices with a Review button (they open the review sheet).
  static bool reviewable(NoticeKind k) =>
      k == NoticeKind.failed || k == NoticeKind.flagged;

  /// The notice to show after [prev] became [next], given what is showing
  /// now ([current]). Returns [current] when nothing worth saying changed,
  /// or null to hide it.
  static NoticeKind? next(
    NetSnapshot prev,
    NetSnapshot next,
    NoticeKind? current,
  ) {
    // most important first: money that needs attention
    if (next.failed > prev.failed) return NoticeKind.failed;
    if (next.expiring > prev.expiring) return NoticeKind.expiring;
    if (next.flagged > prev.flagged) return NoticeKind.flagged;
    if (next.syncing && !prev.syncing) return NoticeKind.syncing;
    if (prev.syncing && !next.syncing) {
      if (next.waiting == 0) return NoticeKind.synced;
      if (next.quality == ConnectionQuality.offline) {
        return NoticeKind.offline;
      }
      return current == NoticeKind.syncing ? null : current;
    }
    if (next.quality != prev.quality) {
      return switch (next.quality) {
        ConnectionQuality.offline => NoticeKind.offline,
        ConnectionQuality.weak => NoticeKind.weak,
        ConnectionQuality.good =>
          // a sync starting right after takes over from this
          NoticeKind.backOnline,
      };
    }
    // saved data shown on a connection that isn't offline (weak, slow):
    // offline already says so in its own notice
    if (next.savedAt != null &&
        prev.savedAt == null &&
        next.quality != ConnectionQuality.offline) {
      return NoticeKind.savedData;
    }
    // what a sticky notice was about is gone
    if ((current == NoticeKind.failed && next.failed == 0) ||
        (current == NoticeKind.flagged && next.flagged == 0) ||
        (current == NoticeKind.expiring && next.expiring == 0)) {
      return null;
    }
    return current;
  }
}

/// Wraps every screen (MaterialApp.builder). Shows a floating notice at the
/// top when the connection or the payment sync changes, then hides it; on a
/// good connection with nothing to say, nothing is shown.
class ConnectionFrame extends ConsumerStatefulWidget {
  final Widget child;
  const ConnectionFrame({super.key, required this.child});

  @override
  ConsumerState<ConnectionFrame> createState() => _ConnectionFrameState();
}

class _ConnectionFrameState extends ConsumerState<ConnectionFrame> {
  NoticeKind? _notice;
  NetSnapshot _last = const NetSnapshot();
  Timer? _hide;

  /// The age-limit check depends on the date, so look again on resume.
  late final AppLifecycleListener _lifecycle;

  NetSnapshot _snapshot() => NetSnapshot.of(
    ref.read(connectionProvider),
    ref.read(paymentOutboxProvider),
    savedAt: ref.read(savedDataProvider),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onChange);
    _last = _snapshot();
    // something already worth saying at start (good: nothing)
    _show(ConnectionNotices.next(const NetSnapshot(), _last, null));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _hide?.cancel();
    super.dispose();
  }

  void _onChange() {
    final now = _snapshot();
    final kind = ConnectionNotices.next(_last, now, _notice);
    _last = now;
    if (kind != _notice) {
      _show(kind);
    } else if (mounted) {
      setState(() {}); // same notice, new counts
    }
  }

  void _show(NoticeKind? kind) {
    _hide?.cancel();
    if (mounted) setState(() => _notice = kind);
    final life = kind == null ? null : ConnectionNotices.lifetime(kind);
    if (life != null) {
      _hide = Timer(life, () {
        if (mounted && _notice == kind) setState(() => _notice = null);
      });
    }
  }

  void _review() {
    _show(null);
    final ctx = ref
        .read(routerProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (ctx != null) showSyncReviewSheet(ctx);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectionProvider, (_, _) => _onChange());
    ref.listen(paymentOutboxProvider, (_, _) => _onChange());
    ref.listen(savedDataProvider, (_, _) => _onChange());
    final top = MediaQuery.paddingOf(context).top;
    final notice = _notice;

    return Stack(
      children: [
        widget.child,
        Positioned(
          top: top + AppSizes.sm,
          left: AppSizes.md,
          right: AppSizes.md,
          child: Align(
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              reverseDuration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -0.6),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: notice == null
                  ? const SizedBox.shrink()
                  : ConnectionNotice(
                      key: ValueKey(notice),
                      kind: notice,
                      snapshot: _last,
                      onDismiss: () => _show(null),
                      onReview: _review,
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The floating card: tinted icon, title, one line of detail, and an action
/// or a close button. Swipe up to dismiss.
class ConnectionNotice extends StatelessWidget {
  final NoticeKind kind;
  final NetSnapshot snapshot;
  final VoidCallback onDismiss;
  final VoidCallback onReview;

  const ConnectionNotice({
    super.key,
    required this.kind,
    required this.snapshot,
    required this.onDismiss,
    required this.onReview,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final waiting = snapshot.waiting;
    final savedAt = snapshot.savedAt;
    final saved = savedAt == null
        ? null
        : l.netSavedAgo(agoText(context, savedAt));

    final (
      Color color,
      IconData icon,
      String title,
      String? body,
    ) = switch (kind) {
      NoticeKind.offline => (
        AppColors.progressDanger,
        Icons.cloud_off_rounded,
        l.netOfflineTitle,
        [
          saved ?? l.netOfflineBody,
          if (waiting > 0) l.syncWaiting(waiting),
        ].join(' · '),
      ),
      NoticeKind.weak => (
        AppColors.warning,
        Icons.network_check_rounded,
        l.netWeak,
        l.netWeakBody,
      ),
      NoticeKind.backOnline => (
        AppColors.success,
        Icons.wifi_rounded,
        l.netBackOnline,
        null,
      ),
      NoticeKind.syncing => (
        AppColors.stepCurrentLabel,
        Icons.sync_rounded,
        l.netSyncing(waiting),
        null,
      ),
      NoticeKind.synced => (
        AppColors.success,
        Icons.cloud_done_rounded,
        l.netSynced,
        null,
      ),
      NoticeKind.failed => (
        AppColors.progressDanger,
        Icons.error_outline_rounded,
        l.syncFailed(snapshot.failed),
        l.syncFailedTitle,
      ),
      NoticeKind.flagged => (
        AppColors.warning,
        Icons.flag_outlined,
        l.syncFlaggedTitle(snapshot.flagged),
        l.syncFlaggedHelp,
      ),
      NoticeKind.expiring => (
        AppColors.warning,
        Icons.schedule_rounded,
        l.syncExpiringTitle(snapshot.expiring),
        l.syncExpiringBody(
          DateFormatter.date(snapshot.firstDeadline ?? DateTime.now()),
        ),
      ),
      NoticeKind.savedData => (
        AppColors.stepCurrentLabel,
        Icons.history_rounded,
        saved ?? l.netWeak,
        l.netWeakBody,
      ),
    };

    final sticky = ConnectionNotices.lifetime(kind) == null;

    return Semantics(
      liveRegion: true,
      container: true,
      child: Dismissible(
        key: ValueKey('dismiss-$kind'),
        direction: DismissDirection.up,
        onDismissed: (_) => onDismiss(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Material(
            color: AppColors.darkSurface,
            elevation: 8,
            shadowColor: Colors.black54,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.radiusLg),
              side: BorderSide(color: color.withAlpha(90)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.sm + 2,
                AppSizes.sm + 2,
                AppSizes.xs,
                AppSizes.sm + 2,
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color.withAlpha(40),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: kind == NoticeKind.syncing
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: color,
                            ),
                          )
                        : Icon(icon, size: 18, color: color),
                  ),
                  const SizedBox(width: AppSizes.sm + 2),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.darkOnSurface,
                          ),
                        ),
                        if (body != null)
                          Text(
                            body,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.labelSmall?.copyWith(
                              color: AppColors.darkOnSurfaceMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (ConnectionNotices.reviewable(kind))
                    TextButton(
                      onPressed: onReview,
                      style: TextButton.styleFrom(foregroundColor: color),
                      child: Text(l.syncReview),
                    ),
                  if (sticky && kind != NoticeKind.syncing)
                    // no tooltip: this sits above the Navigator, which
                    // owns the overlay tooltips need
                    Semantics(
                      button: true,
                      label: l.netDismiss,
                      excludeSemantics: true,
                      child: IconButton(
                        key: const ValueKey('notice-dismiss'),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.darkOnSurfaceMuted,
                        ),
                        onPressed: onDismiss,
                      ),
                    )
                  else
                    const SizedBox(width: AppSizes.sm),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
