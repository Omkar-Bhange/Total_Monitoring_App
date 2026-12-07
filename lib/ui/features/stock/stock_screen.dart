import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

enum StockStatusFilter { all, inStock, lowStock, outOfStock }

class StockScreen extends StatefulWidget {
  const StockScreen({
    super.key,
    required this.snapshot,
    required this.onRefresh,
    this.onRefreshDistributor,
    this.initialDistributorId,
    this.embedded = false,
  });

  final MonitorSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String distributorId)? onRefreshDistributor;
  final String? initialDistributorId;
  final bool embedded;

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  static const int _pageSize = 30;

  final _searchController = TextEditingController();
  final _debouncer = SearchDebouncer();
  String _query = '';
  late String _selectedDistributorId;
  String _selectedCompany = 'ALL';
  StockStatusFilter _stockFilter = StockStatusFilter.all;
  int _visibleLimit = _pageSize;
  bool _isLoadingDistributor = false;
  final Set<String> _autoFetchedDistributors = {};

  @override
  void initState() {
    super.initState();
    _selectedDistributorId = widget.initialDistributorId ?? 'ALL';
    if (_selectedDistributorId != 'ALL') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeLoadDistributorProducts(_selectedDistributorId);
      });
    }
  }

  Future<void> _maybeLoadDistributorProducts(String distributorId) async {
    if (distributorId == 'ALL' || widget.onRefreshDistributor == null) return;
    if (_autoFetchedDistributors.contains(distributorId)) return;
    final hasAny =
        widget.snapshot.products.any((p) => p.distributorId == distributorId);
    if (hasAny) return;
    _autoFetchedDistributors.add(distributorId);
    if (mounted) setState(() => _isLoadingDistributor = true);
    try {
      await widget.onRefreshDistributor!(distributorId);
    } finally {
      if (mounted) setState(() => _isLoadingDistributor = false);
    }
  }

  Future<void> _handleRefresh() async {
    if (_selectedDistributorId != 'ALL' && widget.onRefreshDistributor != null) {
      if (mounted) setState(() => _isLoadingDistributor = true);
      try {
        await widget.onRefreshDistributor!(_selectedDistributorId);
      } finally {
        if (mounted) setState(() => _isLoadingDistributor = false);
      }
      return;
    }
    await widget.onRefresh();
  }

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
    final snap = widget.snapshot;

    final distProducts = _selectedDistributorId == 'ALL'
        ? snap.products
        : snap.products
            .where((p) => p.distributorId == _selectedDistributorId)
            .toList();

    final companies = <String>{
      for (final p in distProducts)
        if (p.companyName.isNotEmpty || p.sysCompCode.isNotEmpty)
          (p.companyName.isNotEmpty ? p.companyName : p.sysCompCode),
    }.toList()
      ..sort();

    final filtered = distProducts.where((p) {
      if (_selectedCompany != 'ALL') {
        final comp = p.companyName.isNotEmpty ? p.companyName : p.sysCompCode;
        if (comp != _selectedCompany) return false;
      }
      if (_query.isNotEmpty) {
        final match = p.productName.toLowerCase().contains(_query) ||
            p.sku.toLowerCase().contains(_query) ||
            p.companyName.toLowerCase().contains(_query) ||
            p.category.toLowerCase().contains(_query);
        if (!match) return false;
      }
      switch (_stockFilter) {
        case StockStatusFilter.all:
          return true;
        case StockStatusFilter.inStock:
          return p.isInStock;
        case StockStatusFilter.lowStock:
          return p.isLowStock;
        case StockStatusFilter.outOfStock:
          return p.isOutOfStock;
      }
    }).toList();

    final visibleCount = _visibleLimit.clamp(0, filtered.length);
    final hasMore = visibleCount < filtered.length;

    final totalUnits = distProducts.fold<int>(0, (s, p) => s + p.stock);
    final totalStockValue =
        distProducts.fold<double>(0, (s, p) => s + p.stockValue);
    final outCount = distProducts.where((p) => p.isOutOfStock).length;
    final lowCount = distProducts.where((p) => p.isLowStock).length;

    final selectedDist = _selectedDistributorId == 'ALL'
        ? null
        : snap.distributors
            .where((d) => d.distributorId == _selectedDistributorId)
            .firstOrNull;

    final body = RefreshIndicator(
      onRefresh: _handleRefresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (hasMore &&
              notification.metrics.pixels >=
                  notification.metrics.maxScrollExtent - 250) {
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
                  SectionCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Filter by Distributor',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: snap.distributors.any(
                                  (d) => d.distributorId == _selectedDistributorId)
                              ? _selectedDistributorId
                              : 'ALL',
                          isExpanded: true,
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 'ALL',
                              child: Text(
                                'All Distributors Combined',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...snap.distributors.map(
                              (d) => DropdownMenuItem(
                                value: d.distributorId,
                                child: Text(
                                  '${d.name} (${d.productsCount} SKUs)',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: (val) {
                            final nextId = val ?? 'ALL';
                            setState(() {
                              _selectedDistributorId = nextId;
                              _selectedCompany = 'ALL';
                              _visibleLimit = _pageSize;
                            });
                            _maybeLoadDistributorProducts(nextId);
                          },
                        ),
                        if (_isLoadingDistributor) ...[
                          const SizedBox(height: 8),
                          const LinearProgressIndicator(minHeight: 2),
                        ],
                        if (selectedDist != null) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(
                                Icons.sync_rounded,
                                size: 15,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Last Desktop Stock Update: ${Formatters.dateTime(selectedDist.lastStockUpdate)} • ${selectedDist.lastStockUpdatedBy ?? "sync"}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 1.65,
                    children: [
                      KpiStatCard(
                        title: 'Active SKUs',
                        value: Formatters.compactInt(distProducts.length),
                        icon: Icons.qr_code_2_rounded,
                        iconColor: AppColors.primary,
                        tintColor: AppColors.blueTint,
                        badgeText: '${companies.length} Cos',
                      ),
                      KpiStatCard(
                        title: 'Total Stock Units',
                        value: Formatters.compactInt(totalUnits),
                        icon: Icons.inventory_2_rounded,
                        iconColor: AppColors.green,
                        tintColor: AppColors.greenTint,
                        badgeText: Formatters.currency(totalStockValue),
                      ),
                      KpiStatCard(
                        title: 'Low Stock (1-10)',
                        value: '$lowCount',
                        icon: Icons.trending_down_rounded,
                        iconColor: AppColors.amber,
                        tintColor: AppColors.amberTint,
                        onTap: () => setState(() {
                          _stockFilter = StockStatusFilter.lowStock;
                          _visibleLimit = _pageSize;
                        }),
                      ),
                      KpiStatCard(
                        title: 'Out of Stock (0)',
                        value: '$outCount',
                        icon: Icons.remove_shopping_cart_rounded,
                        iconColor: AppColors.red,
                        tintColor: AppColors.redTint,
                        onTap: () => setState(() {
                          _stockFilter = StockStatusFilter.outOfStock;
                          _visibleLimit = _pageSize;
                        }),
                      ),
                    ],
                  ),
                  if (_selectedDistributorId == 'ALL') ...[
                    const SizedBox(height: 14),
                    const Text(
                      'Stock Freshness by Distributor',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    ...snap.distributors
                        .where((d) => d.productsCount > 0 || d.isActivelyUsing)
                        .take(5)
                        .map((d) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: SectionCard(
                                padding: const EdgeInsets.all(12),
                                onTap: () => setState(() {
                                  _selectedDistributorId = d.distributorId;
                                  _visibleLimit = _pageSize;
                                }),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            d.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Last Sync: ${Formatters.dateTime(d.lastStockUpdate)} • ${d.productsCount} SKUs',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    StatusPill(
                                      label: '${d.outOfStockCount} Out',
                                      color: d.outOfStockCount > 0
                                          ? AppColors.red
                                          : AppColors.green,
                                      backgroundColor: d.outOfStockCount > 0
                                          ? AppColors.redTint
                                          : AppColors.greenTint,
                                    ),
                                  ],
                                ),
                              ),
                            )),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Search SKU, product name, company...',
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
                          label: 'All (${distProducts.length})',
                          selected: _stockFilter == StockStatusFilter.all,
                          onTap: () => setState(() {
                            _stockFilter = StockStatusFilter.all;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'In Stock',
                          selected: _stockFilter == StockStatusFilter.inStock,
                          onTap: () => setState(() {
                            _stockFilter = StockStatusFilter.inStock;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Low ($lowCount)',
                          selected: _stockFilter == StockStatusFilter.lowStock,
                          onTap: () => setState(() {
                            _stockFilter = StockStatusFilter.lowStock;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                        const SizedBox(width: 6),
                        PillFilterChip(
                          label: 'Out ($outCount)',
                          selected:
                              _stockFilter == StockStatusFilter.outOfStock,
                          onTap: () => setState(() {
                            _stockFilter = StockStatusFilter.outOfStock;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                      ],
                    ),
                  ),
                  if (companies.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          PillFilterChip(
                            label: 'All Companies',
                            selected: _selectedCompany == 'ALL',
                            onTap: () => setState(() {
                              _selectedCompany = 'ALL';
                              _visibleLimit = _pageSize;
                            }),
                          ),
                          ...companies.take(15).map((c) => Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: PillFilterChip(
                                  label: c,
                                  selected: _selectedCompany == c,
                                  onTap: () => setState(() {
                                    _selectedCompany = c;
                                    _visibleLimit = _pageSize;
                                  }),
                                ),
                              )),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
              );
            }

            if (filtered.isEmpty) {
              return const EmptyStateView(
                icon: Icons.inventory_2_outlined,
                title: 'No Stock Items Found',
                subtitle: 'Adjust search or company/stock filters.',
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

            final p = filtered[index - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: RepaintBoundary(
                child: SectionCard(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.productName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'SKU: ${p.sku} • ${p.companyName.isNotEmpty ? p.companyName : p.sysCompCode} • ${p.distributorName}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusPill(
                            label: '${p.stock} Qty',
                            color: p.isOutOfStock
                                ? AppColors.red
                                : (p.isLowStock
                                    ? AppColors.amber
                                    : AppColors.green),
                            backgroundColor: p.isOutOfStock
                                ? AppColors.redTint
                                : (p.isLowStock
                                    ? AppColors.amberTint
                                    : AppColors.greenTint),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            'MRP: ${Formatters.currency(p.mrp, decimals: true)}  •  Rate: ${Formatters.currency(p.price, decimals: true)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${Formatters.relative(p.updatedAt)} (${p.updatedBy.isEmpty ? "sync" : p.updatedBy})',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          SubScreenHeaderBar(
            title: 'Distributor Stock Monitor',
            onRefresh: _handleRefresh,
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
