import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

class SalesmanDetailsScreen extends StatelessWidget {
  const SalesmanDetailsScreen({
    super.key,
    required this.salesman,
    required this.snapshot,
  });

  final SalesmanRecord salesman;
  final MonitorSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final orders = snapshot.orders
        .where((o) =>
            o.salesmanCode == salesman.salesmanCode &&
            o.distributorId == salesman.distributorId)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          const SubScreenHeaderBar(title: 'Salesman Details'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
              children: [
          // Desktop ERP Linking Code Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF155EEF), Color(0xFF0E3F9E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      child: Text(
                        salesman.name.isNotEmpty
                            ? salesman.name[0].toUpperCase()
                            : 'S',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            salesman.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            salesman.distributorName,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(
                      label: salesman.isActive ? 'Active' : 'Inactive',
                      color: salesman.isActive
                          ? AppColors.green
                          : AppColors.textMuted,
                      backgroundColor: Colors.white,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'DESKTOP ERP LINKING CODE (SSMcode)',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          CopyableCodeChip(
                            code: salesman.salesmanCode,
                            prefix: 'SSMcode:',
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.primaryDark,
                          ),
                          CopyableCodeChip(
                            code: salesman.distributorId,
                            prefix: 'DIST:',
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.22),
                            foregroundColor: Colors.white,
                            compact: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Enter "${salesman.salesmanCode}" in your Desktop ERP Salesman Master so downloaded order Excel sheets link automatically.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Contact & Route Info
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Profile & Contact',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                _InfoRow('Email', salesman.email.isEmpty ? '—' : salesman.email),
                _InfoRow('Phone', salesman.phone.isEmpty ? '—' : salesman.phone),
                _InfoRow(
                  'Assigned Area',
                  salesman.areaAssigned.isEmpty ? 'All / Unassigned' : salesman.areaAssigned,
                ),
                _InfoRow('Added On', Formatters.dateTime(salesman.createdAt)),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Regularity & Usage Analytics
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'App Usage & Regularity',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    StatusPill(
                      label: salesman.primaryUsage,
                      color: AppColors.primary,
                      backgroundColor: AppColors.blueTint,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.75,
                  children: [
                    KpiStatCard(
                      title: 'Orders Placed',
                      value: '${salesman.ordersCount}',
                      icon: Icons.shopping_bag_outlined,
                      iconColor: AppColors.primary,
                      tintColor: AppColors.blueTint,
                      badgeText: '${salesman.todayOrdersCount} today',
                    ),
                    KpiStatCard(
                      title: 'Order Value',
                      value: Formatters.currency(salesman.totalOrderValue),
                      icon: Icons.currency_rupee_rounded,
                      iconColor: AppColors.green,
                      tintColor: AppColors.greenTint,
                    ),
                    KpiStatCard(
                      title: 'Payments Collected',
                      value: '${salesman.collectionsCount}',
                      icon: Icons.payments_outlined,
                      iconColor: AppColors.purple,
                      tintColor: AppColors.purpleTint,
                      badgeText: Formatters.currency(salesman.totalCollected),
                    ),
                    KpiStatCard(
                      title: 'Collection Ratio',
                      value: '${salesman.collectionRatio.toStringAsFixed(0)}%',
                      icon: Icons.percent_rounded,
                      iconColor: AppColors.cyan,
                      tintColor: AppColors.cyanTint,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _InfoRow(
                  'Last Order Placed',
                  Formatters.dateTime(salesman.lastOrderAt),
                ),
                _InfoRow(
                  'Last Payment Collected',
                  Formatters.dateTime(salesman.lastCollectionAt),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Permissions Matrix
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'App Permissions',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (salesman.permissions.isEmpty)
                  const Text(
                    'Default salesman permissions active (Create/View Orders, Collect Payments).',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: salesman.permissions.entries.map((entry) {
                      final allowed = entry.value;
                      return StatusPill(
                        label: '${_humanizePerm(entry.key)}: ${allowed ? "ON" : "OFF"}',
                        color: allowed ? AppColors.green : AppColors.textMuted,
                        backgroundColor: allowed
                            ? AppColors.greenTint
                            : AppColors.background,
                        icon: allowed
                            ? Icons.check_circle_outline
                            : Icons.block_rounded,
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Recent Orders
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recent Orders (${orders.length})',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                if (orders.isEmpty)
                  const Text(
                    'No recent orders recorded for this salesman.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  )
                else
                  ...orders.take(10).map((o) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${o.orderNumber} • ${o.customerName}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          '${Formatters.dateTime(o.createdAt)} • ${o.items.length} items',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              Formatters.currency(o.grandTotal),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              o.status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: o.isDownloaded
                                    ? AppColors.green
                                    : AppColors.amber,
                              ),
                            ),
                          ],
                        ),
                      )),
              ],
            ),
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }

  String _humanizePerm(String key) {
    return key
        .replaceFirst('can', '')
        .replaceAllMapped(RegExp(r'([A-Z])'), (m) => ' ${m.group(1)}')
        .trim();
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
