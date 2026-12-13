import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:micro_lending_app/l10n/l10n_ext.dart';
import 'package:micro_lending_app/shared/widgets/app_icon_button.dart';
import 'package:micro_lending_app/features/exports/domain/entities/export.dart';
import 'package:micro_lending_app/features/manage/domain/entities/managed_account.dart';
import 'package:micro_lending_app/features/manage/domain/entities/team.dart';
import 'package:micro_lending_app/shared/session/models/user_role.dart';
import 'package:micro_lending_app/features/manage/data/manage_providers.dart';
import 'package:micro_lending_app/features/exports/presentation/widgets/export_sheet.dart';
import 'package:micro_lending_app/features/manage/presentation/controllers/accounts_list_controller.dart';
import 'package:micro_lending_app/features/manage/presentation/widgets/account_sheet.dart';
import 'package:micro_lending_app/features/manage/presentation/widgets/manage_widgets.dart';
import 'package:micro_lending_app/features/profile/presentation/widgets/profile_widgets.dart';
import 'package:micro_lending_app/app/router/app_routes.dart';
import 'package:micro_lending_app/shared/design_system/constants/colors.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';
import 'package:micro_lending_app/shared/helpers/dialog_helper.dart';
import 'package:micro_lending_app/shared/helpers/snackbar_helper.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/shared/session/session_controller.dart';

class ManageUsersScreen extends ConsumerStatefulWidget {
  const ManageUsersScreen({super.key});

  @override
  ConsumerState<ManageUsersScreen> createState() => _ManageUsersScreenState();
}

class _ManageUsersScreenState extends ConsumerState<ManageUsersScreen> {
  bool get _isSuper => ref.read(sessionProvider).isSuperAdmin;

  String? _adminFilter; // SUPER_ADMIN only
  String? _adminFilterName;

  AccountsListController get _list =>
      ref.read(accountsListProvider(AccountKind.employees).notifier);

  TeamSummary? _overview; // SUPER_ADMIN: every team
  TeamSummary? _scoped; // an ADMIN's team, or the chosen admin's
  bool _headerLoading = true;
  String? _headerError;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _loadHeader(); // the list loads itself
  }

  Future<void> _loadHeader() async {
    setState(() {
      _headerLoading = _overview == null && _scoped == null;
      _headerError = null;
    });
    try {
      final overview = _isSuper
          ? await ref.read(manageRepositoryProvider).team()
          : null;
      final scoped = _isSuper
          ? (_adminFilter == null
                ? null
                : await ref
                      .read(manageRepositoryProvider)
                      .team(adminId: _adminFilter))
          : await ref.read(manageRepositoryProvider).team();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _scoped = scoped;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _headerError = e.message);
    } finally {
      if (mounted) setState(() => _headerLoading = false);
    }
  }

  Future<void> _refresh() =>
      Future.wait([_list.refresh(showSkeleton: false), _loadHeader()]);

  void _setAdmin(String? id, String? name) {
    setState(() {
      _adminFilter = id;
      _adminFilterName = name;
    });
    _list.setAdminFilter(_isSuper ? id : null);
    _loadHeader();
  }

  int get _pending {
    final s = _scoped;
    if (s != null) {
      return s.members.where((m) => m.isActive && !m.isVerified).length;
    }
    return _overview?.teams.fold<int>(0, (a, t) => a + t.pendingCount) ?? 0;
  }

  Widget _header() {
    if (_headerLoading) return const StatStripSkeleton();
    final s = _scoped;
    final o = _overview;
    if (s == null && o == null) {
      return CardMessage(
        message: _headerError ?? context.l10n.manCountsFailed,
        onRetry: _loadHeader,
      );
    }

    if (s != null) {
      final m = s.members;
      final active = m.where((x) => x.isActive && x.isVerified).length;
      final inactive = m.where((x) => !x.isActive).length;
      return StatStrip(
        items: [
          (
            context.l10n.manPending,
            '${m.where((x) => x.isActive && !x.isVerified).length}',
            context.l10n.manAwaitingApproval,
            AppColors.warning,
          ),
          (
            context.l10n.manActive,
            '$active',
            context.l10n.manCanSignIn,
            AppColors.success,
          ),
          (
            context.l10n.manInactive,
            '$inactive',
            context.l10n.manDeactivatedLower,
            AppColors.progressDanger,
          ),
        ],
      );
    }

    final teams = o!.teams;
    return StatStrip(
      items: [
        (
          context.l10n.manPending,
          '$_pending',
          context.l10n.manAwaitingApproval,
          AppColors.warning,
        ),
        (
          context.l10n.manTeams,
          '${teams.length}',
          context.l10n.manApprovedAdmins,
          AppColors.success,
        ),
        (
          context.l10n.manEmployees,
          '${teams.fold<int>(0, (a, t) => a + t.membersCount)}',
          context.l10n.manAcrossTeams,
          AppColors.stepCurrentLabel,
        ),
      ],
    );
  }

  // ---------- actions ----------

  Future<bool> _run(
    ManagedAccount a,
    Future<ManagedAccount> Function() call,
    String Function(ManagedAccount updated) message,
  ) async {
    setState(() => _busyId = a.id);
    try {
      final updated = await call();
      if (!mounted) return false;
      _list.replace(updated);
      _loadHeader();
      AppSnackbar.success(context, message(updated));
      return true;
    } on ApiException catch (e) {
      if (mounted) AppSnackbar.error(context, e.message);
      return false;
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<bool> _approve(ManagedAccount a) => _run(
    a,
    () => ref.read(manageRepositoryProvider).setEmployeeVerified(a.id, true),
    (u) => context.l10n.manApprovedCanSignIn(a.displayName),
  );

  /// A swipe approves only after asking (a stray swipe must not give
  /// someone access); the Approve button acts at once, as before.
  Future<bool> _approveAfterConfirm(ManagedAccount a) async {
    final ok = await DialogHelper.confirm(
      context,
      title: context.l10n.manApproveTitle(a.displayName),
      message: context.l10n.manApproveMessage,
      confirmText: context.l10n.manApprove,
    );
    if (!ok || !mounted) return false;
    return _approve(a);
  }

  Future<bool> _reject(ManagedAccount a) async {
    final ok = await DialogHelper.confirm(
      context,
      title: context.l10n.manRejectTitle(a.displayName),
      message: context.l10n.manRejectMessage,
      confirmText: context.l10n.manReject,
    );
    if (!ok || !mounted) return false;
    return _run(
      a,
      () => ref.read(manageRepositoryProvider).setEmployeeActive(a.id, false),
      (u) => context.l10n.manRejected(a.displayName),
    );
  }

  Future<bool> _deactivate(ManagedAccount a) async {
    final ok = await DialogHelper.confirm(
      context,
      title: context.l10n.manDeactivateTitle(a.displayName),
      message: context.l10n.manDeactivateUserMsg,
      confirmText: context.l10n.manDeactivate,
    );
    if (!ok || !mounted) return false;
    return _run(
      a,
      () => ref.read(manageRepositoryProvider).setEmployeeActive(a.id, false),
      (u) => context.l10n.manDeactivated(a.displayName),
    );
  }

  Future<bool> _reactivate(ManagedAccount a) => _run(
    a,
    () => ref.read(manageRepositoryProvider).setEmployeeActive(a.id, true),
    (u) => u.status == AccountStatus.pending
        ? context.l10n.manReactivatedPending(a.displayName)
        : context.l10n.manReactivated(a.displayName),
  );

  Future<void> _create() async {
    final created = await context.push<bool>(AppRoutes.createEmployee);
    if (created == true && mounted) {
      _list.refresh(); // the new employee appears in its tab
      _loadHeader(); // and the counts update
    }
  }

  late final _actions = AccountActions(
    approve: _approve,
    reject: _reject,
    deactivate: _deactivate,
    reactivate: _reactivate,
  );

  // ---------- build ----------

  Widget _adminFilterPill() {
    final teams = _overview?.teams ?? const <AdminTeam>[];
    if (!_isSuper || teams.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.lg,
        AppSizes.sm,
        AppSizes.lg,
        0,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: PopupMenuButton<String?>(
          tooltip: context.l10n.manFilterByAdmin,
          onSelected: (id) {
            final name = id == null
                ? null
                : teams.firstWhere((t) => t.adminId == id).userName;
            _setAdmin(id, name);
          },
          itemBuilder: (_) => [
            PopupMenuItem<String?>(
              value: null,
              child: Text(context.l10n.anAllAdmins),
            ),
            for (final t in teams)
              PopupMenuItem<String?>(value: t.adminId, child: Text(t.userName)),
          ],
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: AppSizes.md),
            decoration: ShapeDecoration(
              color: AppColors.darkSurface,
              shape: const StadiumBorder(
                side: BorderSide(color: AppColors.darkBorder),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.admin_panel_settings_outlined,
                  size: 16,
                  color: AppColors.darkOnSurfaceMuted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _adminFilterName ?? context.l10n.anAllAdmins,
                    style: text.labelLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(accountsListProvider(AccountKind.employees));
    if (!ref.watch(sessionProvider).hasRole(UserRole.admin)) {
      return Scaffold(
        appBar: AppBar(title: Text(context.l10n.menuManageUsers)),
        body: Center(
          child: Text(context.l10n.anNoAccess, textAlign: TextAlign.center),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: AppIconButton(
          icon: Icons.arrow_back_ios,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(context.l10n.menuManageUsers),
        actions: [
          ExportMenuButton(
            types: const [
              ExportType.employeePerformance,
              ExportType.customerList,
            ],
            preset: () => ExportPreset(
              adminId: _adminFilter,
              adminName: _adminFilterName,
            ),
          ),
          IconButton(
            tooltip: context.l10n.empAddEmployee,
            icon: const Icon(Icons.person_add_alt_1_outlined),
            onPressed: _create,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.lg,
                AppSizes.sm,
                AppSizes.lg,
                AppSizes.sm,
              ),
              child: StatusTabs(
                value: _list.status,
                pendingBadge: _pending,
                onChanged: _list.setStatus,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSizes.lg),
              child: ManageSearch(
                hint: context.l10n.manSearchHint,
                onChanged: _list.setSearch,
              ),
            ),
            _adminFilterPill(),
            Expanded(
              child: ManageListView(
                kind: AccountKind.employees,
                header: _header(),
                onRefresh: _refresh,
                emptyMessage: (s) => switch (s) {
                  'pending' => context.l10n.manNoEmployeesPending,
                  'active' => context.l10n.manNoActiveEmployees,
                  _ => context.l10n.manNoInactiveEmployees,
                },
                itemBuilder: (context, a) => PendingSwipe(
                  a: a,
                  busy: _busyId == a.id,
                  onApprove: () => _approveAfterConfirm(a),
                  onReject: () => _reject(a),
                  child: AccountCard(
                    a: a,
                    isAdminAccount: false,
                    showAdminName: _isSuper,
                    busy: _busyId == a.id,
                    onOpen: () => showAccountSheet(
                      context,
                      account: a,
                      isAdminAccount: false,
                      showAdminName: _isSuper,
                      actions: _actions,
                    ),
                    onApprove: () => _approve(a),
                    onReject: () => _reject(a),
                    onDeactivate: () => _deactivate(a),
                    onReactivate: () => _reactivate(a),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
