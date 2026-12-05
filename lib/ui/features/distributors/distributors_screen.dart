import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

enum DistributorFilter { all, activelyUsing, lowUsage, dormant, hasErrors }

enum DistributorSort { smartActiveOrders, mostOrders, recentlyActive, orderValue }

class DistributorsScreen extends StatefulWidget {
  const DistributorsScreen({
    super.key,
    required this.snapshot,
    required this.onRefresh,
    required this.onOpenDistributor,
    required this.onOpenStockForDistributor,
  });

  final MonitorSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final ValueChanged<DistributorRecord> onOpenDistributor;
  final ValueChanged<String> onOpenStockForDistributor;

  @override
  State<DistributorsScreen> createState() => _DistributorsScreenState();
}

class _DistributorsScreenState extends State<DistributorsScreen>
    with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 15;

  final _searchController = TextEditingController();
  final _debouncer = SearchDebouncer();
  String _query = '';
  DistributorFilter _filter = DistributorFilter.all;
  DistributorSort _sort = DistributorSort.smartActiveOrders;
  int _visibleLimit = _pageSize;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _debouncer.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    _debouncer.run(() {
      if (!mounted) return;
      setState(() {
        _query = val.trim().toLowerCase();
        _visibleLimit = _pageSize;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final all = widget.snapshot.distributors;
    final activeCount =
        all.where((d) => d.usageTier == DistributorUsageTier.active).length;
    final lowCount =
        all.where((d) => d.usageTier == DistributorUsageTier.low).length;
    final dormantCount =
        all.where((d) => d.usageTier == DistributorUsageTier.dormant).length;

    final filtered = all.where((d) {
      if (_query.isNotEmpty) {
        final match = d.name.toLowerCase().contains(_query) ||
            d.distributorId.toLowerCase().contains(_query) ||
            d.email.toLowerCase().contains(_query) ||
            d.phone.toLowerCase().contains(_query) ||
            d.city.toLowerCase().contains(_query);
        if (!match) return false;
      }
      switch (_filter) {
        case DistributorFilter.all:
          return true;
        case DistributorFilter.activelyUsing:
          return d.usageTier == DistributorUsageTier.active;
        case DistributorFilter.lowUsage:
          return d.usageTier == DistributorUsageTier.low;
        case DistributorFilter.dormant:
          return d.usageTier == DistributorUsageTier.dormant;
        case DistributorFilter.hasErrors:
          return d.isActivelyUsing && (d.errorCount > 0 || !d.syncHealthy);
      }
    }).toList();

    filtered.sort((a, b) {
      switch (_sort) {
        case DistributorSort.smartActiveOrders:
          final tierCmp = a.usageTier.index.compareTo(b.usageTier.index);
          if (tierCmp != 0) return tierCmp;
          final todayCmp = b.todayOrders.compareTo(a.todayOrders);
          if (todayCmp != 0) return todayCmp;
          final ordCmp = b.totalOrders.compareTo(a.totalOrders);
          if (ordCmp != 0) return ordCmp;
          return _compareDatesDesc(a.lastActivityAt, b.lastActivityAt);
        case DistributorSort.mostOrders:
          final ordCmp = b.totalOrders.compareTo(a.totalOrders);
          if (ordCmp != 0) return ordCmp;
          return b.todayOrders.compareTo(a.todayOrders);
        case DistributorSort.recentlyActive:
          return _compareDatesDesc(a.lastActivityAt, b.lastActivityAt);
        case DistributorSort.orderValue:
          return b.totalOrderValue.compareTo(a.totalOrderValue);
      }
    });

    final visibleCount = _visibleLimit.clamp(0, filtered.length);
    final hasMore = visibleCount < filtered.length;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (hasMore &&
              notification.metrics.pixels >=
                  notification.metrics.maxScrollExtent - 200) {
            setState(() => _visibleLimit += _pageSize);
          }
          return false;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Distributors',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Monitor and manage your distributors in real time.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: _onSearchChanged,
                          decoration: InputDecoration(
                            hintText: 'Search distributor, code, or mobile...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _searchController.text.isEmpty
                                ? null
                                : IconButton(
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() {
                                        _query = '';
                                        _visibleLimit = _pageSize;
                                      });
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<DistributorSort>(
                        tooltip: 'Sort Distributors',
                        initialValue: _sort,
                        onSelected: (val) => setState(() {
                          _sort = val;
                          _visibleLimit = _pageSize;
                        }),
                        icon: Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Icon(
                            Icons.sort_rounded,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: DistributorSort.smartActiveOrders,
                            child: Text('Sort: Active & Orders'),
                          ),
                          PopupMenuItem(
                            value: DistributorSort.mostOrders,
                            child: Text('Sort: Total Orders'),
                          ),
                          PopupMenuItem(
                            value: DistributorSort.recentlyActive,
                            child: Text('Sort: Last Active Time'),
                          ),
                          PopupMenuItem(
                            value: DistributorSort.orderValue,
                            child: Text('Sort: Order Value (₹)'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        PillFilterChip(
                          label: 'All (${all.length})',
                          selected: _filter == DistributorFilter.all,
                          onTap: () => setState(() {
                            _filter = DistributorFilter.all;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Actively Using ($activeCount)',
                          selected: _filter == DistributorFilter.activelyUsing,
                          onTap: () => setState(() {
                            _filter = DistributorFilter.activelyUsing;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Low Usage ($lowCount)',
                          selected: _filter == DistributorFilter.lowUsage,
                          onTap: () => setState(() {
                            _filter = DistributorFilter.lowUsage;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Inactive ($dormantCount)',
                          selected: _filter == DistributorFilter.dormant,
                          onTap: () => setState(() {
                            _filter = DistributorFilter.dormant;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Active Alerts',
                          selected: _filter == DistributorFilter.hasErrors,
                          onTap: () => setState(() {
                            _filter = DistributorFilter.hasErrors;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? EmptyStateView(
                      icon: Icons.storefront_outlined,
                      title: 'No Distributors Match',
                      subtitle:
                          'Try clearing the search query or switching filter tabs.',
                      actionLabel: 'Refresh',
                      onAction: widget.onRefresh,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: visibleCount + 1,
                      itemBuilder: (context, index) {
                        if (index == visibleCount) {
                          return PaginatedFooter(
                            visibleCount: visibleCount,
                            totalCount: filtered.length,
                            hasMore: hasMore,
                            onLoadMore: () =>
                                setState(() => _visibleLimit += _pageSize),
                          );
                        }
                        final d = filtered[index];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: RepaintBoundary(
                            child: _DistributorCard(
                              distributor: d,
                              onTap: () => widget.onOpenDistributor(d),
                              onOpenStock: () => widget
                                  .onOpenStockForDistributor(d.distributorId),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  int _compareDatesDesc(DateTime? a, DateTime? b) {
    final da = a ?? DateTime.fromMillisecondsSinceEpoch(0);
    final db = b ?? DateTime.fromMillisecondsSinceEpoch(0);
    return db.compareTo(da);
  }
}

class _DistributorCard extends StatelessWidget {
  const _DistributorCard({
    required this.distributor,
    required this.onTap,
    required this.onOpenStock,
  });

  final DistributorRecord distributor;
  final VoidCallback onTap;
  final VoidCallback onOpenStock;

  @override
  Widget build(BuildContext context) {
    final tierStyle = _tierStyle(distributor.usageTier);
    return SectionCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tierStyle.tint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.storefront_rounded,
                  color: tierStyle.color,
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
                            distributor.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        StatusPill(
                          label: distributor.usageTierLabel,
                          color: tierStyle.color,
                          backgroundColor: tierStyle.tint,
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    CopyableCodeChip(
                      code: distributor.distributorId,
                      compact: true,
                      backgroundColor: AppColors.blueTint,
                      foregroundColor: AppColors.primaryDark,
                    ),
                    if (distributor.phone.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(
                            Icons.phone_outlined,
                            size: 13,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            distributor.phone,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _MiniMetric(
                  icon: Icons.shopping_bag_outlined,
                  label: 'Total Orders',
                  value:
                      '${Formatters.compactInt(distributor.totalOrders)} (${distributor.todayOrders} today)',
                ),
                _MiniMetric(
                  icon: Icons.payments_outlined,
                  label: 'Order Value',
                  value: Formatters.currency(distributor.totalOrderValue),
                ),
                _MiniMetric(
                  icon: Icons.groups_outlined,
                  label: 'Active Salesmen',
                  value:
                      '${distributor.activeSalesmenCount}/${distributor.salesmenCount}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 14,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Last active: ${Formatters.relative(distributor.lastActivityAt)} • Last order: ${Formatters.relative(distributor.lastOrderAt)} • Stock update: ${Formatters.relative(distributor.lastStockUpdate)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton.icon(
                onPressed: onOpenStock,
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.inventory_2_outlined, size: 15),
                label: const Text(
                  'Stock',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (distributor.isActivelyUsing &&
              (!distributor.syncHealthy || distributor.errorCount > 0)) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.redTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: AppColors.red,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      distributor.syncIssueSummary ??
                          '${distributor.errorCount} active issue(s) detected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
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

  ({Color color, Color tint}) _tierStyle(DistributorUsageTier tier) {
    switch (tier) {
      case DistributorUsageTier.active:
        return (color: AppColors.green, tint: AppColors.greenTint);
      case DistributorUsageTier.low:
        return (color: AppColors.amber, tint: AppColors.amberTint);
      case DistributorUsageTier.dormant:
        return (color: AppColors.textMuted, tint: AppColors.background);
    }
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 11.5, color: AppColors.textMuted),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
