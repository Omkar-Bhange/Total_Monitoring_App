import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';
import '../reports/daily_digest_sheet.dart';

enum DashboardRange { today, sevenDays, thirtyDays, allTime }

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.snapshot,
    required this.isRefreshing,
    required this.onRefresh,
    required this.onNavigateTab,
    required this.onOpenStock,
    required this.onOpenSyncActivity,
    required this.onOpenErrorCenter,
    required this.onOpenErrorDetail,
    required this.onOpenDistributor,
    this.onOpenLoadDelivery,
  });

  final MonitorSnapshot snapshot;
  final bool isRefreshing;
  final Future<void> Function() onRefresh;
  final ValueChanged<int> onNavigateTab;  
  final VoidCallback onOpenStock;
  final VoidCallback onOpenSyncActivity;
  final VoidCallback onOpenErrorCenter;
  final ValueChanged<MonitorErrorRecord> onOpenErrorDetail;
  final ValueChanged<DistributorRecord> onOpenDistributor;
  final VoidCallback? onOpenLoadDelivery;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with AutomaticKeepAliveClientMixin {
  DashboardRange _range = DashboardRange.sevenDays;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final snap = widget.snapshot;
    final activePct = snap.totalSalesmen == 0
        ? 0
        : ((snap.activeRegularSalesmen / snap.totalSalesmen) * 100).round();

    final filteredOrders = _ordersInRange(snap.orders);
    final statusCounts = _aggregateStatus(snap);

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 780;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              // Hero Banner
              _HeroBanner(snapshot: snap),
              const SizedBox(height: 14),

              // Time range & Last Updated Bar
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _RangeChip(
                            label: 'Today',
                            selected: _range == DashboardRange.today,
                            onTap: () =>
                                setState(() => _range = DashboardRange.today),
                          ),
                          const SizedBox(width: 6),
                          _RangeChip(
                            label: '7 Days',
                            selected: _range == DashboardRange.sevenDays,
                            onTap: () => setState(
                                () => _range = DashboardRange.sevenDays),
                          ),
                          const SizedBox(width: 6),
                          _RangeChip(
                            label: '30 Days',
                            selected: _range == DashboardRange.thirtyDays,
                            onTap: () => setState(
                                () => _range = DashboardRange.thirtyDays),
                          ),
                          const SizedBox(width: 6),
                          _RangeChip(
                            label: 'All Time',
                            selected: _range == DashboardRange.allTime,
                            onTap: () =>
                                setState(() => _range = DashboardRange.allTime),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: snap.backendHealthy
                              ? AppColors.green
                              : AppColors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        Formatters.shortTime(snap.fetchedAt),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 6 KPI Cards
              GridView.count(
                crossAxisCount: wide ? 3 : 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: wide ? 1.85 : 1.38,
                children: [
                  KpiStatCard(
                    title: 'Total Distributors',
                    value: '${snap.totalDistributors}',
                    icon: Icons.storefront_rounded,
                    iconColor: AppColors.primary,
                    tintColor: AppColors.blueTint,
                    badgeText: '${snap.activeDistributors} Active',
                    onTap: () => widget.onNavigateTab(1),
                  ),
                  KpiStatCard(
                    title: 'Total Salesmen',
                    value: '${snap.totalSalesmen}',
                    icon: Icons.groups_rounded,
                    iconColor: AppColors.purple,
                    tintColor: AppColors.purpleTint,
                    badgeText: 'Codes',
                    onTap: () => widget.onNavigateTab(2),
                  ),
                  KpiStatCard(
                    title: 'Active Users',
                    value: '${snap.activeRegularSalesmen}',
                    icon: Icons.verified_user_rounded,
                    iconColor: AppColors.green,
                    tintColor: AppColors.greenTint,
                    badgeText: '$activePct%',
                    onTap: () => widget.onNavigateTab(2),
                  ),
                  KpiStatCard(
                    title: 'Pending Orders',
                    value: Formatters.compactInt(snap.pendingOrders),
                    icon: Icons.shopping_cart_checkout_rounded,
                    iconColor: AppColors.amber,
                    tintColor: AppColors.amberTint,
                    badgeText: 'To Download',
                    onTap: () => widget.onNavigateTab(3),
                  ),
                  KpiStatCard(
                    title: 'Stock Updates',
                    value: '${snap.stockUpdatedTodayCount}',
                    icon: Icons.inventory_2_rounded,
                    iconColor: AppColors.cyan,
                    tintColor: AppColors.cyanTint,
                    badgeText: 'Today',
                    onTap: widget.onOpenStock,
                  ),
                  KpiStatCard(
                    title: 'Total Orders',
                    value: Formatters.compactInt(snap.totalOrders),
                    icon: Icons.receipt_long_rounded,
                    iconColor: AppColors.primary,
                    tintColor: AppColors.purpleTint,
                    badgeText: Formatters.currency(snap.totalOrderValue),
                    badgeColor: AppColors.green,
                    badgeBgColor: AppColors.greenTint,
                    onTap: () => widget.onNavigateTab(3),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Quick Operational Shortcuts
              _QuickShortcutsRow(
                openErrors: snap.openErrorCount,
                onOpenStock: widget.onOpenStock,
                onOpenSync: widget.onOpenSyncActivity,
                onOpenErrors: widget.onOpenErrorCenter,
                onOpenSalesmen: () => widget.onNavigateTab(2),
              ),
              if (widget.onOpenLoadDelivery != null) ...[
                const SizedBox(height: 10),
                SectionCard(
                  onTap: widget.onOpenLoadDelivery,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.cyanTint,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          Icons.local_shipping_rounded,
                          color: AppColors.teal,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Load Delivery Dispatch',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${snap.loadDeliveryUsersCount} of ${snap.totalDistributors} distributors active • ${snap.totalLoadsCount} loads (${snap.unassignedLoadsCount} unassigned)',
                              maxLines: 1,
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
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SectionCard(
                onTap: () => showDailyDigestSheet(context, snap),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.greenTint,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.chat_rounded,
                        color: AppColors.green,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Daily WhatsApp Digest',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Share ${snap.activeDistributors} active distributors, orders & ${snap.openErrorCount} alerts',
                            maxLines: 1,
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
                    const SizedBox(width: 8),
                    const StatusPill(
                      label: 'Send →',
                      color: AppColors.green,
                      backgroundColor: AppColors.greenTint,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Charts Section
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: _OrdersTrendCard(orders: filteredOrders),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: _OrderStatusDonutCard(
                        totalOrders: snap.totalOrders,
                        statusCounts: statusCounts,
                      ),
                    ),
                  ],
                )
              else ...[
                _OrdersTrendCard(orders: filteredOrders),
                const SizedBox(height: 12),
                _OrderStatusDonutCard(
                  totalOrders: snap.totalOrders,
                  statusCounts: statusCounts,
                ),
              ],
              const SizedBox(height: 14),

              // Distributor Health Snapshot
              if (snap.distributors.isNotEmpty) ...[
                _DistributorPulseSection(
                  distributors: snap.distributors,
                  onSeeAll: () => widget.onNavigateTab(1),
                  onOpenDistributor: widget.onOpenDistributor,
                ),
                const SizedBox(height: 14),
              ],

              // Recent Activity Timeline
              _RecentActivityCard(
                activities: snap.activities.take(6).toList(),
                errors: snap.errors,
                onViewAll: widget.onOpenSyncActivity,
                onResolveError: widget.onOpenErrorDetail,
              ),
            ],
          );
        },
      ),
    );
  }

  List<OrderRecord> _ordersInRange(List<OrderRecord> orders) {
    final now = DateTime.now();
    switch (_range) {
      case DashboardRange.today:
        return orders
            .where((o) =>
                o.createdAt.year == now.year &&
                o.createdAt.month == now.month &&
                o.createdAt.day == now.day)
            .toList();
      case DashboardRange.sevenDays:
        final cutoff = now.subtract(const Duration(days: 7));
        return orders.where((o) => o.createdAt.isAfter(cutoff)).toList();
      case DashboardRange.thirtyDays:
        final cutoff = now.subtract(const Duration(days: 30));
        return orders.where((o) => o.createdAt.isAfter(cutoff)).toList();
      case DashboardRange.allTime:
        return orders;
    }
  }

  Map<String, int> _aggregateStatus(MonitorSnapshot snap) {
    final counts = <String, int>{
      'completed': 0,
      'downloaded': 0,
      'pending': 0,
      'cancelled': 0,
    };
    for (final dist in snap.distributors) {
      for (final entry in dist.ordersByStatus.entries) {
        final key = entry.key.toLowerCase();
        if (key == 'delivered' || key == 'taken' || key == 'dispatched') {
          counts['completed'] = (counts['completed'] ?? 0) + entry.value;
        } else if (key == 'downloaded') {
          counts['downloaded'] = (counts['downloaded'] ?? 0) + entry.value;
        } else if (key == 'cancelled') {
          counts['cancelled'] = (counts['cancelled'] ?? 0) + entry.value;
        } else {
          counts['pending'] = (counts['pending'] ?? 0) + entry.value;
        }
      }
    }
    return counts;
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({required this.snapshot});

  final MonitorSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A6DFF), Color(0xFF0E44B5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.2),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Welcome, Admin 👋',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        snapshot.isDemoMode ? 'DEMO' : 'LIVE',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Monitor distributors, salesman codes, orders, desktop stock sync & errors in real time.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.query_stats_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
        ],
      ),
    );
  }
}

class _RangeChip extends StatelessWidget {
  const _RangeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _QuickShortcutsRow extends StatelessWidget {
  const _QuickShortcutsRow({
    required this.openErrors,
    required this.onOpenStock,
    required this.onOpenSync,
    required this.onOpenErrors,
    required this.onOpenSalesmen,
  });

  final int openErrors;
  final VoidCallback onOpenStock;
  final VoidCallback onOpenSync;
  final VoidCallback onOpenErrors;
  final VoidCallback onOpenSalesmen;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ShortcutTile(
            label: 'Stock',
            icon: Icons.warehouse_rounded,
            color: AppColors.cyan,
            tint: AppColors.cyanTint,
            onTap: onOpenStock,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ShortcutTile(
            label: 'Codes',
            icon: Icons.badge_rounded,
            color: AppColors.purple,
            tint: AppColors.purpleTint,
            onTap: onOpenSalesmen,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ShortcutTile(
            label: 'Sync Logs',
            icon: Icons.sync_rounded,
            color: AppColors.primary,
            tint: AppColors.blueTint,
            onTap: onOpenSync,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ShortcutTile(
            label: 'Errors',
            icon: Icons.warning_amber_rounded,
            color: AppColors.red,
            tint: AppColors.redTint,
            badgeCount: openErrors,
            onTap: onOpenErrors,
          ),
        ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.tint,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color tint;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 19),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              if (badgeCount > 0)
                Positioned(
                  top: -4,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.red,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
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

class _OrdersTrendCard extends StatelessWidget {
  const _OrdersTrendCard({required this.orders});

  final List<OrderRecord> orders;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final buckets = List.generate(7, (idx) {
      final day = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: 6 - idx));
      final count = orders
          .where((o) =>
              o.createdAt.year == day.year &&
              o.createdAt.month == day.month &&
              o.createdAt.day == day.day)
          .length;
      return (day: day, count: count);
    });

    final maxCount =
        buckets.fold<int>(4, (m, b) => b.count > m ? b.count : m);

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.bar_chart_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Orders Trend (Last 7 Days)',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              StatusPill(
                label: '${orders.length} Orders',
                color: AppColors.primary,
                backgroundColor: AppColors.blueTint,
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 155,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: (maxCount + 1).toDouble(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: AppColors.border,
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (val, _) => Text(
                        val.toInt().toString(),
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, _) {
                        final idx = val.toInt();
                        if (idx < 0 || idx >= buckets.length) {
                          return const SizedBox.shrink();
                        }
                        final d = buckets[idx].day;
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${d.day}/${d.month}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: List.generate(buckets.length, (idx) {
                  final isToday = idx == buckets.length - 1;
                  return BarChartGroupData(
                    x: idx,
                    barRods: [
                      BarChartRodData(
                        toY: buckets[idx].count.toDouble(),
                        width: 18,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                        color: isToday
                            ? AppColors.primary
                            : AppColors.primary.withValues(alpha: 0.45),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderStatusDonutCard extends StatelessWidget {
  const _OrderStatusDonutCard({
    required this.totalOrders,
    required this.statusCounts,
  });

  final int totalOrders;
  final Map<String, int> statusCounts;

  @override
  Widget build(BuildContext context) {
    final completed = statusCounts['completed'] ?? 0;
    final downloaded = statusCounts['downloaded'] ?? 0;
    final pending = statusCounts['pending'] ?? 0;
    final cancelled = statusCounts['cancelled'] ?? 0;
    final total = completed + downloaded + pending + cancelled;

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.pie_chart_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              SizedBox(width: 6),
              Text(
                'Order Status',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              SizedBox(
                width: 112,
                height: 112,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        centerSpaceRadius: 34,
                        sectionsSpace: 2,
                        sections: total == 0
                            ? [
                                PieChartSectionData(
                                  value: 1,
                                  color: AppColors.border,
                                  radius: 14,
                                  showTitle: false,
                                ),
                              ]
                            : [
                                PieChartSectionData(
                                  value: completed.toDouble(),
                                  color: AppColors.green,
                                  radius: 15,
                                  showTitle: false,
                                ),
                                PieChartSectionData(
                                  value: downloaded.toDouble(),
                                  color: AppColors.primary,
                                  radius: 15,
                                  showTitle: false,
                                ),
                                PieChartSectionData(
                                  value: pending.toDouble(),
                                  color: AppColors.amber,
                                  radius: 15,
                                  showTitle: false,
                                ),
                                PieChartSectionData(
                                  value: cancelled.toDouble(),
                                  color: AppColors.textMuted,
                                  radius: 15,
                                  showTitle: false,
                                ),
                              ],
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          Formatters.compactInt(totalOrders),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Text(
                          'Orders',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    _LegendRow(
                      label: 'Delivered',
                      count: completed,
                      total: total,
                      color: AppColors.green,
                    ),
                    const SizedBox(height: 6),
                    _LegendRow(
                      label: 'Downloaded',
                      count: downloaded,
                      total: total,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 6),
                    _LegendRow(
                      label: 'Pending',
                      count: pending,
                      total: total,
                      color: AppColors.amber,
                    ),
                    const SizedBox(height: 6),
                    _LegendRow(
                      label: 'Cancelled',
                      count: cancelled,
                      total: total,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
  });

  final String label;
  final int count;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final pct = total == 0 ? 0.0 : (count / total) * 100;
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Text(
          '$count (${pct.toStringAsFixed(0)}%)',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _DistributorPulseSection extends StatelessWidget {
  const _DistributorPulseSection({
    required this.distributors,
    required this.onSeeAll,
    required this.onOpenDistributor,
  });

  final List<DistributorRecord> distributors;
  final VoidCallback onSeeAll;
  final ValueChanged<DistributorRecord> onOpenDistributor;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.analytics_outlined,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Distributor Usage & Stock Pulse',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: onSeeAll,
                child: const Text('View All →'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...distributors.take(5).map((d) {
            final badgeColor = d.isActivelyUsing
                ? (d.errorCount > 0 ? AppColors.red : AppColors.green)
                : AppColors.textMuted;
            final badgeTint = d.isActivelyUsing
                ? (d.errorCount > 0 ? AppColors.redTint : AppColors.greenTint)
                : AppColors.background;
            final badgeLabel = !d.isActivelyUsing
                ? d.usageTierLabel
                : (d.errorCount > 0 ? '${d.errorCount} Alert' : 'Healthy');
            return InkWell(
              onTap: () => onOpenDistributor(d),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: d.isActivelyUsing
                            ? AppColors.blueTint
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.store_mall_directory_rounded,
                        size: 20,
                        color: d.isActivelyUsing
                            ? AppColors.primary
                            : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${d.totalOrders} orders (${d.todayOrders} today) • ${d.activeSalesmenCount}/${d.salesmenCount} salesmen • Active ${Formatters.relative(d.lastActivityAt)}',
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
                      label: badgeLabel,
                      color: badgeColor,
                      backgroundColor: badgeTint,
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _RecentActivityCard extends StatelessWidget {
  const _RecentActivityCard({
    required this.activities,
    required this.errors,
    required this.onViewAll,
    required this.onResolveError,
  });

  final List<ActivityEvent> activities;
  final List<MonitorErrorRecord> errors;
  final VoidCallback onViewAll;
  final ValueChanged<MonitorErrorRecord> onResolveError;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.timeline_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Recent Activity Timeline',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: onViewAll,
                child: const Text('View All →'),
              ),
            ],
          ),
          if (activities.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'No recent activities recorded yet.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          else
            ...activities.map((act) {
              final style = _activityStyle(act.kind);
              final linkedErr = act.linkedErrorId == null
                  ? null
                  : errors
                      .where((e) => e.id == act.linkedErrorId)
                      .firstOrNull;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: style.tint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(style.icon, size: 18, color: style.color),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            act.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            act.subtitle,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Formatters.relative(act.timestamp),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (linkedErr != null && !linkedErr.isResolved)
                          FilledButton(
                            onPressed: () => onResolveError(linkedErr),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Resolve',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else
                          StatusPill(
                            label: act.badgeLabel,
                            color: style.color,
                            backgroundColor: style.tint,
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  ({IconData icon, Color color, Color tint}) _activityStyle(ActivityKind kind) {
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
          icon: Icons.warning_rounded,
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
