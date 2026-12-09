import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../../data/services/support_actions.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

class ErrorCenterScreen extends StatefulWidget {
  const ErrorCenterScreen({
    super.key,
    required this.snapshot,
    required this.onRefresh,
    required this.onOpenError,
    this.embedded = false,
  });

  final MonitorSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final ValueChanged<MonitorErrorRecord> onOpenError;
  final bool embedded;

  @override
  State<ErrorCenterScreen> createState() => _ErrorCenterScreenState();
}

class _ErrorCenterScreenState extends State<ErrorCenterScreen> {
  static const int _pageSize = 20;

  final _searchController = TextEditingController();
  final _debouncer = SearchDebouncer();
  String _query = '';
  ErrorCategory? _categoryFilter;
  String? _uploadTypeFilter;
  bool _activeOnly = true;
  bool _showResolved = false;
  int _visibleLimit = _pageSize;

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
    final all = widget.snapshot.errors;

    final openActive =
        all.where((e) => !e.isResolved && e.isActiveAccount).toList();
    final openDormantCount =
        all.where((e) => !e.isResolved && !e.isActiveAccount).length;
    final criticalActiveCount = openActive
        .where((e) => e.severity == ErrorSeverity.critical)
        .length;
    final orderSalesmanCount = openActive
        .where((e) =>
            e.category == ErrorCategory.orderDownload ||
            e.category == ErrorCategory.salesmanLinking)
        .length;
    final resolvedCount = all.where((e) => e.isResolved).length;

    final filtered = all.where((e) {
      if (_activeOnly && !e.isActiveAccount) return false;
      if (!_showResolved && e.isResolved) return false;
      if (_categoryFilter != null && e.category != _categoryFilter) {
        return false;
      }
      if (_uploadTypeFilter != null &&
          e.technicalContext['uploadType']?.toString() != _uploadTypeFilter) {
        return false;
      }
      if (_query.isNotEmpty) {
        final match = e.title.toLowerCase().contains(_query) ||
            e.summary.toLowerCase().contains(_query) ||
            e.distributorName.toLowerCase().contains(_query) ||
            e.distributorId.toLowerCase().contains(_query) ||
            (e.salesmanName?.toLowerCase().contains(_query) ?? false) ||
            (e.salesmanCode?.toLowerCase().contains(_query) ?? false) ||
            (e.orderNumber?.toLowerCase().contains(_query) ?? false) ||
            (e.sku?.toLowerCase().contains(_query) ?? false);
        if (!match) return false;
      }
      return true;
    }).toList();

    final visibleCount = _visibleLimit.clamp(0, filtered.length);
    final hasMore = visibleCount < filtered.length;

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
          itemCount: 1 + (filtered.isEmpty ? 1 : visibleCount + 1),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 1.15,
                    children: [
                      KpiStatCard(
                        title: 'Active Critical',
                        value: '$criticalActiveCount',
                        icon: Icons.error_outline_rounded,
                        iconColor: AppColors.red,
                        tintColor: AppColors.redTint,
                      ),
                      KpiStatCard(
                        title: 'Order / SSM',
                        value: '$orderSalesmanCount',
                        icon: Icons.badge_outlined,
                        iconColor: AppColors.amber,
                        tintColor: AppColors.amberTint,
                        onTap: () => setState(() {
                          _categoryFilter = ErrorCategory.orderDownload;
                          _visibleLimit = _pageSize;
                        }),
                      ),
                      KpiStatCard(
                        title: 'Resolved',
                        value: '$resolvedCount',
                        icon: Icons.check_circle_outline_rounded,
                        iconColor: AppColors.green,
                        tintColor: AppColors.greenTint,
                        onTap: () => setState(() {
                          _showResolved = !_showResolved;
                          _visibleLimit = _pageSize;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _activeOnly
                          ? AppColors.greenTint
                          : AppColors.amberTint,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: (_activeOnly ? AppColors.green : AppColors.amber)
                            .withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _activeOnly
                              ? Icons.verified_user_rounded
                              : Icons.filter_alt_off_rounded,
                          size: 18,
                          color:
                              _activeOnly ? AppColors.green : AppColors.amber,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _activeOnly
                                    ? 'Showing Active Accounts Only'
                                    : 'Showing All Accounts (Including Dormant)',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: _activeOnly
                                      ? AppColors.green
                                      : AppColors.amber,
                                ),
                              ),
                              Text(
                                _activeOnly
                                    ? '$openDormantCount dormant / unused account alert(s) hidden'
                                    : 'Sorted with active distributors & highest orders first',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _activeOnly,
                          onChanged: (v) => setState(() {
                            _activeOnly = v;
                            _visibleLimit = _pageSize;
                          }),
                          activeTrackColor: AppColors.green,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText:
                          'Search distributor, salesman, SKU, or error code...',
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
                  const SizedBox(height: 10),

                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        PillFilterChip(
                          label: 'All (${filtered.length})',
                          selected: _categoryFilter == null &&
                              _uploadTypeFilter == null,
                          onTap: () => setState(() {
                            _categoryFilter = null;
                            _uploadTypeFilter = null;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Product Upload',
                          selected: _uploadTypeFilter == 'product',
                          onTap: () => setState(() {
                            _categoryFilter = null;
                            _uploadTypeFilter =
                                _uploadTypeFilter == 'product' ? null : 'product';
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Stock Upload',
                          selected: _uploadTypeFilter == 'stock',
                          onTap: () => setState(() {
                            _categoryFilter = null;
                            _uploadTypeFilter =
                                _uploadTypeFilter == 'stock' ? null : 'stock';
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Party Upload',
                          selected: _uploadTypeFilter == 'party',
                          onTap: () => setState(() {
                            _categoryFilter = null;
                            _uploadTypeFilter =
                                _uploadTypeFilter == 'party' ? null : 'party';
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Order Download',
                          selected:
                              _categoryFilter == ErrorCategory.orderDownload,
                          onTap: () => setState(() {
                            _categoryFilter = ErrorCategory.orderDownload;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Desktop Sync',
                          selected:
                              _categoryFilter == ErrorCategory.desktopSync,
                          onTap: () => setState(() {
                            _categoryFilter = ErrorCategory.desktopSync;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Salesman Link',
                          selected:
                              _categoryFilter == ErrorCategory.salesmanLinking,
                          onTap: () => setState(() {
                            _categoryFilter = ErrorCategory.salesmanLinking;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Stock',
                          selected:
                              _categoryFilter == ErrorCategory.stockIntegrity,
                          onTap: () => setState(() {
                            _categoryFilter = ErrorCategory.stockIntegrity;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Show Resolved Issues',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    value: _showResolved,
                    onChanged: (v) => setState(() {
                      _showResolved = v;
                      _visibleLimit = _pageSize;
                    }),
                  ),
                  const SizedBox(height: 6),
                ],
              );
            }

            if (filtered.isEmpty) {
              return EmptyStateView(
                icon: Icons.verified_rounded,
                title: _activeOnly
                    ? 'No Active Account Errors'
                    : 'No Open Errors',
                subtitle: _activeOnly && openDormantCount > 0
                    ? 'All actively used distributors look healthy. $openDormantCount dormant account alert(s) are hidden.'
                    : 'All sync checks, order download readiness, and salesman links look clean.',
                actionLabel: 'Re-run Checks',
                onAction: widget.onRefresh,
              );
            }

            if (index == visibleCount + 1) {
              return PaginatedFooter(
                visibleCount: visibleCount,
                totalCount: filtered.length,
                hasMore: hasMore,
                onLoadMore: () => setState(() => _visibleLimit += _pageSize),
              );
            }

            final err = filtered[index - 1];
            final distPhone = widget.snapshot.distributors
                    .where((d) => d.distributorId == err.distributorId)
                    .map((d) => d.phone)
                    .firstOrNull ??
                '';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RepaintBoundary(
                child: _ErrorCard(
                  error: err,
                  distributorPhone: distPhone,
                  onTap: () => widget.onOpenError(err),
                ),
              ),
            );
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
            title: 'Error Center & Traceability',
            onRefresh: widget.onRefresh,
          ),
          Expanded(child: content),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.error,
    required this.distributorPhone,
    required this.onTap,
  });

  final MonitorErrorRecord error;
  final String distributorPhone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = _severityStyle(error.severity, error.isResolved);
    return SectionCard(
      onTap: onTap,
      borderColor: style.color.withValues(alpha: 0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    StatusPill(
                      label: error.isResolved ? 'RESOLVED' : error.code,
                      color: style.color,
                      backgroundColor: style.tint,
                      icon: style.icon,
                    ),
                    StatusPill(
                      label: error.isActiveAccount ? 'Active User' : 'Dormant',
                      color: error.isActiveAccount
                          ? AppColors.green
                          : AppColors.textMuted,
                      backgroundColor: error.isActiveAccount
                          ? AppColors.greenTint
                          : AppColors.background,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                Formatters.relative(error.detectedAt),
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            error.title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            error.summary,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),

          // Distributor & Salesman Impact Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${error.distributorName}  •  ${error.distributorTotalOrders} orders (${error.distributorTodayOrders} today)  •  Active ${Formatters.relative(error.distributorLastActiveAt)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (error.salesmanName != null || error.salesmanCode != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Salesman: ${error.salesmanName ?? "Unknown"} (${error.salesmanCode ?? "No Code"})${error.salesmanLastActiveAt != null ? " • Last active ${Formatters.relative(error.salesmanLastActiveAt)}" : ""}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (error.salesmanCode != null)
                      CopyableCodeChip(
                        code: error.salesmanCode!,
                        prefix: 'SSM:',
                        compact: true,
                      ),
                    if (error.sku != null)
                      CopyableCodeChip(
                        code: error.sku!,
                        prefix: 'SKU:',
                        compact: true,
                        backgroundColor: AppColors.amberTint,
                        foregroundColor: AppColors.amber,
                      ),
                    if (error.salesmanCode == null && error.sku == null)
                      StatusPill(
                        label:
                            'Last active: ${Formatters.relative(error.distributorLastActiveAt)}',
                        color: AppColors.amber,
                        backgroundColor: AppColors.amberTint,
                        icon: Icons.schedule_rounded,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Trace & Fix →',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (!error.isResolved && distributorPhone.isNotEmpty) ...[
            const SizedBox(height: 8),
            SupportContactButtons(
              phone: distributorPhone,
              whatsappMessage: DailyDigestBuilder.buildErrorFollowUpMessage(error),
              contactName: error.distributorName,
              compact: true,
            ),
          ],
        ],
      ),
    );
  }

  ({Color color, Color tint, IconData icon}) _severityStyle(
      ErrorSeverity severity, bool resolved) {
    if (resolved) {
      return (
        color: AppColors.green,
        tint: AppColors.greenTint,
        icon: Icons.check_circle_rounded,
      );
    }
    switch (severity) {
      case ErrorSeverity.critical:
        return (
          color: AppColors.red,
          tint: AppColors.redTint,
          icon: Icons.error_rounded,
        );
      case ErrorSeverity.warning:
        return (
          color: AppColors.amber,
          tint: AppColors.amberTint,
          icon: Icons.warning_amber_rounded,
        );
      case ErrorSeverity.info:
        return (
          color: AppColors.primary,
          tint: AppColors.blueTint,
          icon: Icons.info_outline_rounded,
        );
    }
  }
}
