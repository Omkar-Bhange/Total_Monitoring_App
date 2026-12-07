import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../../data/repositories/monitor_repository.dart';
import '../../../data/services/support_actions.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

class LoadDetailsScreen extends StatefulWidget {
  const LoadDetailsScreen({
    super.key,
    required this.load,
    required this.snapshot,
    this.repository,
  });

  final LoadDeliveryRecord load;
  final MonitorSnapshot snapshot;
  final MonitorRepository? repository;

  @override
  State<LoadDetailsScreen> createState() => _LoadDetailsScreenState();
}

class _LoadDetailsScreenState extends State<LoadDetailsScreen> {
  static const int _pageSize = 25;

  int _sectionIndex = 0; // 0 = Bills, 1 = Reconciliation, 2 = Route Plan
  String _billFilter = 'all'; // 'all' | 'pending' | 'delivered' | 'issues'
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  final _debouncer = SearchDebouncer();
  int _visibleLimit = _pageSize;

  bool _loadingRecon = false;
  LoadReconciliationReport? _reconReport;
  bool _loadingPlan = false;
  String _planSource = '';
  List<LoadRoutePlanStop> _routeStops = const [];

  @override
  void initState() {
    super.initState();
    _loadExtras();
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  LoadDeliveryRecord _currentLoad(MonitorSnapshot snap) {
    return snap.loadDeliveries
            .where((l) => l.id == widget.load.id)
            .firstOrNull ??
        widget.load;
  }

  Future<void> _loadExtras({bool forceRefresh = false}) async {
    final repo = widget.repository;
    if (repo == null) return;
    final current = _currentLoad(repo.snapshot ?? widget.snapshot);

    setState(() => _loadingRecon = true);
    final recon = await repo.fetchLoadReconciliation(
      current,
      forceRefresh: forceRefresh,
    );
    if (mounted) {
      setState(() {
        _loadingRecon = false;
        _reconReport = recon;
      });
    }

    if (current.isAssigned) {
      setState(() => _loadingPlan = true);
      final plan = await repo.fetchLoadRoutePlan(current);
      if (mounted) {
        setState(() {
          _loadingPlan = false;
          _planSource = plan.optimizationSource;
          _routeStops = plan.stops;
        });
      }
    }
  }

  Future<void> _openAssignDialog(
    BuildContext context,
    LoadDeliveryRecord load,
    MonitorSnapshot snap,
  ) async {
    final repo = widget.repository;
    if (repo == null) return;
    final activeSalesmen = snap.salesmen
        .where((s) => s.distributorId == load.distributorId && s.isActive)
        .toList();
    if (activeSalesmen.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active salesmen found under this distributor.'),
        ),
      );
      return;
    }

    var selectedSm = activeSalesmen
        .where((s) => s.salesmanCode == load.assignedSalesmanId)
        .firstOrNull ??
        activeSalesmen.first;
    var groupingMode = load.groupingMode.isEmpty ? 'none' : load.groupingMode;
    var submitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text(
            'Assign ${load.loadCode}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${load.distributorName} • ${load.totalBills} bills (${Formatters.currency(load.totalAmount)})',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: selectedSm.salesmanCode,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Assign Salesman (SSMcode)',
                  prefixIcon: Icon(Icons.badge_outlined, size: 18),
                ),
                items: activeSalesmen
                    .map(
                      (s) => DropdownMenuItem(
                        value: s.salesmanCode,
                        child: Text(
                          '${s.name} (${s.salesmanCode})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: submitting
                    ? null
                    : (val) {
                        if (val == null) return;
                        setDialogState(() {
                          selectedSm = activeSalesmen
                              .firstWhere((s) => s.salesmanCode == val);
                        });
                      },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: groupingMode,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Bill Grouping Mode',
                  prefixIcon: Icon(Icons.layers_outlined, size: 18),
                ),
                items: const [
                  DropdownMenuItem(value: 'none', child: Text('None (Flat List)')),
                  DropdownMenuItem(value: 'route', child: Text('By Route')),
                  DropdownMenuItem(value: 'company', child: Text('By Company')),
                  DropdownMenuItem(
                    value: 'company_route',
                    child: Text('By Company + Route'),
                  ),
                ],
                onChanged: submitting
                    ? null
                    : (val) {
                        if (val != null) {
                          setDialogState(() => groupingMode = val);
                        }
                      },
              ),
            ],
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
                      setDialogState(() => submitting = true);
                      final res = await repo.assignLoadToSalesman(
                        load: load,
                        salesmanId: selectedSm.salesmanCode,
                        salesmanName: selectedSm.name,
                        groupingMode: groupingMode,
                      );
                      if (!dialogCtx.mounted) return;
                      Navigator.pop(dialogCtx);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(res.message),
                            backgroundColor:
                                res.success ? AppColors.green : AppColors.red,
                          ),
                        );
                        if (res.success) _loadExtras(forceRefresh: true);
                      }
                    },
              child: Text(submitting ? 'Saving...' : 'Assign Load'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repository;

    Widget buildBody(MonitorSnapshot snap) {
      final load = _currentLoad(snap);
      final assignedSmPhone = load.isAssigned
          ? snap.salesmen
              .where((s) =>
                  s.distributorId == load.distributorId &&
                  s.salesmanCode == load.assignedSalesmanId)
              .map((s) => s.phone)
              .firstOrNull
          : null;
      final distPhone = snap.distributors
              .where((d) => d.distributorId == load.distributorId)
              .map((d) => d.phone)
              .firstOrNull ??
          '';
      final followUpPhone =
          (assignedSmPhone != null && assignedSmPhone.isNotEmpty)
              ? assignedSmPhone
              : distPhone;
      final followUpName = load.isAssigned
          ? (load.assignedSalesmanName ?? load.assignedSalesmanId)
          : load.distributorName;

      final filteredBills = load.bills.where((b) {
        if (_billFilter == 'pending' && b.isDelivered) return false;
        if (_billFilter == 'delivered' && !b.isDelivered) return false;
        if (_billFilter == 'issues' &&
            b.hasValidGps &&
            (b.deliveryExceptionReason ?? '').isEmpty) {
          return false;
        }
        if (_searchQuery.isNotEmpty) {
          final hit = b.billNumber.toLowerCase().contains(_searchQuery) ||
              b.acName.toLowerCase().contains(_searchQuery) ||
              b.sysAcCode.toLowerCase().contains(_searchQuery) ||
              b.routeName.toLowerCase().contains(_searchQuery) ||
              b.companyName.toLowerCase().contains(_searchQuery);
          if (!hit) return false;
        }
        return true;
      }).toList();

      final issuesCount = load.bills
          .where((b) =>
              !b.hasValidGps || (b.deliveryExceptionReason ?? '').isNotEmpty)
          .length;
      final visibleCount = _visibleLimit.clamp(0, filteredBills.length);
      final hasMore = visibleCount < filteredBills.length;

      return Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            SubScreenHeaderBar(
              title: 'Load ${load.loadCode}',
              onRefresh: repo != null
                  ? () => _loadExtras(forceRefresh: true)
                  : null,
            ),
            if (_loadingRecon || _loadingPlan)
              const LinearProgressIndicator(minHeight: 2.5),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                children: [
                  // Load Hero Card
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
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'LOAD ${load.loadCode}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    load.distributorName,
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
                            StatusPill(
                              label: load.isCompleted
                                  ? 'Completed'
                                  : (load.isAssigned
                                      ? 'Assigned'
                                      : 'Unassigned'),
                              color: load.isCompleted
                                  ? AppColors.green
                                  : (load.isAssigned
                                      ? AppColors.primaryDark
                                      : AppColors.amber),
                              backgroundColor: Colors.white,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (load.isAssigned)
                              CopyableCodeChip(
                                code: load.assignedSalesmanId ?? '',
                                prefix:
                                    '${load.assignedSalesmanName ?? "Salesman"}:',
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.primaryDark,
                              )
                            else
                              StatusPill(
                                label: 'No salesman assigned yet',
                                color: Colors.white,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.18),
                              ),
                            StatusPill(
                              label: 'Grouping: ${load.groupingMode}',
                              color: Colors.white,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.18),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: load.deliveryProgress,
                            minHeight: 7,
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.22),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFF4ADE80),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${load.deliveredBills}/${load.totalBills} bills delivered • Uploaded ${Formatters.relative(load.uploadedAt)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (repo != null)
                              FilledButton.icon(
                                onPressed: () =>
                                    _openAssignDialog(context, load, snap),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppColors.primaryDark,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(
                                  Icons.person_add_alt_1_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  load.isAssigned ? 'Reassign' : 'Assign',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (followUpPhone.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => SupportActions.dialPhone(
                                  context,
                                  followUpPhone,
                                  contactName: followUpName,
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.55),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(Icons.call_outlined, size: 14),
                                label: Text(
                                  'Call ${load.isAssigned ? "Salesman" : "Distributor"}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: () => SupportActions.openWhatsApp(
                                  context,
                                  phone: followUpPhone,
                                  contactName: followUpName,
                                  message:
                                      'Hello $followUpName,\nLoad Delivery *${load.loadCode}* (${load.distributorName}): ${load.deliveredBills}/${load.totalBills} bills delivered (${Formatters.currency(load.totalAmount)}). Please update delivery & payment status.',
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF16A34A),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(Icons.chat_rounded, size: 14),
                                label: const Text(
                                  'WhatsApp Update',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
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

                  // 2x2 Summary KPIs (IntrinsicHeight)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: KpiStatCard(
                            title: 'Load Value',
                            value: Formatters.currency(load.totalAmount),
                            icon: Icons.currency_rupee_rounded,
                            iconColor: AppColors.primary,
                            tintColor: AppColors.blueTint,
                            badgeText: '${load.totalBills} bills',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: KpiStatCard(
                            title: 'Collected',
                            value: Formatters.currency(
                              _reconReport?.totalReceived ??
                                  load.collectedAmount,
                            ),
                            icon: Icons.payments_outlined,
                            iconColor: AppColors.green,
                            tintColor: AppColors.greenTint,
                            badgeText:
                                'Due ${Formatters.currency(_reconReport?.totalRemaining ?? load.remainingAmount)}',
                            badgeColor: AppColors.amber,
                            badgeBgColor: AppColors.amberTint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Segmented Control: Bills | Reconciliation | Route Plan
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        _SegmentTab(
                          label: 'Bills (${load.totalBills})',
                          selected: _sectionIndex == 0,
                          onTap: () => setState(() => _sectionIndex = 0),
                        ),
                        _SegmentTab(
                          label: 'Reconciliation',
                          selected: _sectionIndex == 1,
                          onTap: () => setState(() => _sectionIndex = 1),
                        ),
                        _SegmentTab(
                          label: 'Route (${_routeStops.length})',
                          selected: _sectionIndex == 2,
                          onTap: () => setState(() => _sectionIndex = 2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_sectionIndex == 0) ...[
                    // Bills Search + Filter Chips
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
                        hintText: 'Search bill #, party, route, company...',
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
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          PillFilterChip(
                            label: 'All (${load.totalBills})',
                            selected: _billFilter == 'all',
                            onTap: () => setState(() {
                              _billFilter = 'all';
                              _visibleLimit = _pageSize;
                            }),
                          ),
                          const SizedBox(width: 6),
                          PillFilterChip(
                            label: 'Pending (${load.pendingBills})',
                            selected: _billFilter == 'pending',
                            onTap: () => setState(() {
                              _billFilter = 'pending';
                              _visibleLimit = _pageSize;
                            }),
                          ),
                          const SizedBox(width: 6),
                          PillFilterChip(
                            label: 'Delivered (${load.deliveredBills})',
                            selected: _billFilter == 'delivered',
                            onTap: () => setState(() {
                              _billFilter = 'delivered';
                              _visibleLimit = _pageSize;
                            }),
                          ),
                          const SizedBox(width: 6),
                          PillFilterChip(
                            label: 'GPS / Issues ($issuesCount)',
                            selected: _billFilter == 'issues',
                            onTap: () => setState(() {
                              _billFilter = 'issues';
                              _visibleLimit = _pageSize;
                            }),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (filteredBills.isEmpty)
                      const SectionCard(
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 18),
                            child: Text(
                              'No load delivery bills match the current filter.',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      )
                    else ...[
                      ...visibleOrdersOrBills(filteredBills, visibleCount),
                      PaginatedFooter(
                        visibleCount: visibleCount,
                        totalCount: filteredBills.length,
                        hasMore: hasMore,
                        onLoadMore: () =>
                            setState(() => _visibleLimit += _pageSize),
                      ),
                    ],
                  ] else if (_sectionIndex == 1) ...[
                    _ReconciliationSection(
                      report: _reconReport,
                      loading: _loadingRecon,
                      onRetry: () => _loadExtras(forceRefresh: true),
                    ),
                  ] else ...[
                    _RoutePlanSection(
                      load: load,
                      stops: _routeStops,
                      source: _planSource,
                      loading: _loadingPlan,
                    ),
                  ],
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
        builder: (context, _) => buildBody(repo.snapshot ?? widget.snapshot),
      );
    }
    return buildBody(widget.snapshot);
  }

  List<Widget> visibleOrdersOrBills(
    List<LoadDeliveryBill> list,
    int count,
  ) {
    return list.take(count).map((b) => _LoadBillCard(bill: b)).toList();
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadBillCard extends StatelessWidget {
  const _LoadBillCard({required this.bill});

  final LoadDeliveryBill bill;

  @override
  Widget build(BuildContext context) {
    final delivered = bill.isDelivered;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
        padding: const EdgeInsets.all(13),
        borderColor: !bill.hasValidGps
            ? AppColors.amber.withValues(alpha: 0.45)
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  CopyableCodeChip(
                    code: bill.billNumber,
                    prefix: 'BILL:',
                    compact: true,
                  ),
                  StatusPill(
                    label: delivered ? 'DELIVERED' : 'PENDING',
                    color: delivered ? AppColors.green : AppColors.amber,
                    backgroundColor:
                        delivered ? AppColors.greenTint : AppColors.amberTint,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              bill.acName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (bill.sysAcCode.isNotEmpty)
                  StatusPill(
                    label: 'Party: ${bill.sysAcCode}',
                    color: AppColors.textSecondary,
                    backgroundColor: AppColors.background,
                  ),
                if (bill.routeName.isNotEmpty)
                  StatusPill(
                    label: bill.routeName,
                    color: AppColors.purple,
                    backgroundColor: AppColors.purpleTint,
                  ),
                if (bill.companyName.isNotEmpty)
                  StatusPill(
                    label: bill.companyName,
                    color: AppColors.primary,
                    backgroundColor: AppColors.blueTint,
                  ),
                StatusPill(
                  label: bill.hasValidGps ? 'GPS Valid' : 'Missing GPS Pin',
                  color: bill.hasValidGps ? AppColors.teal : AppColors.amber,
                  backgroundColor: bill.hasValidGps
                      ? AppColors.cyanTint
                      : AppColors.amberTint,
                  icon: bill.hasValidGps
                      ? Icons.location_on_outlined
                      : Icons.location_off_outlined,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Paid: ${Formatters.currency(bill.paidAmount)} • Due: ${Formatters.currency(bill.balanceAmount)} (${bill.paymentStatus.toUpperCase()})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  Formatters.currency(bill.billAmount),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            if (delivered && bill.deliveredAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'Delivered: ${Formatters.dateTime(bill.deliveredAt)}${bill.distanceFromStoreMeters != null ? " • ${bill.distanceFromStoreMeters!.round()}m from store" : ""}',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.green,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if ((bill.deliveryExceptionReason ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.amberTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Delivery exception: ${bill.deliveryExceptionReason}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReconciliationSection extends StatelessWidget {
  const _ReconciliationSection({
    required this.report,
    required this.loading,
    required this.onRetry,
  });

  final LoadReconciliationReport? report;
  final bool loading;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading && report == null) {
      return const SectionCard(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }
    if (report == null) {
      return SectionCard(
        child: EmptyStateView(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Reconciliation Unavailable',
          subtitle: 'Requires authenticated distributor session.',
          actionLabel: 'Retry',
          onAction: onRetry,
        ),
      );
    }

    final r = report!;
    return Column(
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Payment Mode Breakdown',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              _ModeRow('Cash Received', r.cashReceived, AppColors.green),
              _ModeRow('UPI Received', r.upiReceived, AppColors.primary),
              _ModeRow('Cheque Received', r.chequeReceived, AppColors.purple),
              _ModeRow(
                'Bank Transfer',
                r.bankTransferReceived,
                AppColors.teal,
              ),
              const Divider(height: 18),
              _ModeRow('Total Collected', r.totalReceived, AppColors.green),
              _ModeRow('Remaining Balance', r.totalRemaining, AppColors.amber),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: Row(
            children: [
              Expanded(
                child: _CountBadge('Paid', r.paidBills, AppColors.green),
              ),
              Expanded(
                child: _CountBadge('Partial', r.partialBills, AppColors.amber),
              ),
              Expanded(
                child: _CountBadge('Unpaid', r.unpaidBills, AppColors.red),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ModeRow extends StatelessWidget {
  const _ModeRow(this.label, this.amount, this.color);

  final String label;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Text(
            Formatters.currency(amount),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge(this.label, this.count, this.color);

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '$count',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _RoutePlanSection extends StatelessWidget {
  const _RoutePlanSection({
    required this.load,
    required this.stops,
    required this.source,
    required this.loading,
  });

  final LoadDeliveryRecord load;
  final List<LoadRoutePlanStop> stops;
  final String source;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (loading && stops.isEmpty) {
      return const SectionCard(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }
    if (!load.isAssigned || stops.isEmpty) {
      return SectionCard(
        child: EmptyStateView(
          icon: Icons.route_outlined,
          title: load.isAssigned
              ? 'Route Plan Not Started'
              : 'Load Not Assigned Yet',
          subtitle: load.isAssigned
              ? 'No salesman route plan saved yet on /api/load-delivery/${load.id}/plan.'
              : 'Assign a salesman to this load so they can generate their delivery route.',
        ),
      );
    }

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Optimized Delivery Stops',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
              ),
              if (source.isNotEmpty)
                StatusPill(
                  label: source.replaceAll('_', ' ').toUpperCase(),
                  color: AppColors.primary,
                  backgroundColor: AppColors.blueTint,
                ),
            ],
          ),
          const SizedBox(height: 10),
          ...stops.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: s.status == 'completed'
                        ? AppColors.greenTint
                        : AppColors.blueTint,
                    child: Text(
                      '${s.sequence}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: s.status == 'completed'
                            ? AppColors.green
                            : AppColors.primaryDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${s.billIds.join(", ")} • ${s.locationStatus == "valid" ? "GPS Valid" : "Needs Pin"}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: s.status.toUpperCase(),
                    color: s.status == 'completed'
                        ? AppColors.green
                        : AppColors.amber,
                    backgroundColor: s.status == 'completed'
                        ? AppColors.greenTint
                        : AppColors.amberTint,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
