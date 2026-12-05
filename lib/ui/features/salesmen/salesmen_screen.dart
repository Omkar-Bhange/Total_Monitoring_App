import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

class SalesmenScreen extends StatefulWidget {
  const SalesmenScreen({
    super.key,
    required this.snapshot,
    required this.onRefresh,
    required this.onOpenSalesman,
  });

  final MonitorSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final ValueChanged<SalesmanRecord> onOpenSalesman;

  @override
  State<SalesmenScreen> createState() => _SalesmenScreenState();
}

class _SalesmenScreenState extends State<SalesmenScreen>
    with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 20;

  final _searchController = TextEditingController();
  final _debouncer = SearchDebouncer();
  String _query = '';
  String _selectedDistributorId = 'ALL';
  SalesmanRegularity? _regularityFilter;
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
    final snap = widget.snapshot;

    final filtered = snap.salesmen.where((s) {
      if (_selectedDistributorId != 'ALL' &&
          s.distributorId != _selectedDistributorId) {
        return false;
      }
      if (_regularityFilter != null && s.regularity != _regularityFilter) {
        return false;
      }
      if (_query.isNotEmpty) {
        final match = s.salesmanCode.toLowerCase().contains(_query) ||
            s.name.toLowerCase().contains(_query) ||
            s.phone.toLowerCase().contains(_query) ||
            s.email.toLowerCase().contains(_query) ||
            s.distributorName.toLowerCase().contains(_query);
        if (!match) return false;
      }
      return true;
    }).toList();

    final ordersBySalesman = <String, List<OrderRecord>>{};
    for (final ord in snap.orders) {
      final smCode = ord.salesmanCode.trim().toLowerCase();
      final distId = ord.distributorId.trim().toLowerCase();
      if (smCode.isEmpty) continue;
      final key = '$distId|$smCode';
      ordersBySalesman.putIfAbsent(key, () => []).add(ord);
    }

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
                    'Salesmen',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Manage salesmen and their ERP linking status',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Desktop ERP Salesman Code Tip Banner
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.blueTint,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Icon(
                            Icons.link_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Tap any blue Salesman Code (SSMcode) to copy it directly for Desktop ERP linking.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Search by Salesman Code, Name, or Distributor...',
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
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedDistributorId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.storefront_outlined, size: 18),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: 'ALL',
                        child: Text(
                          'All Distributors',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...snap.distributors.map(
                        (d) => DropdownMenuItem(
                          value: d.distributorId,
                          child: Text(
                            d.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() {
                      _selectedDistributorId = v ?? 'ALL';
                      _visibleLimit = _pageSize;
                    }),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        PillFilterChip(
                          label: 'All (${snap.salesmen.length})',
                          selected: _regularityFilter == null,
                          onTap: () => setState(() {
                            _regularityFilter = null;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Regular',
                          selected:
                              _regularityFilter == SalesmanRegularity.regular,
                          onTap: () => setState(() {
                            _regularityFilter = SalesmanRegularity.regular;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Occasional',
                          selected:
                              _regularityFilter == SalesmanRegularity.occasional,
                          onTap: () => setState(() {
                            _regularityFilter = SalesmanRegularity.occasional;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'New / Idle',
                          selected:
                              _regularityFilter == SalesmanRegularity.idle,
                          onTap: () => setState(() {
                            _regularityFilter = SalesmanRegularity.idle;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Inactive',
                          selected:
                              _regularityFilter == SalesmanRegularity.inactive,
                          onTap: () => setState(() {
                            _regularityFilter = SalesmanRegularity.inactive;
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
                      icon: Icons.groups_outlined,
                      title: 'No Salesmen Match',
                      subtitle: 'Try another search term or regularity filter.',
                      actionLabel: 'Refresh',
                      onAction: widget.onRefresh,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: visibleCount + 1,
                      itemBuilder: (context, idx) {
                        if (idx == visibleCount) {
                          return PaginatedFooter(
                            visibleCount: visibleCount,
                            totalCount: filtered.length,
                            hasMore: hasMore,
                            onLoadMore: () =>
                                setState(() => _visibleLimit += _pageSize),
                          );
                        }
                        final sm = filtered[idx];
                        final smKey =
                            '${sm.distributorId.trim().toLowerCase()}|${sm.salesmanCode.trim().toLowerCase()}';
                        final smOrders = ordersBySalesman[smKey] ?? const [];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: RepaintBoundary(
                            child: _SalesmanCard(
                              salesman: sm,
                              recentOrders: smOrders,
                              onTap: () => widget.onOpenSalesman(sm),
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
}

class _SalesmanCard extends StatelessWidget {
  const _SalesmanCard({
    required this.salesman,
    required this.recentOrders,
    required this.onTap,
  });

  final SalesmanRecord salesman;
  final List<OrderRecord> recentOrders;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = _regularityStyle(salesman.regularity);
    return SectionCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CopyableCodeChip(
                code: salesman.salesmanCode,
                prefix: 'CODE:',
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  salesman.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              StatusPill(
                label: badge.label,
                color: badge.color,
                backgroundColor: badge.tint,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.storefront_outlined,
                size: 14,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${salesman.distributorName} (${salesman.distributorId})${salesman.phone.isNotEmpty ? " • ${salesman.phone}" : ""}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'App Usage Purpose',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        salesman.primaryUsage,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${salesman.ordersCount} Orders • ${salesman.collectionsCount} Collections',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Last active: ${Formatters.relative(salesman.lastActiveAt)}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (recentOrders.isNotEmpty || salesman.ordersCount > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.blueTint.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.receipt_long_outlined,
                    size: 14,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      recentOrders.isNotEmpty
                          ? '${recentOrders.first.orderNumber} • ${recentOrders.first.customerName} (${Formatters.currency(recentOrders.first.grandTotal)})'
                          : '${salesman.ordersCount} order(s) • Tap to view Day/Week orders',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  ({String label, Color color, Color tint}) _regularityStyle(
      SalesmanRegularity reg) {
    switch (reg) {
      case SalesmanRegularity.regular:
        return (
          label: 'Regular',
          color: AppColors.green,
          tint: AppColors.greenTint,
        );
      case SalesmanRegularity.occasional:
        return (
          label: 'Occasional',
          color: AppColors.amber,
          tint: AppColors.amberTint,
        );
      case SalesmanRegularity.idle:
        return (
          label: 'New / Idle',
          color: AppColors.primary,
          tint: AppColors.blueTint,
        );
      case SalesmanRegularity.inactive:
        return (
          label: 'Inactive',
          color: AppColors.textMuted,
          tint: AppColors.background,
        );
    }
  }
}
