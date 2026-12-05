import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({
    super.key,
    required this.snapshot,
    required this.onRefresh,
    required this.onProbeDownload,
    required this.onLoadMoreBackendOrders,
  });

  final MonitorSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final Future<({bool ok, int statusCode, int? byteCount, String message})>
      Function(String distributorId) onProbeDownload;
  final Future<int> Function(String distributorId, {required int nextPage})
      onLoadMoreBackendOrders;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen>
    with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 20;

  final _searchController = TextEditingController();
  final _debouncer = SearchDebouncer();
  String _query = '';
  String _selectedDistributorId = 'ALL';
  String _statusFilter = 'all';
  int _visibleLimit = _pageSize;
  final Map<String, int> _backendPageByDist = {};
  bool _loadingMoreFromBackend = false;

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

  Future<void> _loadOlderFromBackend() async {
    if (_selectedDistributorId == 'ALL' || _loadingMoreFromBackend) return;
    setState(() => _loadingMoreFromBackend = true);
    final nextPage = (_backendPageByDist[_selectedDistributorId] ?? 1) + 1;
    final added = await widget.onLoadMoreBackendOrders(
      _selectedDistributorId,
      nextPage: nextPage,
    );
    if (!mounted) return;
    setState(() {
      _loadingMoreFromBackend = false;
      if (added > 0) {
        _backendPageByDist[_selectedDistributorId] = nextPage;
        _visibleLimit += added;
      }
    });
    if (added == 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No more older orders on server')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final snap = widget.snapshot;

    final filtered = snap.orders.where((o) {
      if (_selectedDistributorId != 'ALL' &&
          o.distributorId != _selectedDistributorId) {
        return false;
      }
      if (_statusFilter == 'export_issue') {
        if (o.isExportReady) return false;
      } else if (_statusFilter != 'all') {
        if (o.status != _statusFilter) return false;
      }
      if (_query.isNotEmpty) {
        final match = o.orderNumber.toLowerCase().contains(_query) ||
            o.customerName.toLowerCase().contains(_query) ||
            o.customerId.toLowerCase().contains(_query) ||
            o.salesmanName.toLowerCase().contains(_query) ||
            o.salesmanCode.toLowerCase().contains(_query) ||
            o.distributorName.toLowerCase().contains(_query);
        if (!match) return false;
      }
      return true;
    }).toList();

    final exportWarningsCount =
        snap.orders.where((o) => !o.isExportReady).length;
    final visibleCount = _visibleLimit.clamp(0, filtered.length);
    final hasMoreLocal = visibleCount < filtered.length;
    final canFetchOlderFromServer = _selectedDistributorId != 'ALL' &&
        snap.authenticatedDistributorTokens
            .containsKey(_selectedDistributorId);

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (hasMoreLocal &&
              notification.metrics.pixels >=
                  notification.metrics.maxScrollExtent - 200) {
            setState(() => _visibleLimit += _pageSize);
          }
          return false;
        },
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText:
                          'Search order number, party name, or salesman code',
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
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedDistributorId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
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
                                  '${d.name} (${d.totalOrders})',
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
                      ),
                      if (_selectedDistributorId != 'ALL') ...[
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            final res = await widget
                                .onProbeDownload(_selectedDistributorId);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(res.message),
                                backgroundColor:
                                    res.ok ? AppColors.green : AppColors.red,
                              ),
                            );
                          },
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: const Text('Test Excel'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        PillFilterChip(
                          label: 'All (${snap.orders.length})',
                          selected: _statusFilter == 'all',
                          onTap: () => setState(() {
                            _statusFilter = 'all';
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Pending',
                          selected: _statusFilter == 'pending',
                          onTap: () => setState(() {
                            _statusFilter = 'pending';
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Downloaded',
                          selected: _statusFilter == 'downloaded',
                          onTap: () => setState(() {
                            _statusFilter = 'downloaded';
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Delivered',
                          selected: _statusFilter == 'delivered',
                          onTap: () => setState(() {
                            _statusFilter = 'delivered';
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Failed ($exportWarningsCount)',
                          selected: _statusFilter == 'export_issue',
                          onTap: () => setState(() {
                            _statusFilter = 'export_issue';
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
                      icon: Icons.receipt_long_outlined,
                      title: 'No Matching Orders',
                      subtitle:
                          'Adjust filters or sign in as a distributor to fetch full order history.',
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
                            hasMore: hasMoreLocal,
                            onLoadMore: () =>
                                setState(() => _visibleLimit += _pageSize),
                            extraActionLabel: canFetchOlderFromServer
                                ? 'Fetch Older Orders from Server'
                                : null,
                            onExtraAction: canFetchOlderFromServer
                                ? _loadOlderFromBackend
                                : null,
                            loadingExtra: _loadingMoreFromBackend,
                          );
                        }
                        final o = filtered[idx];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: RepaintBoundary(
                            child: _OrderCard(
                              order: o,
                              onTap: () => _showOrderDetailSheet(context, o),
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

  void _showOrderDetailSheet(BuildContext context, OrderRecord o) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          maxChildSize: 0.92,
          builder: (context, scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        o.orderNumber,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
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
                const SizedBox(height: 6),
                Text(
                  '${o.distributorName} • ${Formatters.dateTime(o.createdAt)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    CopyableCodeChip(
                      code: o.salesmanCode,
                      prefix: 'SSMcode:',
                      backgroundColor: o.salesmanCode.isEmpty
                          ? AppColors.red
                          : AppColors.primary,
                    ),
                    CopyableCodeChip(
                      code: o.customerId,
                      prefix: 'Party:',
                      backgroundColor: AppColors.blueTint,
                      foregroundColor: AppColors.primaryDark,
                    ),
                  ],
                ),
                if (!o.isExportReady) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.redTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Desktop ERP Export Warnings',
                          style: TextStyle(
                            color: AppColors.red,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ...o.exportWarnings.map((w) => Text(
                              '• $w',
                              style: const TextStyle(
                                color: AppColors.red,
                                fontSize: 12,
                              ),
                            )),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                const Text(
                  'Customer & Salesman',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                const SizedBox(height: 6),
                Text(
                  'Party: ${o.customerName} (${o.areaName.isEmpty ? "—" : o.areaName})',
                  style: const TextStyle(fontSize: 13),
                ),
                Text(
                  'Salesman: ${o.salesmanName.isEmpty ? "—" : o.salesmanName}',
                  style: const TextStyle(fontSize: 13),
                ),
                Text(
                  'Total: ${Formatters.currency(o.grandTotal)} • Paid: ${Formatters.currency(o.paidAmount)} • Due: ${Formatters.currency(o.dueAmount)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (o.downloadedAt != null)
                  Text(
                    'Downloaded to Desktop: ${Formatters.dateTime(o.downloadedAt)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.green,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  'Line Items (${o.items.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 8),
                ...o.items.map((item) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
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
                                Text(
                                  item.productName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  'SKU: ${item.sku.isEmpty ? "MISSING!" : item.sku} • MRP: ${item.mrp}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: item.sku.isEmpty
                                        ? AppColors.red
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Qty ${item.quantity} × ${item.rate}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                Formatters.currency(item.netAmount),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    )),
              ],
            );
          },
        );
      },
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.onTap});

  final OrderRecord order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.orderNumber,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
              StatusPill(
                label: order.status.toUpperCase(),
                color: order.isDownloaded
                    ? AppColors.green
                    : (order.status == 'cancelled'
                        ? AppColors.textMuted
                        : AppColors.amber),
                backgroundColor: order.isDownloaded
                    ? AppColors.greenTint
                    : (order.status == 'cancelled'
                        ? AppColors.background
                        : AppColors.amberTint),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${order.customerName} (${order.customerId.isEmpty ? "No Code" : order.customerId})',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
          const SizedBox(height: 2),
          Text(
            '${order.distributorName} (Distributor)',
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 13.5,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 4),
              Text(
                '${order.items.length} item(s)',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Text(
                '  |  ',
                style: TextStyle(color: AppColors.border),
              ),
              const Icon(
                Icons.calendar_today_outlined,
                size: 12.5,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  Formatters.dateTime(order.createdAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    CopyableCodeChip(
                      code: order.salesmanCode,
                      prefix: 'SSM:',
                      compact: true,
                      backgroundColor: order.salesmanCode.isEmpty
                          ? AppColors.red
                          : AppColors.primary,
                    ),
                    if (!order.isExportReady)
                      const StatusPill(
                        label: 'Export Warning',
                        color: AppColors.red,
                        backgroundColor: AppColors.redTint,
                        icon: Icons.warning_amber_rounded,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                Formatters.currency(order.grandTotal),
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
