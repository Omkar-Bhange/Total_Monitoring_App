import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../../data/repositories/monitor_repository.dart';
import '../../../data/services/support_actions.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

enum SalesmanOrderPeriod { day, week, month, all }

class SalesmanDetailsScreen extends StatefulWidget {
  const SalesmanDetailsScreen({
    super.key,
    required this.salesman,
    required this.snapshot,
    this.repository,
  });

  final SalesmanRecord salesman;
  final MonitorSnapshot snapshot;
  final MonitorRepository? repository;

  @override
  State<SalesmanDetailsScreen> createState() => _SalesmanDetailsScreenState();
}

class _SalesmanDetailsScreenState extends State<SalesmanDetailsScreen> {
  static const int _pageSize = 15;

  SalesmanOrderPeriod _periodFilter = SalesmanOrderPeriod.all;
  String _statusFilter = 'all';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  final _debouncer = SearchDebouncer();

  bool _isLoadingServer = false;
  bool _loadingMoreFromServer = false;
  int _serverPage = 1;
  bool _hasMoreServerPages = false;
  int _visibleLimit = _pageSize;

  @override
  void initState() {
    super.initState();
    _syncSalesmanOrders();
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncSalesmanOrders({bool forceRefresh = false}) async {
    final repo = widget.repository;
    if (repo == null) return;
    setState(() => _isLoadingServer = true);
    final res = await repo.loadOrdersForSalesman(
      widget.salesman,
      page: 1,
      limit: 100,
      forceRefresh: forceRefresh,
    );
    if (!mounted) return;
    setState(() {
      _isLoadingServer = false;
      _serverPage = 1;
      _hasMoreServerPages = !repo.isDemoMode &&
          res.hasServerToken &&
          res.fetchedFromServer &&
          res.orders.length >= 100;
    });
  }

  Future<void> _loadOlderFromServer() async {
    final repo = widget.repository;
    if (repo == null || _loadingMoreFromServer) return;
    setState(() => _loadingMoreFromServer = true);
    final nextPage = _serverPage + 1;
    final res = await repo.loadOrdersForSalesman(
      widget.salesman,
      page: nextPage,
      limit: 100,
    );
    if (!mounted) return;
    setState(() {
      _loadingMoreFromServer = false;
      if (res.newlyAdded > 0) {
        _serverPage = nextPage;
        _visibleLimit += res.newlyAdded;
        _hasMoreServerPages = res.newlyAdded >= 100;
      } else {
        _hasMoreServerPages = false;
      }
    });
    if (res.newlyAdded == 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All server orders for this salesman are loaded.'),
        ),
      );
    }
  }

  Future<void> _openLinkDistributorDialog() async {
    final repo = widget.repository;
    if (repo == null) return;
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    String? errMsg;
    var submitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text('Link ${widget.salesman.distributorName}'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enter this distributor\'s login credentials to pull full historical orders from /api/orders/salesman.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: emailCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Distributor Mobile or Email',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Icon(Icons.lock_outline_rounded, size: 18),
                  ),
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Required' : null,
                ),
                if (errMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    errMsg!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.red,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        submitting = true;
                        errMsg = null;
                      });
                      final res = await repo.linkDistributorSession(
                        emailOrPhone: emailCtrl.text.trim(),
                        password: passCtrl.text,
                      );
                      if (!dialogCtx.mounted) return;
                      if (res.success) {
                        Navigator.pop(dialogCtx);
                        await _syncSalesmanOrders(forceRefresh: true);
                      } else {
                        setDialogState(() {
                          submitting = false;
                          errMsg = res.error ?? 'Authentication failed';
                        });
                      }
                    },
              child: Text(submitting ? 'Linking...' : 'Sign In & Sync'),
            ),
          ],
        ),
      ),
    );
    emailCtrl.dispose();
    passCtrl.dispose();
  }

  List<OrderRecord> _baseSalesmanOrders(MonitorSnapshot snap) {
    final smKey = widget.salesman.salesmanCode.trim().toLowerCase();
    final smNameKey = widget.salesman.name.trim().toLowerCase();
    final distKey = widget.salesman.distributorId.trim().toLowerCase();
    final matched = snap.orders.where((o) {
      if (o.distributorId.trim().toLowerCase() != distKey) return false;
      final oSmCode = o.salesmanCode.trim().toLowerCase();
      if (smKey.isNotEmpty && oSmCode == smKey) return true;
      if (oSmCode.isEmpty &&
          smNameKey.isNotEmpty &&
          o.salesmanName.trim().toLowerCase() == smNameKey) {
        return true;
      }
      return false;
    }).toList();
    matched.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return matched;
  }

  bool _matchesPeriod(OrderRecord o, SalesmanOrderPeriod period) {
    if (period == SalesmanOrderPeriod.all) return true;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final createdLocal = o.createdAt.toLocal();
    switch (period) {
      case SalesmanOrderPeriod.day:
        return !createdLocal.isBefore(todayStart);
      case SalesmanOrderPeriod.week:
        final weekStart = todayStart.subtract(const Duration(days: 6));
        return !createdLocal.isBefore(weekStart);
      case SalesmanOrderPeriod.month:
        final monthStart = todayStart.subtract(const Duration(days: 29));
        return !createdLocal.isBefore(monthStart);
      case SalesmanOrderPeriod.all:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repository;
    final salesman = widget.salesman;

    Widget buildWithSnapshot(MonitorSnapshot snap) {
      final allSalesmanOrders = _baseSalesmanOrders(snap);
      final dayCount = allSalesmanOrders
          .where((o) => _matchesPeriod(o, SalesmanOrderPeriod.day))
          .length;
      final weekCount = allSalesmanOrders
          .where((o) => _matchesPeriod(o, SalesmanOrderPeriod.week))
          .length;
      final monthCount = allSalesmanOrders
          .where((o) => _matchesPeriod(o, SalesmanOrderPeriod.month))
          .length;

      final periodOrders = allSalesmanOrders
          .where((o) => _matchesPeriod(o, _periodFilter))
          .toList();

      final periodPendingCount =
          periodOrders.where((o) => !o.isDownloaded).length;
      final periodDownloadedCount =
          periodOrders.where((o) => o.isDownloaded).length;

      final filteredOrders = periodOrders.where((o) {
        if (_statusFilter == 'pending' && o.isDownloaded) return false;
        if (_statusFilter == 'downloaded' && !o.isDownloaded) return false;
        if (_searchQuery.isNotEmpty) {
          final hit = o.orderNumber.toLowerCase().contains(_searchQuery) ||
              o.customerName.toLowerCase().contains(_searchQuery) ||
              o.customerId.toLowerCase().contains(_searchQuery) ||
              o.areaName.toLowerCase().contains(_searchQuery);
          if (!hit) return false;
        }
        return true;
      }).toList();

      final filteredTotalValue =
          filteredOrders.fold<double>(0, (sum, o) => sum + o.grandTotal);
      final filteredPendingCount =
          filteredOrders.where((o) => !o.isDownloaded).length;
      final filteredDownloadedCount =
          filteredOrders.where((o) => o.isDownloaded).length;

      final visibleCount = _visibleLimit.clamp(0, filteredOrders.length);
      final hasMoreLocal = visibleCount < filteredOrders.length;
      final visibleOrders = filteredOrders.take(visibleCount).toList();

      final hasToken =
          snap.authenticatedDistributorTokens.containsKey(salesman.distributorId) ||
              snap.isDemoMode;

      return Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            SubScreenHeaderBar(
              title: 'Salesman Details',
              onRefresh: repo != null
                  ? () => _syncSalesmanOrders(forceRefresh: true)
                  : null,
            ),
            if (_isLoadingServer)
              const LinearProgressIndicator(minHeight: 2.5),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                children: [
                  // Desktop ERP Linking Code Hero Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF155EEF), Color(0xFF0E3F9E)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.22),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.2),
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
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    salesman.distributorName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.85),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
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
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _InfoRow(
                          'Email',
                          salesman.email.isEmpty ? '—' : salesman.email,
                        ),
                        _InfoRow(
                          'Phone',
                          salesman.phone.isEmpty ? '—' : salesman.phone,
                        ),
                        _InfoRow(
                          'Assigned Area',
                          salesman.areaAssigned.isEmpty
                              ? 'All / Unassigned'
                              : salesman.areaAssigned,
                        ),
                        _InfoRow(
                          'Added On',
                          Formatters.dateTime(salesman.createdAt),
                        ),
                        const SizedBox(height: 10),
                        SupportContactButtons(
                          phone: salesman.phone,
                          whatsappMessage:
                              DailyDigestBuilder.buildSalesmanFollowUpMessage(
                            salesman,
                          ),
                          contactName: salesman.name,
                          expand: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Regularity & Usage Analytics (IntrinsicHeight rows prevent narrow-screen overflow)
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
                            const SizedBox(width: 8),
                            Flexible(
                              child: StatusPill(
                                label: salesman.primaryUsage,
                                color: AppColors.primary,
                                backgroundColor: AppColors.blueTint,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: KpiStatCard(
                                  title: 'Orders Placed',
                                  value: '${salesman.ordersCount}',
                                  icon: Icons.shopping_bag_outlined,
                                  iconColor: AppColors.primary,
                                  tintColor: AppColors.blueTint,
                                  badgeText: '${salesman.todayOrdersCount} today',
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: KpiStatCard(
                                  title: 'Order Value',
                                  value: Formatters.currency(
                                      salesman.totalOrderValue),
                                  icon: Icons.currency_rupee_rounded,
                                  iconColor: AppColors.green,
                                  tintColor: AppColors.greenTint,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: KpiStatCard(
                                  title: 'Payments Collected',
                                  value: '${salesman.collectionsCount}',
                                  icon: Icons.payments_outlined,
                                  iconColor: AppColors.purple,
                                  tintColor: AppColors.purpleTint,
                                  badgeText: Formatters.currency(
                                      salesman.totalCollected),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: KpiStatCard(
                                  title: 'Collection Ratio',
                                  value:
                                      '${salesman.collectionRatio.toStringAsFixed(0)}%',
                                  icon: Icons.percent_rounded,
                                  iconColor: AppColors.cyan,
                                  tintColor: AppColors.cyanTint,
                                ),
                              ),
                            ],
                          ),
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
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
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
                                label:
                                    '${_humanizePerm(entry.key)}: ${allowed ? "ON" : "OFF"}',
                                color: allowed
                                    ? AppColors.green
                                    : AppColors.textMuted,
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

                  // Salesman Orders with Day / Week / Month / All + Status Filters
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Salesman Orders (${filteredOrders.length})',
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Total on server: ${salesman.ordersCount} • Loaded: ${allSalesmanOrders.length}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: hasToken ? 'Full Access' : 'Live + Cache',
                              color:
                                  hasToken ? AppColors.green : AppColors.primary,
                              backgroundColor: hasToken
                                  ? AppColors.greenTint
                                  : AppColors.blueTint,
                            ),
                            if (repo != null)
                              IconButton(
                                tooltip: 'Sync salesman orders from server',
                                onPressed: _isLoadingServer
                                    ? null
                                    : () =>
                                        _syncSalesmanOrders(forceRefresh: true),
                                icon: const Icon(
                                  Icons.sync_rounded,
                                  color: AppColors.primary,
                                ),
                              ),
                          ],
                        ),
                        if (!hasToken &&
                            salesman.ordersCount > allSalesmanOrders.length &&
                            repo != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.amberTint,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.amber.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  size: 18,
                                  color: AppColors.amber,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Showing ${allSalesmanOrders.length} of ${salesman.ordersCount} orders from open sync & search. Link distributor login for complete history.',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: _openLinkDistributorDialog,
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    backgroundColor: Colors.white,
                                  ),
                                  child: const Text(
                                    'Link',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        // Period Filter Chips: Today / Week / Month / All
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              PillFilterChip(
                                label: 'Today ($dayCount)',
                                selected:
                                    _periodFilter == SalesmanOrderPeriod.day,
                                onTap: () => setState(() {
                                  _periodFilter = SalesmanOrderPeriod.day;
                                  _visibleLimit = _pageSize;
                                }),
                              ),
                              const SizedBox(width: 6),
                              PillFilterChip(
                                label: 'Week ($weekCount)',
                                selected:
                                    _periodFilter == SalesmanOrderPeriod.week,
                                onTap: () => setState(() {
                                  _periodFilter = SalesmanOrderPeriod.week;
                                  _visibleLimit = _pageSize;
                                }),
                              ),
                              const SizedBox(width: 6),
                              PillFilterChip(
                                label: 'Month ($monthCount)',
                                selected:
                                    _periodFilter == SalesmanOrderPeriod.month,
                                onTap: () => setState(() {
                                  _periodFilter = SalesmanOrderPeriod.month;
                                  _visibleLimit = _pageSize;
                                }),
                              ),
                              const SizedBox(width: 6),
                              PillFilterChip(
                                label: 'All (${allSalesmanOrders.length})',
                                selected:
                                    _periodFilter == SalesmanOrderPeriod.all,
                                onTap: () => setState(() {
                                  _periodFilter = SalesmanOrderPeriod.all;
                                  _visibleLimit = _pageSize;
                                }),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Status Filter Chips with counts for active period
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              PillFilterChip(
                                label: 'All Status (${periodOrders.length})',
                                selected: _statusFilter == 'all',
                                onTap: () => setState(() {
                                  _statusFilter = 'all';
                                  _visibleLimit = _pageSize;
                                }),
                              ),
                              const SizedBox(width: 6),
                              PillFilterChip(
                                label: 'Pending ($periodPendingCount)',
                                selected: _statusFilter == 'pending',
                                onTap: () => setState(() {
                                  _statusFilter = 'pending';
                                  _visibleLimit = _pageSize;
                                }),
                              ),
                              const SizedBox(width: 6),
                              PillFilterChip(
                                label: 'Downloaded ($periodDownloadedCount)',
                                selected: _statusFilter == 'downloaded',
                                onTap: () => setState(() {
                                  _statusFilter = 'downloaded';
                                  _visibleLimit = _pageSize;
                                }),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Search inside salesman's orders
                        TextField(
                          controller: _searchCtrl,
                          onChanged: (v) {
                            _debouncer.run(() {
                              if (!mounted) return;
                              setState(() {
                                _searchQuery = v.trim().toLowerCase();
                                _visibleLimit = _pageSize;
                              });
                            });
                          },
                          decoration: InputDecoration(
                            hintText: 'Search party, order #, or area...',
                            isDense: true,
                            prefixIcon: const Icon(Icons.search_rounded, size: 18),
                            suffixIcon: _searchCtrl.text.isEmpty
                                ? null
                                : IconButton(
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {
                                        _searchQuery = '';
                                        _visibleLimit = _pageSize;
                                      });
                                    },
                                    icon:
                                        const Icon(Icons.close_rounded, size: 18),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Period KPI summary strip
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              _MiniMetric(
                                label: 'Filtered Value',
                                value: Formatters.currency(filteredTotalValue),
                              ),
                              Container(
                                width: 1,
                                height: 26,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                color: AppColors.border,
                              ),
                              _MiniMetric(
                                label: 'Pending',
                                value: '$filteredPendingCount',
                                valueColor: filteredPendingCount > 0
                                    ? AppColors.amber
                                    : AppColors.textPrimary,
                              ),
                              Container(
                                width: 1,
                                height: 26,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                color: AppColors.border,
                              ),
                              _MiniMetric(
                                label: 'Downloaded',
                                value: '$filteredDownloadedCount',
                                valueColor: AppColors.green,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (filteredOrders.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.receipt_long_outlined,
                                    size: 32,
                                    color: AppColors.textMuted,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    allSalesmanOrders.isEmpty
                                        ? 'No orders recorded for this salesman yet.'
                                        : 'No orders match the selected period or status filter.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else ...[
                          ...visibleOrders.map(
                            (o) => _SalesmanOrderCard(order: o),
                          ),
                          PaginatedFooter(
                            visibleCount: visibleCount,
                            totalCount: filteredOrders.length,
                            hasMore: hasMoreLocal,
                            onLoadMore: () =>
                                setState(() => _visibleLimit += _pageSize),
                          ),
                        ],
                        if (_hasMoreServerPages) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _loadingMoreFromServer
                                  ? null
                                  : _loadOlderFromServer,
                              icon: _loadingMoreFromServer
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.cloud_download_outlined,
                                      size: 16,
                                    ),
                              label: Text(
                                _loadingMoreFromServer
                                    ? 'Loading older orders...'
                                    : 'Load Older Orders from Server (Page ${_serverPage + 1})',
                              ),
                            ),
                          ),
                        ],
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

    if (repo != null) {
      return ListenableBuilder(
        listenable: repo,
        builder: (context, _) =>
            buildWithSnapshot(repo.snapshot ?? widget.snapshot),
      );
    }
    return buildWithSnapshot(widget.snapshot);
  }

  String _humanizePerm(String key) {
    return key
        .replaceFirst('can', '')
        .replaceAllMapped(RegExp(r'([A-Z])'), (m) => ' ${m.group(1)}')
        .trim();
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesmanOrderCard extends StatelessWidget {
  const _SalesmanOrderCard({required this.order});

  final OrderRecord order;

  @override
  Widget build(BuildContext context) {
    final downloaded = order.isDownloaded;
    final statusColor = downloaded ? AppColors.green : AppColors.amber;
    final statusTint = downloaded ? AppColors.greenTint : AppColors.amberTint;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: order.isExportReady
                ? AppColors.border
                : AppColors.red.withValues(alpha: 0.35),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    order.orderNumber.isEmpty ? order.id : order.orderNumber,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(
                  label: order.status.toUpperCase(),
                  color: statusColor,
                  backgroundColor: statusTint,
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  '${order.customerName}${order.customerId.isNotEmpty ? " (${order.customerId})" : ""}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 12,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${Formatters.dateTime(order.createdAt)} • ${order.items.length} item(s)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      Formatters.currency(order.grandTotal),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            children: [
              const Divider(height: 1),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  CopyableCodeChip(
                    code:
                        order.orderNumber.isEmpty ? order.id : order.orderNumber,
                    prefix: 'ORD:',
                    compact: true,
                  ),
                  StatusPill(
                    label:
                        order.isExportReady ? 'ERP Ready' : 'Export Warning',
                    color: order.isExportReady ? AppColors.green : AppColors.red,
                    backgroundColor: order.isExportReady
                        ? AppColors.greenTint
                        : AppColors.redTint,
                  ),
                  if (order.paymentMode.isNotEmpty)
                    StatusPill(
                      label: order.paymentMode.toUpperCase(),
                      color: AppColors.primary,
                      backgroundColor: AppColors.blueTint,
                    ),
                ],
              ),
              if (order.areaName.isNotEmpty ||
                  order.paidAmount > 0 ||
                  order.dueAmount > 0) ...[
                const SizedBox(height: 8),
                Text(
                  [
                    if (order.areaName.isNotEmpty) 'Area: ${order.areaName}',
                    'Paid: ${Formatters.currency(order.paidAmount)}',
                    'Due: ${Formatters.currency(order.dueAmount)}',
                  ].join(' • '),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (order.items.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: order.items
                        .map(
                          (item) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${item.productName}${item.sku.isNotEmpty ? " (${item.sku})" : ""}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'x${item.quantity}${item.freeQty > 0 ? "+${item.freeQty}F" : ""} • ${Formatters.currency(item.netAmount)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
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
