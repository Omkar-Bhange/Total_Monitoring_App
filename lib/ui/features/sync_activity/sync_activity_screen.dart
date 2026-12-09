import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

class SyncActivityScreen extends StatefulWidget {
  const SyncActivityScreen({
    super.key,
    required this.snapshot,
    required this.onRefresh,
    required this.onOpenError,
    this.initialDistributorId,
    this.embedded = false,
  });

  final MonitorSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final ValueChanged<MonitorErrorRecord> onOpenError;
  final String? initialDistributorId;
  final bool embedded;

  @override
  State<SyncActivityScreen> createState() => _SyncActivityScreenState();
}

class _SyncActivityScreenState extends State<SyncActivityScreen> {
  static const int _pageSize = 20;

  late String _distributorFilter;
  ActivityKind? _kindFilter;
  int _tabIndex = 0; // 0 = Sync Status, 1 = Activity Timeline
  bool _activeAccountsOnly = true;
  int _visibleLimit = _pageSize;

  @override
  void initState() {
    super.initState();
    _distributorFilter = widget.initialDistributorId ?? 'ALL';
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.snapshot;
    final activeDistIds = snap.distributors
        .where((d) => d.isActivelyUsing)
        .map((d) => d.distributorId)
        .toSet();

    final summaries = snap.syncSummaries.where((s) {
      if (_distributorFilter != 'ALL' && s.distributorId != _distributorFilter) {
        return false;
      }
      if (_distributorFilter == 'ALL' &&
          _activeAccountsOnly &&
          !activeDistIds.contains(s.distributorId)) {
        return false;
      }
      return true;
    }).toList();

    final activities = snap.activities.where((a) {
      if (_distributorFilter != 'ALL' && a.distributorId != _distributorFilter) {
        return false;
      }
      if (_distributorFilter == 'ALL' &&
          _activeAccountsOnly &&
          !activeDistIds.contains(a.distributorId)) {
        return false;
      }
      if (_kindFilter != null && a.kind != _kindFilter) {
        return false;
      }
      return true;
    }).toList();

    final syncReadyCount = summaries
        .where((s) => s.productSyncStateOk && s.customerSyncStateOk)
        .length;
    final syncBlockedCount = summaries.length - syncReadyCount;
    final pendingDownloads =
        summaries.fold<int>(0, (sum, s) => sum + s.pendingDownloadOrders);

    final activeListLength =
        _tabIndex == 0 ? summaries.length : activities.length;
    final visibleCount = _visibleLimit.clamp(0, activeListLength);
    final hasMore = visibleCount < activeListLength;

    final content = RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (hasMore &&
              notification.metrics.pixels >=
                  notification.metrics.maxScrollExtent - 220) {
            setState(() => _visibleLimit += _pageSize);
          }
          return false;
        },
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          itemCount: 1 + (activeListLength == 0 ? 1 : visibleCount + 1),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Operational KPIs
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 1.18,
                    children: [
                      KpiStatCard(
                        title: 'Sync Ready',
                        value: '$syncReadyCount',
                        icon: Icons.check_circle_outline_rounded,
                        iconColor: AppColors.green,
                        tintColor: AppColors.greenTint,
                      ),
                      KpiStatCard(
                        title: 'Sync Blocked',
                        value: '$syncBlockedCount',
                        icon: Icons.block_rounded,
                        iconColor: AppColors.red,
                        tintColor: AppColors.redTint,
                      ),
                      KpiStatCard(
                        title: 'Pending DL',
                        value: Formatters.compactInt(pendingDownloads),
                        icon: Icons.cloud_download_outlined,
                        iconColor: AppColors.primary,
                        tintColor: AppColors.blueTint,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  DropdownButtonFormField<String>(
                    initialValue: snap.distributors.any(
                            (d) => d.distributorId == _distributorFilter)
                        ? _distributorFilter
                        : 'ALL',
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Filter by Distributor',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: 'ALL',
                        child: Text('All Distributors'),
                      ),
                      ...snap.distributors.map(
                        (d) => DropdownMenuItem(
                          value: d.distributorId,
                          child: Text(
                            '${d.name} (${d.usageTierLabel})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() {
                      _distributorFilter = v ?? 'ALL';
                      _visibleLimit = _pageSize;
                    }),
                  ),
                  const SizedBox(height: 10),

                  if (_distributorFilter == 'ALL')
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _activeAccountsOnly
                            ? AppColors.greenTint
                            : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 17,
                            color: _activeAccountsOnly
                                ? AppColors.green
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Active Distributors Only',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Switch(
                            value: _activeAccountsOnly,
                            onChanged: (v) => setState(() {
                              _activeAccountsOnly = v;
                              _visibleLimit = _pageSize;
                            }),
                            activeTrackColor: AppColors.green,
                          ),
                        ],
                      ),
                    ),

                  // Segmented Switch: Sync Status vs Activity Timeline
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SegmentButton(
                            label: 'Desktop Sync (${summaries.length})',
                            icon: Icons.sync_rounded,
                            selected: _tabIndex == 0,
                            onTap: () => setState(() {
                              _tabIndex = 0;
                              _visibleLimit = _pageSize;
                            }),
                          ),
                        ),
                        Expanded(
                          child: _SegmentButton(
                            label: 'Activity Timeline (${activities.length})',
                            icon: Icons.timeline_rounded,
                            selected: _tabIndex == 1,
                            onTap: () => setState(() {
                              _tabIndex = 1;
                              _visibleLimit = _pageSize;
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_tabIndex == 0)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Desktop ERP Sync Status per Distributor',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  else ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          PillFilterChip(
                            label: 'All (${activities.length})',
                            selected: _kindFilter == null,
                            onTap: () => setState(() {
                              _kindFilter = null;
                              _visibleLimit = _pageSize;
                            }),
                          ),
                          const SizedBox(width: 6),
                          PillFilterChip(
                            label: 'Stock Updates',
                            selected: _kindFilter == ActivityKind.stockUpdate,
                            onTap: () => setState(() {
                              _kindFilter = ActivityKind.stockUpdate;
                              _visibleLimit = _pageSize;
                            }),
                          ),
                          const SizedBox(width: 6),
                          PillFilterChip(
                            label: 'Orders',
                            selected: _kindFilter == ActivityKind.newOrder,
                            onTap: () => setState(() {
                              _kindFilter = ActivityKind.newOrder;
                              _visibleLimit = _pageSize;
                            }),
                          ),
                          const SizedBox(width: 6),
                          PillFilterChip(
                            label: 'Collections',
                            selected:
                                _kindFilter == ActivityKind.paymentCollected,
                            onTap: () => setState(() {
                              _kindFilter = ActivityKind.paymentCollected;
                              _visibleLimit = _pageSize;
                            }),
                          ),
                          const SizedBox(width: 6),
                          PillFilterChip(
                            label: 'Errors',
                            selected: _kindFilter == ActivityKind.syncError,
                            onTap: () => setState(() {
                              _kindFilter = ActivityKind.syncError;
                              _visibleLimit = _pageSize;
                            }),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            }

            if (activeListLength == 0) {
              return EmptyStateView(
                icon: _tabIndex == 0
                    ? Icons.sync_disabled_outlined
                    : Icons.timeline_outlined,
                title: _tabIndex == 0
                    ? 'No Distributors to Show'
                    : 'No Activity Events',
                subtitle:
                    'Toggle "Active Distributors Only" or choose another filter.',
              );
            }

            if (index == visibleCount + 1) {
              return PaginatedFooter(
                visibleCount: visibleCount,
                totalCount: activeListLength,
                hasMore: hasMore,
                onLoadMore: () => setState(() => _visibleLimit += _pageSize),
              );
            }

            if (_tabIndex == 0) {
              final s = summaries[index - 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RepaintBoundary(child: _SyncStatusCard(summary: s)),
              );
            } else {
              final itemIndex = index - 1;
              final a = activities[itemIndex];
              final isLast = itemIndex == visibleCount - 1;
              final err = a.linkedErrorId == null
                  ? null
                  : snap.errors
                      .where((e) => e.id == a.linkedErrorId)
                      .firstOrNull;
              return RepaintBoundary(
                child: _TimelineEventRow(
                  activity: a,
                  isLast: isLast,
                  onTap: err == null ? null : () => widget.onOpenError(err),
                ),
              );
            }
          },
        ),
      ),
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          SubScreenHeaderBar(
            title: 'Sync & Activity Tracker',
            onRefresh: widget.onRefresh,
          ),
          Expanded(child: content),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncStatusCard extends StatelessWidget {
  const _SyncStatusCard({required this.summary});

  final SyncDistributorSummary summary;

  @override
  Widget build(BuildContext context) {
    final ok = summary.productSyncStateOk && summary.customerSyncStateOk;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  summary.distributorName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(
                label: ok ? 'Sync Ready' : 'Sync Blocked',
                color: ok ? AppColors.green : AppColors.red,
                backgroundColor: ok ? AppColors.greenTint : AppColors.redTint,
                icon: ok ? Icons.check_circle_outline : Icons.block_rounded,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _SyncRow(
            icon: Icons.calendar_today_outlined,
            label: 'Last Stock Update',
            value:
                '${Formatters.dateTime(summary.lastStockUpdate)} (${summary.productsUpdatedInLatestBatch}/${summary.totalProducts} SKUs • ${summary.stockUpdatedBy ?? "sync"})',
          ),
          const SizedBox(height: 6),
          _SyncRow(
            icon: Icons.groups_outlined,
            label: 'Parties / Customers',
            value:
                '${Formatters.compactInt(summary.totalCustomers)} mapped • ${summary.customerSyncStateOk ? "Sync OK" : (summary.customerSyncStateMessage ?? "Issue")}',
          ),
          const SizedBox(height: 6),
          _SyncRow(
            icon: Icons.cloud_download_outlined,
            label: 'Last Order Download',
            value:
                '${Formatters.dateTime(summary.lastOrderDownload)} (${summary.pendingDownloadOrders} pending download)',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusPill(
                label: summary.productUploadIssueCount == 0
                    ? 'Product OK'
                    : '${summary.productUploadIssueCount} Product',
                color: summary.productUploadIssueCount == 0
                    ? AppColors.green
                    : AppColors.red,
                backgroundColor: summary.productUploadIssueCount == 0
                    ? AppColors.greenTint
                    : AppColors.redTint,
              ),
              StatusPill(
                label: summary.stockUploadIssueCount == 0
                    ? 'Stock OK'
                    : '${summary.stockUploadIssueCount} Stock',
                color: summary.stockUploadIssueCount == 0
                    ? AppColors.green
                    : AppColors.amber,
                backgroundColor: summary.stockUploadIssueCount == 0
                    ? AppColors.greenTint
                    : AppColors.amberTint,
              ),
              StatusPill(
                label: summary.partyUploadIssueCount == 0
                    ? 'Party OK'
                    : '${summary.partyUploadIssueCount} Party',
                color: summary.partyUploadIssueCount == 0
                    ? AppColors.green
                    : AppColors.amber,
                backgroundColor: summary.partyUploadIssueCount == 0
                    ? AppColors.greenTint
                    : AppColors.amberTint,
              ),
            ],
          ),
          if (!summary.productSyncStateOk &&
              summary.productSyncStateMessage != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.redTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: AppColors.red,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      summary.productSyncStateMessage!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.red,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SyncRow extends StatelessWidget {
  const _SyncRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1.5),
          child: Icon(icon, size: 15, color: AppColors.textSecondary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(
                fontSize: 12.2,
                color: AppColors.textPrimary,
                height: 1.35,
              ),
              children: [
                TextSpan(
                  text: '$label: ',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                TextSpan(
                  text: value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TimelineEventRow extends StatelessWidget {
  const _TimelineEventRow({
    required this.activity,
    required this.isLast,
    this.onTap,
  });

  final ActivityEvent activity;
  final bool isLast;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = _eventStyle(activity.kind);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left Vertical Timeline Rail
          SizedBox(
            width: 36,
            child: Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: style.tint,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: style.color.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Icon(style.icon, size: 16, color: style.color),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: AppColors.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Right Event Card
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SectionCard(
                padding: const EdgeInsets.all(12),
                onTap: onTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StatusPill(
                          label: activity.badgeLabel,
                          color: style.color,
                          backgroundColor: style.tint,
                        ),
                        const Spacer(),
                        Text(
                          Formatters.relative(activity.timestamp),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      activity.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      activity.subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${activity.distributorName} • ${Formatters.dateTime(activity.timestamp)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                        if (activity.salesmanCode != null)
                          CopyableCodeChip(
                            code: activity.salesmanCode!,
                            compact: true,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  ({IconData icon, Color color, Color tint}) _eventStyle(ActivityKind kind) {
    switch (kind) {
      case ActivityKind.stockUpdate:
        return (
          icon: Icons.inventory_2_rounded,
          color: AppColors.green,
          tint: AppColors.greenTint,
        );
      case ActivityKind.masterImport:
        return (
          icon: Icons.cloud_upload_rounded,
          color: AppColors.cyan,
          tint: AppColors.cyanTint,
        );
      case ActivityKind.newOrder:
        return (
          icon: Icons.shopping_cart_rounded,
          color: AppColors.primary,
          tint: AppColors.blueTint,
        );
      case ActivityKind.orderDownload:
        return (
          icon: Icons.cloud_download_rounded,
          color: AppColors.teal,
          tint: AppColors.greenTint,
        );
      case ActivityKind.paymentCollected:
        return (
          icon: Icons.payments_rounded,
          color: AppColors.purple,
          tint: AppColors.purpleTint,
        );
      case ActivityKind.salesmanAdded:
        return (
          icon: Icons.person_add_alt_1_rounded,
          color: AppColors.purple,
          tint: AppColors.purpleTint,
        );
      case ActivityKind.distributorActivated:
        return (
          icon: Icons.storefront_rounded,
          color: AppColors.amber,
          tint: AppColors.amberTint,
        );
      case ActivityKind.syncError:
        return (
          icon: Icons.warning_amber_rounded,
          color: AppColors.red,
          tint: AppColors.redTint,
        );
      case ActivityKind.loadDelivery:
        return (
          icon: Icons.local_shipping_rounded,
          color: AppColors.teal,
          tint: AppColors.cyanTint,
        );
    }
  }
}
