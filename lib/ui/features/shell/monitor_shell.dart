import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../../data/repositories/monitor_repository.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';
import '../dashboard/dashboard_screen.dart';
import '../distributors/distributor_details_screen.dart';
import '../distributors/distributors_screen.dart';
import '../errors/error_center_screen.dart';
import '../errors/error_details_screen.dart';
import '../load_delivery/load_delivery_screen.dart';
import '../orders/orders_screen.dart';
import '../reports/daily_digest_sheet.dart';
import '../salesmen/salesman_details_screen.dart';
import '../salesmen/salesmen_screen.dart';
import '../stock/stock_screen.dart';
import '../sync_activity/sync_activity_screen.dart';

class MonitorShell extends StatefulWidget {
  const MonitorShell({super.key, required this.repository});

  final MonitorRepository repository;

  @override
  State<MonitorShell> createState() => _MonitorShellState();
}

class _MonitorShellState extends State<MonitorShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.repository,
      builder: (context, _) {
        final snap = widget.repository.snapshot;
        if (snap == null) {
          final err = widget.repository.lastErrorMessage;
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (err == null) ...[
                      const CircularProgressIndicator(),
                      const SizedBox(height: 14),
                      const Text(
                        'Loading Total Solution telemetry...',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ] else ...[
                      const Icon(
                        Icons.cloud_off_rounded,
                        size: 44,
                        color: AppColors.red,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Unable to load backend telemetry',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        err,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          OutlinedButton(
                            onPressed: widget.repository.logout,
                            child: const Text('Back to Login'),
                          ),
                          FilledButton.icon(
                            onPressed: () =>
                                widget.repository.refreshAll(forceRefresh: true),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            final mobileTabIndex = _selectedIndex > 4 ? 4 : _selectedIndex;
            final currentTab = wide ? _selectedIndex : mobileTabIndex;
            final subtitle = _subtitleForTab(currentTab, snap);

            return Scaffold(
              backgroundColor: AppColors.background,
              body: Column(
                children: [
                  WavyBrandHeader(
                    subtitle: subtitle,
                    isRefreshing: widget.repository.isRefreshing,
                    isFromCache: widget.repository.isFromCache,
                    openErrorCount: snap.openErrorCount,
                    onRefresh: () =>
                        widget.repository.refreshAll(forceRefresh: true),
                    onOpenErrors: () => _openErrorCenter(context, snap),
                    onOpenProfile: () => _showSessionDialog(context, snap),
                  ),
                  if (widget.repository.isRefreshing &&
                      widget.repository.isFromCache)
                    const LinearProgressIndicator(minHeight: 2),
                  Expanded(
                    child: Row(
                      children: [
                        if (wide) _buildNavigationRail(snap),
                        if (wide) const VerticalDivider(width: 1),
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1200),
                              child: IndexedStack(
                                index: currentTab,
                                children: _buildTabViews(context, snap, wide),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: wide ? null : _buildMobileBottomBar(snap),
            );
          },
        );
      },
    );
  }

  String _subtitleForTab(int tab, MonitorSnapshot snap) {
    if (snap.isDemoMode) return 'Demo Mode • Sample ERP Telemetry';
    switch (tab) {
      case 0:
        return 'ERP Monitoring Console';
      case 1:
        return 'Distributors • Salesmen • Orders';
      case 2:
        return 'ERP Monitoring Console';
      case 3:
        return 'Orders';
      default:
        return 'Operations & Diagnostics';
    }
  }

  List<Widget> _buildTabViews(
    BuildContext context,
    MonitorSnapshot snap,
    bool wide,
  ) {
    final views = <Widget>[
      DashboardScreen(
        snapshot: snap,
        isRefreshing: widget.repository.isRefreshing,
        onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
        onNavigateTab: (tab) => setState(() => _selectedIndex = tab),
        onOpenStock: () => _openStock(context, snap),
        onOpenSyncActivity: () => _openSyncActivity(context, snap),
        onOpenErrorCenter: () => _openErrorCenter(context, snap),
        onOpenErrorDetail: (err) => _openErrorDetail(context, err),
        onOpenDistributor: (dist) =>
            _openDistributorDetail(context, dist, snap),
        onOpenLoadDelivery: () => _openLoadDelivery(context, snap),
      ),
      DistributorsScreen(
        snapshot: snap,
        onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
        onOpenDistributor: (dist) =>
            _openDistributorDetail(context, dist, snap),
        onOpenStockForDistributor: (distId) =>
            _openStock(context, snap, distributorId: distId),
      ),
      SalesmenScreen(
        snapshot: snap,
        onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
        onOpenSalesman: (sm) => _openSalesmanDetail(context, sm, snap),
      ),
      OrdersScreen(
        snapshot: snap,
        onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
        onProbeDownload: widget.repository.probeOrderDownload,
        onLoadMoreBackendOrders: widget.repository.loadMoreOrdersForDistributor,
      ),
    ];

    if (wide) {
      views.addAll([
        StockScreen(
          snapshot: snap,
          onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
          onRefreshDistributor: widget.repository.refreshDistributorProducts,
          embedded: true,
        ),
        LoadDeliveryScreen(
          snapshot: snap,
          repository: widget.repository,
          onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
          embedded: true,
        ),
        SyncActivityScreen(
          snapshot: snap,
          onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
          onOpenError: (err) => _openErrorDetail(context, err),
          embedded: true,
        ),
        ErrorCenterScreen(
          snapshot: snap,
          onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
          onOpenError: (err) => _openErrorDetail(context, err),
          embedded: true,
        ),
      ]);
    } else {
      views.add(
        _MoreHubView(
          snapshot: snap,
          onOpenStock: () => _openStock(context, snap),
          onOpenLoadDelivery: () => _openLoadDelivery(context, snap),
          onOpenSyncActivity: () => _openSyncActivity(context, snap),
          onOpenErrorCenter: () => _openErrorCenter(context, snap),
          onLinkDistributor: () => _showLinkDistributorDialog(context),
          onLogout: widget.repository.logout,
        ),
      );
    }
    return views;
  }

  Widget _buildNavigationRail(MonitorSnapshot snap) {
    return NavigationRail(
      selectedIndex: _selectedIndex,
      onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
      labelType: NavigationRailLabelType.all,
      backgroundColor: Colors.white,
      destinations: [
        const NavigationRailDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard_rounded),
          label: Text('Dashboard'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.storefront_outlined),
          selectedIcon: Icon(Icons.storefront_rounded),
          label: Text('Distributors'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.groups_outlined),
          selectedIcon: Icon(Icons.groups_rounded),
          label: Text('Salesmen'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.receipt_long_outlined),
          selectedIcon: Icon(Icons.receipt_long_rounded),
          label: Text('Orders'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.warehouse_outlined),
          selectedIcon: Icon(Icons.warehouse_rounded),
          label: Text('Stock'),
        ),
        NavigationRailDestination(
          icon: Badge(
            isLabelVisible: snap.unassignedLoadsCount > 0,
            label: Text('${snap.unassignedLoadsCount}'),
            backgroundColor: AppColors.amber,
            child: const Icon(Icons.local_shipping_outlined),
          ),
          selectedIcon: const Icon(Icons.local_shipping_rounded),
          label: const Text('Loads'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.sync_outlined),
          selectedIcon: Icon(Icons.sync_rounded),
          label: Text('Sync'),
        ),
        NavigationRailDestination(
          icon: Badge(
            isLabelVisible: snap.openErrorCount > 0,
            label: Text('${snap.openErrorCount}'),
            backgroundColor: AppColors.red,
            child: const Icon(Icons.warning_amber_outlined),
          ),
          selectedIcon: const Icon(Icons.warning_amber_rounded),
          label: const Text('Errors'),
        ),
      ],
    );
  }

  Widget _buildMobileBottomBar(MonitorSnapshot snap) {
    final mobileIndex = _selectedIndex > 4 ? 4 : _selectedIndex;
    return NavigationBar(
      selectedIndex: mobileIndex,
      onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
      backgroundColor: Colors.white,
      indicatorColor: AppColors.blueTint,
      destinations: [
        const NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded, color: AppColors.primary),
          label: 'Dashboard',
        ),
        const NavigationDestination(
          icon: Icon(Icons.storefront_outlined),
          selectedIcon:
              Icon(Icons.storefront_rounded, color: AppColors.primary),
          label: 'Distributors',
        ),
        const NavigationDestination(
          icon: Icon(Icons.groups_outlined),
          selectedIcon: Icon(Icons.groups_rounded, color: AppColors.primary),
          label: 'Salesmen',
        ),
        const NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          selectedIcon:
              Icon(Icons.receipt_long_rounded, color: AppColors.primary),
          label: 'Orders',
        ),
        NavigationDestination(
          icon: Badge(
            isLabelVisible: snap.openErrorCount > 0,
            label: Text('${snap.openErrorCount}'),
            backgroundColor: AppColors.red,
            child: const Icon(Icons.grid_view_rounded),
          ),
          selectedIcon:
              const Icon(Icons.grid_view_rounded, color: AppColors.primary),
          label: 'More',
        ),
      ],
    );
  }

  void _openDistributorDetail(
    BuildContext context,
    DistributorRecord dist,
    MonitorSnapshot snap,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: widget.repository,
          builder: (ctx, _) {
            final latestSnap = widget.repository.snapshot ?? snap;
            final latestDist = latestSnap.distributors
                    .where((d) => d.distributorId == dist.distributorId)
                    .firstOrNull ??
                dist;
            return DistributorDetailsScreen(
              distributor: latestDist,
              snapshot: latestSnap,
              onOpenSalesman: (sm) => _openSalesmanDetail(ctx, sm, latestSnap),
              onOpenStock: () => _openStock(
                ctx,
                latestSnap,
                distributorId: latestDist.distributorId,
              ),
              onOpenSyncActivity: () => _openSyncActivity(
                ctx,
                latestSnap,
                distributorId: latestDist.distributorId,
              ),
              onOpenError: (err) => _openErrorDetail(ctx, err),
              onProbeDownload: widget.repository.probeOrderDownload,
              onOpenLoadDelivery: () => _openLoadDelivery(
                ctx,
                latestSnap,
                distributorId: latestDist.distributorId,
              ),
              onRunUploadAudit: () async {
                await widget.repository
                    .runDistributorUploadAudit(latestDist.distributorId);
              },
            );
          },
        ),
      ),
    );
  }

  void _openSalesmanDetail(
    BuildContext context,
    SalesmanRecord sm,
    MonitorSnapshot snap,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: widget.repository,
          builder: (ctx, _) {
            final latestSnap = widget.repository.snapshot ?? snap;
            return SalesmanDetailsScreen(
              salesman: sm,
              snapshot: latestSnap,
              repository: widget.repository,
            );
          },
        ),
      ),
    );
  }

  void _openStock(
    BuildContext context,
    MonitorSnapshot snap, {
    String? distributorId,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: widget.repository,
          builder: (ctx, _) => StockScreen(
            snapshot: widget.repository.snapshot ?? snap,
            onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
            onRefreshDistributor: widget.repository.refreshDistributorProducts,
            initialDistributorId: distributorId,
          ),
        ),
      ),
    );
  }

  void _openLoadDelivery(
    BuildContext context,
    MonitorSnapshot snap, {
    String? distributorId,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: widget.repository,
          builder: (ctx, _) => LoadDeliveryScreen(
            snapshot: widget.repository.snapshot ?? snap,
            repository: widget.repository,
            onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
            initialDistributorId: distributorId,
          ),
        ),
      ),
    );
  }

  void _openSyncActivity(
    BuildContext context,
    MonitorSnapshot snap, {
    String? distributorId,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: widget.repository,
          builder: (ctx, _) => SyncActivityScreen(
            snapshot: widget.repository.snapshot ?? snap,
            onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
            onOpenError: (err) => _openErrorDetail(ctx, err),
            initialDistributorId: distributorId,
          ),
        ),
      ),
    );
  }

  void _openErrorCenter(BuildContext context, MonitorSnapshot snap) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: widget.repository,
          builder: (ctx, _) => ErrorCenterScreen(
            snapshot: widget.repository.snapshot ?? snap,
            onRefresh: () => widget.repository.refreshAll(forceRefresh: true),
            onOpenError: (err) => _openErrorDetail(ctx, err),
          ),
        ),
      ),
    );
  }

  void _openErrorDetail(BuildContext context, MonitorErrorRecord error) {
    final snap = widget.repository.snapshot;
    final distPhone = snap?.distributors
        .where((d) => d.distributorId == error.distributorId)
        .map((d) => d.phone)
        .firstOrNull;
    final smPhone = (error.salesmanCode != null && error.salesmanCode!.isNotEmpty)
        ? snap?.salesmen
            .where((s) =>
                s.distributorId == error.distributorId &&
                s.salesmanCode == error.salesmanCode)
            .map((s) => s.phone)
            .firstOrNull
        : null;

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ErrorDetailsScreen(
          error: error,
          distributorPhone: distPhone,
          salesmanPhone: smPhone,
          onToggleResolved: () =>
              widget.repository.toggleErrorResolved(error.id),
          onRerunChecks: () =>
              widget.repository.refreshAll(forceRefresh: true),
        ),
      ),
    );
  }

  void _showSessionDialog(BuildContext context, MonitorSnapshot snap) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Session & Cache Status',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Server: ${snap.serverUrl}'),
            const SizedBox(height: 6),
            if (snap.healthLatencyMs != null)
              Text('Health Latency: ${snap.healthLatencyMs} ms'),
            const SizedBox(height: 6),
            Text(
              'In-Memory Cache Entries: ${widget.repository.cacheEntriesCount}',
            ),
            const SizedBox(height: 6),
            Text('Last Sync: ${Formatters.dateTime(snap.fetchedAt)}'),
            const SizedBox(height: 6),
            Text(
              'Linked Distributor Tokens: ${snap.authenticatedDistributorTokens.length}',
            ),
          ],
        ),
        actions: [
          if (!snap.isDemoMode)
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _showLinkDistributorDialog(context);
              },
              child: const Text('Link Distributor'),
            ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              widget.repository.logout();
            },
            child: const Text(
              'Sign Out',
              style: TextStyle(color: AppColors.red),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showLinkDistributorDialog(BuildContext context) {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text(
          'Link Distributor Session',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Sign in as a distributor to fetch full protected order history and test Excel downloads for that tenant.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: emailCtrl,
              decoration: const InputDecoration(
                labelText: 'Distributor Email or Mobile',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final res = await widget.repository.linkDistributorSession(
                emailOrPhone: emailCtrl.text,
                password: passCtrl.text,
              );
              if (!dialogCtx.mounted) return;
              Navigator.pop(dialogCtx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    res.success
                        ? 'Distributor session linked!'
                        : (res.error ?? 'Failed to link'),
                  ),
                  backgroundColor:
                      res.success ? AppColors.green : AppColors.red,
                ),
              );
            },
            child: const Text('Link'),
          ),
        ],
      ),
    );
  }
}

class _MoreHubView extends StatelessWidget {
  const _MoreHubView({
    required this.snapshot,
    required this.onOpenStock,
    required this.onOpenLoadDelivery,
    required this.onOpenSyncActivity,
    required this.onOpenErrorCenter,
    required this.onLinkDistributor,
    required this.onLogout,
  });

  final MonitorSnapshot snapshot;
  final VoidCallback onOpenStock;
  final VoidCallback onOpenLoadDelivery;
  final VoidCallback onOpenSyncActivity;
  final VoidCallback onOpenErrorCenter;
  final VoidCallback onLinkDistributor;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        const Text(
          'Operations & Diagnostics',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        const Text(
          'Stock inventory, desktop sync activity & error traceability',
          style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 14),
        _HubTile(
          icon: Icons.chat_rounded,
          color: AppColors.green,
          tint: AppColors.greenTint,
          title: 'Daily WhatsApp Digest',
          subtitle:
              'Preview, copy & send today\'s distributor orders, pending downloads & alerts on WhatsApp.',
          onTap: () => showDailyDigestSheet(context, snapshot),
        ),
        const SizedBox(height: 10),
        _HubTile(
          icon: Icons.warehouse_rounded,
          color: AppColors.cyan,
          tint: AppColors.cyanTint,
          title: 'Distributor Stock Monitor',
          subtitle:
              'Track SKU stock quantities, out-of-stock alerts & last desktop stock sync across every distributor.',
          onTap: onOpenStock,
        ),
        const SizedBox(height: 10),
        _HubTile(
          icon: Icons.local_shipping_rounded,
          color: AppColors.teal,
          tint: AppColors.cyanTint,
          title: 'Load Delivery Monitor',
          subtitle:
              '${snapshot.loadDeliveryUsersCount} distributor(s) using • Track dispatch loads, assign salesmen & reconcile bills.',
          badge: snapshot.unassignedLoadsCount > 0
              ? '${snapshot.unassignedLoadsCount}'
              : null,
          onTap: onOpenLoadDelivery,
        ),
        const SizedBox(height: 10),
        _HubTile(
          icon: Icons.sync_rounded,
          color: AppColors.primary,
          tint: AppColors.blueTint,
          title: 'Sync & Activity Tracker',
          subtitle:
              'Monitor when each distributor pushed stock, imported parties, or downloaded orders.',
          onTap: onOpenSyncActivity,
        ),
        const SizedBox(height: 10),
        _HubTile(
          icon: Icons.warning_amber_rounded,
          color: AppColors.red,
          tint: AppColors.redTint,
          title: 'Error Center & Traceability',
          subtitle:
              '${snapshot.openErrorCount} active alert(s) • Trace order download errors, 409 SKU sync conflicts & missing SSMcodes.',
          badge: snapshot.openErrorCount > 0
              ? '${snapshot.openErrorCount}'
              : null,
          onTap: onOpenErrorCenter,
        ),
        if (!snapshot.isDemoMode) ...[
          const SizedBox(height: 10),
          _HubTile(
            icon: Icons.vpn_key_outlined,
            color: AppColors.purple,
            tint: AppColors.purpleTint,
            title: 'Link Distributor Session',
            subtitle:
                'Authenticate a distributor token for full order history & Excel download probes.',
            onTap: onLinkDistributor,
          ),
        ],
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: onLogout,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.red,
            side: const BorderSide(color: AppColors.red),
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
          icon: const Icon(Icons.logout_rounded),
          label: const Text(
            'Sign Out',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.color,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final Color color;
  final Color tint;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    if (badge != null)
                      StatusPill(
                        label: badge!,
                        color: Colors.white,
                        backgroundColor: AppColors.red,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}
