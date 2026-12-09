import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../../data/services/support_actions.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';
import '../reports/daily_digest_sheet.dart';

class DistributorDetailsScreen extends StatefulWidget {
  const DistributorDetailsScreen({
    super.key,
    required this.distributor,
    required this.snapshot,
    required this.onOpenSalesman,
    required this.onOpenStock,
    required this.onOpenSyncActivity,
    required this.onOpenError,
    required this.onProbeDownload,
    this.onOpenLoadDelivery,
    this.onRunUploadAudit,
  });

  final DistributorRecord distributor;
  final MonitorSnapshot snapshot;
  final ValueChanged<SalesmanRecord> onOpenSalesman;
  final VoidCallback onOpenStock;
  final VoidCallback onOpenSyncActivity;
  final ValueChanged<MonitorErrorRecord> onOpenError;
  final Future<({bool ok, int statusCode, int? byteCount, String message})>
      Function(String distributorId) onProbeDownload;
  final VoidCallback? onOpenLoadDelivery;
  final Future<void> Function()? onRunUploadAudit;

  @override
  State<DistributorDetailsScreen> createState() =>
      _DistributorDetailsScreenState();
}

class _DistributorDetailsScreenState extends State<DistributorDetailsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _probingDownload = false;
  bool _auditingUploads = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.distributor;
    final salesmen = widget.snapshot.salesmen
        .where((s) => s.distributorId == d.distributorId)
        .toList();
    final orders = widget.snapshot.orders
        .where((o) => o.distributorId == d.distributorId)
        .toList();
    final products = widget.snapshot.products
        .where((p) => p.distributorId == d.distributorId)
        .toList();
    final errors = widget.snapshot.errors
        .where((e) => e.distributorId == d.distributorId)
        .toList();
    final syncSummary = widget.snapshot.syncSummaries
        .where((s) => s.distributorId == d.distributorId)
        .firstOrNull;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          SubScreenHeaderBar(
            title: 'Distributor Details',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Share Daily Digest',
                  onPressed: () => showDailyDigestSheet(
                    context,
                    widget.snapshot,
                    initialDistributorId: d.distributorId,
                  ),
                  icon: const Icon(
                    Icons.chat_outlined,
                    color: AppColors.green,
                  ),
                ),
                IconButton(
                  tooltip: 'View Stock',
                  onPressed: widget.onOpenStock,
                  icon: const Icon(Icons.warehouse_outlined),
                ),
              ],
            ),
          ),
          // Header Card (directly inspired by Mockup Image 2)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.blueTint,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.storefront_rounded,
                          color: AppColors.primary,
                          size: 26,
                        ),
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
                                    d.name,
                                    style: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                StatusPill(
                                  label: d.isActive ? 'Active' : 'Inactive',
                                  color: d.isActive
                                      ? AppColors.green
                                      : AppColors.textMuted,
                                  backgroundColor: d.isActive
                                      ? AppColors.greenTint
                                      : AppColors.background,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            CopyableCodeChip(
                              code: d.distributorId,
                              compact: true,
                              backgroundColor: AppColors.blueTint,
                              foregroundColor: AppColors.primaryDark,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      if (d.city.isNotEmpty)
                        _MetaIconText(Icons.location_on_outlined, d.city),
                      if (d.phone.isNotEmpty)
                        _MetaIconText(Icons.phone_outlined, d.phone),
                      _MetaIconText(
                        Icons.groups_outlined,
                        '${d.salesmenCount} Salesmen',
                      ),
                      _MetaIconText(
                        Icons.people_outline,
                        '${Formatters.compactInt(d.customersCount)} Customers',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SupportContactButtons(
                    phone: d.phone,
                    whatsappMessage: DailyDigestBuilder.buildDistributorDigest(
                      widget.snapshot,
                      d,
                    ),
                    contactName: d.name,
                    compact: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
              tabs: [
                const Tab(text: 'Overview'),
                Tab(text: 'Salesmen (${salesmen.length})'),
                Tab(text: 'Orders (${d.totalOrders})'),
                Tab(text: 'Stock & Sync (${products.length})'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _OverviewTab(
                  distributor: d,
                  salesmen: salesmen,
                  errors: errors,
                  syncSummary: syncSummary,
                  loadAdoption: widget.snapshot.loadAdoptionSummaries
                      .where((a) => a.distributorId == d.distributorId)
                      .firstOrNull,
                  onOpenSalesman: widget.onOpenSalesman,
                  onViewAllSalesmen: () => _tabController.animateTo(1),
                  onOpenSyncActivity: widget.onOpenSyncActivity,
                  onOpenError: widget.onOpenError,
                  onOpenStock: widget.onOpenStock,
                  onOpenLoadDelivery: widget.onOpenLoadDelivery,
                ),
                _SalesmenTab(
                  salesmen: salesmen,
                  onOpenSalesman: widget.onOpenSalesman,
                ),
                _OrdersTab(
                  distributor: d,
                  orders: orders,
                  probingDownload: _probingDownload,
                  onProbeDownload: () async {
                    setState(() => _probingDownload = true);
                    final res = await widget.onProbeDownload(d.distributorId);
                    if (!context.mounted) return;
                    setState(() => _probingDownload = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(res.message),
                        backgroundColor:
                            res.ok ? AppColors.green : AppColors.red,
                      ),
                    );
                  },
                ),
                _StockSyncTab(
                  distributor: d,
                  products: products,
                  errors: errors,
                  syncSummary: syncSummary,
                  auditingUploads: _auditingUploads,
                  onRunUploadAudit: widget.onRunUploadAudit == null
                      ? null
                      : () async {
                          setState(() => _auditingUploads = true);
                          try {
                            await widget.onRunUploadAudit!();
                          } finally {
                            if (mounted) {
                              setState(() => _auditingUploads = false);
                            }
                          }
                        },
                  onOpenError: widget.onOpenError,
                  onOpenFullStock: widget.onOpenStock,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaIconText extends StatelessWidget {
  const _MetaIconText(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.distributor,
    required this.salesmen,
    required this.errors,
    required this.syncSummary,
    this.loadAdoption,
    required this.onOpenSalesman,
    required this.onViewAllSalesmen,
    required this.onOpenSyncActivity,
    required this.onOpenError,
    required this.onOpenStock,
    this.onOpenLoadDelivery,
  });

  final DistributorRecord distributor;
  final List<SalesmanRecord> salesmen;
  final List<MonitorErrorRecord> errors;
  final SyncDistributorSummary? syncSummary;
  final LoadDeliveryAdoptionSummary? loadAdoption;
  final ValueChanged<SalesmanRecord> onOpenSalesman;
  final VoidCallback onViewAllSalesmen;
  final VoidCallback onOpenSyncActivity;
  final ValueChanged<MonitorErrorRecord> onOpenError;
  final VoidCallback onOpenStock;
  final VoidCallback? onOpenLoadDelivery;

  @override
  Widget build(BuildContext context) {
    final openErrors = errors.where((e) => !e.isResolved).toList();
    final firstError = openErrors.firstOrNull;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      children: [
        // 2x2 Summary Card
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Distributor Summary',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.45,
                children: [
                  _CompactStatBox(
                    icon: Icons.shopping_cart_outlined,
                    iconColor: AppColors.primary,
                    label: 'Orders',
                    value: '${distributor.totalOrders}',
                    sub: '${distributor.todayOrders} today',
                  ),
                  _CompactStatBox(
                    icon: Icons.currency_rupee_rounded,
                    iconColor: AppColors.teal,
                    label: 'Order Value',
                    value: Formatters.currency(distributor.totalOrderValue),
                    sub:
                        'Paid: ${Formatters.currency(distributor.totalCollected)}',
                  ),
                  _CompactStatBox(
                    icon: Icons.cloud_download_outlined,
                    iconColor: AppColors.green,
                    label: 'Downloaded',
                    value:
                        '${distributor.downloadedOrders} / ${distributor.totalOrders}',
                    sub: '${distributor.pendingOrders} pending',
                  ),
                  _CompactStatBox(
                    icon: Icons.warning_amber_rounded,
                    iconColor:
                        openErrors.isNotEmpty ? AppColors.red : AppColors.green,
                    label: 'Errors / Alerts',
                    value: '${openErrors.length}',
                    sub: openErrors.isNotEmpty ? 'Tap below' : 'All clear',
                  ),
                ],
              ),
            ],
          ),
        ),
        if (loadAdoption != null) ...[
          const SizedBox(height: 12),
          SectionCard(
            onTap: onOpenLoadDelivery,
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: loadAdoption!.isUsingLoadDelivery
                        ? AppColors.cyanTint
                        : AppColors.background,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.local_shipping_outlined,
                    size: 20,
                    color: loadAdoption!.isUsingLoadDelivery
                        ? AppColors.teal
                        : AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Load Delivery Module',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          StatusPill(
                            label: loadAdoption!.isUsingLoadDelivery
                                ? 'Active'
                                : 'Not Used',
                            color: loadAdoption!.isUsingLoadDelivery
                                ? AppColors.green
                                : AppColors.textMuted,
                            backgroundColor: loadAdoption!.isUsingLoadDelivery
                                ? AppColors.greenTint
                                : AppColors.background,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        loadAdoption!.loadsCount > 0
                            ? '${loadAdoption!.loadsCount} loads • ${loadAdoption!.unassignedLoadsCount} unassigned • ${loadAdoption!.deliveredBillsCount}/${loadAdoption!.totalBillsCount} bills delivered'
                            : (loadAdoption!.loadPaymentsCount > 0
                                ? '${loadAdoption!.loadPaymentsCount} load-linked payment(s) (${Formatters.currency(loadAdoption!.loadPaymentTotal)})'
                                : 'No load delivery uploads or load payments recorded'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onOpenLoadDelivery != null) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted,
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),

        // Linked Salesmen with copyable SSMcode
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Linked Salesmen (${salesmen.length})',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onViewAllSalesmen,
                    child: const Text('View All →'),
                  ),
                ],
              ),
              if (salesmen.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'No salesmen registered under this distributor yet.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                ...salesmen.take(5).map((sm) {
                  return InkWell(
                    onTap: () => onOpenSalesman(sm),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: AppColors.blueTint,
                            child: Text(
                              sm.name.isNotEmpty
                                  ? sm.name[0].toUpperCase()
                                  : 'S',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CopyableCodeChip(
                                      code: sm.salesmanCode,
                                      compact: true,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        sm.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${sm.primaryUsage} • Last active: ${Formatters.relative(sm.lastActiveAt)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 66,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${(sm.usageScore * 100).round()}%',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: sm.usageScore > 0.7
                                        ? AppColors.green
                                        : AppColors.amber,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: sm.usageScore,
                                    minHeight: 5,
                                    backgroundColor: AppColors.background,
                                    color: sm.usageScore > 0.7
                                        ? AppColors.primary
                                        : AppColors.amber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Operational Traceability Card (exact 4-row traceability from Mockup 2)
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Operational Traceability',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              _TraceabilityRow(
                icon: Icons.layers_rounded,
                iconColor: AppColors.green,
                tint: AppColors.greenTint,
                title: 'Last Stock Update',
                subtitle: Formatters.dateTime(distributor.lastStockUpdate),
                status: distributor.lastStockUpdatedBy ?? 'Desktop Sync',
                statusOk: distributor.lastStockUpdate != null,
                onTap: onOpenStock,
              ),
              const Divider(height: 16),
              _TraceabilityRow(
                icon: Icons.cloud_download_rounded,
                iconColor: AppColors.primary,
                tint: AppColors.blueTint,
                title: 'Last Order Download',
                subtitle: Formatters.dateTime(distributor.lastOrderDownloadAt),
                status: '${distributor.downloadedOrders} downloaded',
                statusOk: distributor.downloadedOrders > 0,
                onTap: onOpenSyncActivity,
              ),
              const Divider(height: 16),
              _TraceabilityRow(
                icon: Icons.sync_rounded,
                iconColor: AppColors.cyan,
                tint: AppColors.cyanTint,
                title: 'Desktop Master Sync State',
                subtitle:
                    '${syncSummary?.totalProducts ?? distributor.productsCount} SKUs • ${distributor.customersCount} Parties',
                status: (syncSummary?.productSyncStateOk ?? true)
                    ? 'Healthy'
                    : 'Conflict',
                statusOk: syncSummary?.productSyncStateOk ?? true,
                onTap: onOpenSyncActivity,
              ),
              const Divider(height: 16),
              _TraceabilityRow(
                icon: Icons.warning_amber_rounded,
                iconColor:
                    firstError != null ? AppColors.red : AppColors.green,
                tint: firstError != null
                    ? AppColors.redTint
                    : AppColors.greenTint,
                title: 'Last Error',
                subtitle: firstError != null
                    ? firstError.title
                    : 'No open sync or order errors',
                status: firstError != null ? firstError.code : 'Resolved',
                statusOk: firstError == null,
                onTap: firstError != null
                    ? () => onOpenError(firstError)
                    : onOpenSyncActivity,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: onOpenSyncActivity,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.history_rounded),
          label: const Text(
            'View Full Activity Log',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _CompactStatBox extends StatelessWidget {
  const _CompactStatBox({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.sub,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TraceabilityRow extends StatelessWidget {
  const _TraceabilityRow({
    required this.icon,
    required this.iconColor,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.statusOk,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color tint;
  final String title;
  final String subtitle;
  final String status;
  final bool statusOk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          StatusPill(
            label: status,
            color: statusOk ? AppColors.green : AppColors.red,
            backgroundColor: statusOk ? AppColors.greenTint : AppColors.redTint,
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: AppColors.textMuted,
          ),
        ],
      ),
    );
  }
}

class _SalesmenTab extends StatelessWidget {
  const _SalesmenTab({
    required this.salesmen,
    required this.onOpenSalesman,
  });

  final List<SalesmanRecord> salesmen;
  final ValueChanged<SalesmanRecord> onOpenSalesman;

  @override
  Widget build(BuildContext context) {
    if (salesmen.isEmpty) {
      return const EmptyStateView(
        icon: Icons.groups_outlined,
        title: 'No Salesmen Found',
        subtitle: 'This distributor has no registered salesmen yet.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      itemCount: salesmen.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        final sm = salesmen[idx];
        return SectionCard(
          onTap: () => onOpenSalesman(sm),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CopyableCodeChip(code: sm.salesmanCode, compact: true),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            sm.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${sm.primaryUsage} • ${sm.ordersCount} orders (${Formatters.currency(sm.totalOrderValue)})',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
            ],
          ),
        );
      },
    );
  }
}

class _OrdersTab extends StatelessWidget {
  const _OrdersTab({
    required this.distributor,
    required this.orders,
    required this.probingDownload,
    required this.onProbeDownload,
  });

  final DistributorRecord distributor;
  final List<OrderRecord> orders;
  final bool probingDownload;
  final VoidCallback onProbeDownload;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        SectionCard(
          child: Row(
            children: [
              const Icon(Icons.file_download_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Desktop Excel Download Probe',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    Text(
                      'Tests GET /api/orders/download and checks SSMcode mapping.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: probingDownload ? null : onProbeDownload,
                child: Text(probingDownload ? 'Checking...' : 'Test Export'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (orders.isEmpty)
          const EmptyStateView(
            icon: Icons.receipt_long_outlined,
            title: 'No Recent Orders Loaded',
            subtitle:
                'Sign in as this distributor to load full order history beyond the latest 10 orders.',
          )
        else
          ...orders.map((o) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              o.orderNumber,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          StatusPill(
                            label: o.status.toUpperCase(),
                            color: o.isDownloaded
                                ? AppColors.green
                                : AppColors.amber,
                            backgroundColor: o.isDownloaded
                                ? AppColors.greenTint
                                : AppColors.amberTint,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${o.customerName} (${o.customerId}) • ${Formatters.currency(o.grandTotal)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          CopyableCodeChip(
                            code: o.salesmanCode,
                            prefix: 'SSM:',
                            compact: true,
                            backgroundColor: o.salesmanCode.isEmpty
                                ? AppColors.redTint
                                : AppColors.blueTint,
                            foregroundColor: o.salesmanCode.isEmpty
                                ? AppColors.red
                                : AppColors.primaryDark,
                          ),
                          const Spacer(),
                          Text(
                            Formatters.relative(o.createdAt),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )),
      ],
    );
  }
}

class _StockSyncTab extends StatelessWidget {
  const _StockSyncTab({
    required this.distributor,
    required this.products,
    required this.errors,
    required this.syncSummary,
    required this.auditingUploads,
    required this.onRunUploadAudit,
    required this.onOpenError,
    required this.onOpenFullStock,
  });

  final DistributorRecord distributor;
  final List<ProductStockRecord> products;
  final List<MonitorErrorRecord> errors;
  final SyncDistributorSummary? syncSummary;
  final bool auditingUploads;
  final Future<void> Function()? onRunUploadAudit;
  final ValueChanged<MonitorErrorRecord> onOpenError;
  final VoidCallback onOpenFullStock;

  @override
  Widget build(BuildContext context) {
    final uploadErrors = errors.where((e) {
      final type = e.technicalContext['uploadType']?.toString();
      return type == 'product' ||
          type == 'stock' ||
          type == 'party' ||
          e.category == ErrorCategory.desktopSync ||
          e.category == ErrorCategory.stockIntegrity;
    }).toList();

    final prodCount = syncSummary?.productUploadIssueCount ?? 0;
    final stockCount = syncSummary?.stockUploadIssueCount ?? 0;
    final partyCount = syncSummary?.partyUploadIssueCount ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Upload Errors (Product • Stock • Party)',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (onRunUploadAudit != null)
                    OutlinedButton.icon(
                      onPressed: auditingUploads ? null : onRunUploadAudit,
                      icon: auditingUploads
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.fact_check_outlined, size: 16),
                      label: Text(
                        auditingUploads ? 'Auditing...' : 'Live Audit',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _UploadStatusBadge(label: 'Product Upload', count: prodCount),
                  _UploadStatusBadge(label: 'Stock Upload', count: stockCount),
                  _UploadStatusBadge(label: 'Party Upload', count: partyCount),
                ],
              ),
              if (uploadErrors.isEmpty) ...[
                const SizedBox(height: 10),
                const Text(
                  'No Product, Stock, or Party upload issues detected for this distributor.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.green,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (uploadErrors.isNotEmpty) ...[
          const SizedBox(height: 8),
          ...uploadErrors.map(
            (err) {
              final isCrit = err.severity == ErrorSeverity.critical;
              final color = isCrit
                  ? AppColors.red
                  : (err.severity == ErrorSeverity.warning
                      ? AppColors.amber
                      : AppColors.primary);
              final tint = isCrit
                  ? AppColors.redTint
                  : (err.severity == ErrorSeverity.warning
                      ? AppColors.amberTint
                      : AppColors.blueTint);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SectionCard(
                  onTap: () => onOpenError(err),
                  borderColor: color.withValues(alpha: 0.28),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StatusPill(
                            label: err.code,
                            color: color,
                            backgroundColor: tint,
                          ),
                          const Spacer(),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        err.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        err.summary,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Why: ${err.rootCause}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
        const SizedBox(height: 6),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Inventory & Desktop Sync Summary',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: onOpenFullStock,
                    icon: const Icon(Icons.warehouse_outlined, size: 16),
                    label: const Text('Open Stock'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Active SKUs: ${products.length} • Low Stock: ${distributor.lowStockCount} • Out of Stock: ${distributor.outOfStockCount}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Last Desktop Stock Push: ${Formatters.dateTime(distributor.lastStockUpdate)} (${syncSummary?.productsUpdatedInLatestBatch ?? 0} SKUs)',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ...products.take(15).map((p) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SectionCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.productName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'SKU: ${p.sku} • ${p.companyName.isEmpty ? p.sysCompCode : p.companyName}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(
                      label: 'Qty ${p.stock}',
                      color: p.isOutOfStock
                          ? AppColors.red
                          : (p.isLowStock ? AppColors.amber : AppColors.green),
                      backgroundColor: p.isOutOfStock
                          ? AppColors.redTint
                          : (p.isLowStock
                              ? AppColors.amberTint
                              : AppColors.greenTint),
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }
}

class _UploadStatusBadge extends StatelessWidget {
  const _UploadStatusBadge({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final ok = count == 0;
    return StatusPill(
      label: ok ? '$label: OK' : '$label: $count',
      color: ok ? AppColors.green : AppColors.red,
      backgroundColor: ok ? AppColors.greenTint : AppColors.redTint,
      icon: ok ? Icons.check_circle_outline : Icons.error_outline,
    );
  }
}
