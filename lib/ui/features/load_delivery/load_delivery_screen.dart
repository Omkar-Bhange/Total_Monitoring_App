import 'package:flutter/material.dart';
import '../../../data/models/monitor_models.dart';
import '../../../data/repositories/monitor_repository.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';
import 'load_details_screen.dart';

class LoadDeliveryScreen extends StatefulWidget {
  const LoadDeliveryScreen({
    super.key,
    required this.snapshot,
    required this.onRefresh,
    this.repository,
    this.initialDistributorId,
    this.embedded = false,
  });

  final MonitorSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final MonitorRepository? repository;
  final String? initialDistributorId;
  final bool embedded;

  @override
  State<LoadDeliveryScreen> createState() => _LoadDeliveryScreenState();
}

class _LoadDeliveryScreenState extends State<LoadDeliveryScreen>
    with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 20;

  late int _segmentIndex; // 0 = Loads & Dispatch, 1 = Distributor Usage
  String _selectedDistributorId = 'ALL';
  String _loadFilter = 'all'; // 'all' | 'unassigned' | 'assigned' | 'completed'
  String _adoptionFilter = 'all'; // 'all' | 'using' | 'not_using'
  String _query = '';
  final _searchCtrl = TextEditingController();
  final _debouncer = SearchDebouncer();
  int _visibleLimit = _pageSize;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _selectedDistributorId = widget.initialDistributorId ?? 'ALL';
    _segmentIndex = widget.snapshot.loadDeliveries.isNotEmpty ? 0 : 1;
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openLinkDialog(
    BuildContext context, {
    String? distributorName,
  }) async {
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
          title: Text(
            distributorName != null
                ? 'Link $distributorName'
                : 'Link Distributor Session',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Authenticate with this distributor\'s mobile or email to manage their Load Delivery dispatch, assignments & reconciliation.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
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
                        setState(() => _segmentIndex = 0);
                      } else {
                        setDialogState(() {
                          submitting = false;
                          errMsg = res.error ?? 'Login failed';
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

  Future<void> _openQuickAssignDialog(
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
          content: Text('No active salesmen available under this distributor.'),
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
                '${load.distributorName} • ${load.totalBills} bills',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedSm.salesmanCode,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Salesman (SSMcode)',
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
                  labelText: 'Grouping Mode',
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
                      }
                    },
              child: Text(submitting ? 'Assigning...' : 'Save Assignment'),
            ),
          ],
        ),
      ),
    );
  }

  void _openLoadDetail(
    BuildContext context,
    LoadDeliveryRecord load,
    MonitorSnapshot snap,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LoadDetailsScreen(
          load: load,
          snapshot: snap,
          repository: widget.repository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final repo = widget.repository;

    Widget buildContent(MonitorSnapshot snap) {
      final adoptions = snap.loadAdoptionSummaries;
      final usingCount = adoptions.where((a) => a.isUsingLoadDelivery).length;
      final notUsingCount = adoptions.length - usingCount;

      final totalBills =
          snap.loadDeliveries.fold<int>(0, (s, l) => s + l.totalBills);
      final deliveredBills =
          snap.loadDeliveries.fold<int>(0, (s, l) => s + l.deliveredBills);
      final totalValue =
          snap.loadDeliveries.fold<double>(0, (s, l) => s + l.totalAmount);

      final filteredLoads = snap.loadDeliveries.where((l) {
        if (_selectedDistributorId != 'ALL' &&
            l.distributorId != _selectedDistributorId) {
          return false;
        }
        if (_loadFilter == 'unassigned' && l.isAssigned) return false;
        if (_loadFilter == 'assigned' && (!l.isAssigned || l.isCompleted)) {
          return false;
        }
        if (_loadFilter == 'completed' && !l.isCompleted) return false;
        if (_query.isNotEmpty) {
          final hit = l.loadCode.toLowerCase().contains(_query) ||
              l.distributorName.toLowerCase().contains(_query) ||
              (l.assignedSalesmanName ?? '').toLowerCase().contains(_query) ||
              (l.assignedSalesmanId ?? '').toLowerCase().contains(_query) ||
              l.routes.any((r) => r.toLowerCase().contains(_query)) ||
              l.companies.any((c) => c.toLowerCase().contains(_query));
          if (!hit) return false;
        }
        return true;
      }).toList();

      final filteredAdoptions = adoptions.where((a) {
        if (_selectedDistributorId != 'ALL' &&
            a.distributorId != _selectedDistributorId) {
          return false;
        }
        if (_adoptionFilter == 'using' && !a.isUsingLoadDelivery) return false;
        if (_adoptionFilter == 'not_using' && a.isUsingLoadDelivery) {
          return false;
        }
        if (_query.isNotEmpty) {
          final hit = a.distributorName.toLowerCase().contains(_query) ||
              a.distributorId.toLowerCase().contains(_query);
          if (!hit) return false;
        }
        return true;
      }).toList();

      final activeListLength = _segmentIndex == 0
          ? filteredLoads.length
          : filteredAdoptions.length;
      final visibleCount = _visibleLimit.clamp(0, activeListLength);
      final hasMore = visibleCount < activeListLength;

      final body = RefreshIndicator(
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
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              // Top KPI Strip (2x2 IntrinsicHeight — zero overflow at 360px)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: KpiStatCard(
                        title: 'Distributors Using',
                        value: '$usingCount / ${adoptions.length}',
                        icon: Icons.local_shipping_outlined,
                        iconColor: AppColors.primary,
                        tintColor: AppColors.blueTint,
                        badgeText: 'Adoption',
                        onTap: () => setState(() {
                          _segmentIndex = 1;
                          _adoptionFilter = 'using';
                        }),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: KpiStatCard(
                        title: 'Dispatch Loads',
                        value: '${snap.totalLoadsCount}',
                        icon: Icons.inventory_2_outlined,
                        iconColor: AppColors.amber,
                        tintColor: AppColors.amberTint,
                        badgeText: '${snap.unassignedLoadsCount} unassigned',
                        badgeColor: snap.unassignedLoadsCount > 0
                            ? AppColors.amber
                            : AppColors.green,
                        badgeBgColor: snap.unassignedLoadsCount > 0
                            ? AppColors.amberTint
                            : AppColors.greenTint,
                        onTap: () => setState(() => _segmentIndex = 0),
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
                        title: 'Bills Delivered',
                        value: '$deliveredBills / $totalBills',
                        icon: Icons.check_circle_outline_rounded,
                        iconColor: AppColors.green,
                        tintColor: AppColors.greenTint,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: KpiStatCard(
                        title: 'Loaded Value',
                        value: Formatters.currency(totalValue),
                        icon: Icons.currency_rupee_rounded,
                        iconColor: AppColors.teal,
                        tintColor: AppColors.cyanTint,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Segmented Switch: Loads & Dispatch vs Distributor Usage
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    _SegmentButton(
                      label: 'Loads & Dispatch (${filteredLoads.length})',
                      selected: _segmentIndex == 0,
                      onTap: () => setState(() {
                        _segmentIndex = 0;
                        _visibleLimit = _pageSize;
                      }),
                    ),
                    _SegmentButton(
                      label: 'Distributor Usage ($usingCount)',
                      selected: _segmentIndex == 1,
                      onTap: () => setState(() {
                        _segmentIndex = 1;
                        _visibleLimit = _pageSize;
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Search & Distributor Filter
              TextField(
                controller: _searchCtrl,
                onChanged: (v) {
                  _debouncer.run(() {
                    if (!mounted) return;
                    setState(() {
                      _query = v.trim().toLowerCase();
                      _visibleLimit = _pageSize;
                    });
                  });
                },
                decoration: InputDecoration(
                  hintText: _segmentIndex == 0
                      ? 'Search load #, distributor, salesman, route...'
                      : 'Search distributor name or code...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchCtrl.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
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
                      child: Text(d.name, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() {
                  _selectedDistributorId = v ?? 'ALL';
                  _visibleLimit = _pageSize;
                }),
              ),
              const SizedBox(height: 8),

              if (_segmentIndex == 0) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      PillFilterChip(
                        label: 'All (${snap.loadDeliveries.length})',
                        selected: _loadFilter == 'all',
                        onTap: () => setState(() {
                          _loadFilter = 'all';
                          _visibleLimit = _pageSize;
                        }),
                      ),
                      const SizedBox(width: 6),
                      PillFilterChip(
                        label: 'Unassigned (${snap.unassignedLoadsCount})',
                        selected: _loadFilter == 'unassigned',
                        onTap: () => setState(() {
                          _loadFilter = 'unassigned';
                          _visibleLimit = _pageSize;
                        }),
                      ),
                      const SizedBox(width: 6),
                      PillFilterChip(
                        label: 'Assigned',
                        selected: _loadFilter == 'assigned',
                        onTap: () => setState(() {
                          _loadFilter = 'assigned';
                          _visibleLimit = _pageSize;
                        }),
                      ),
                      const SizedBox(width: 6),
                      PillFilterChip(
                        label: 'Completed',
                        selected: _loadFilter == 'completed',
                        onTap: () => setState(() {
                          _loadFilter = 'completed';
                          _visibleLimit = _pageSize;
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (filteredLoads.isEmpty)
                  SectionCard(
                    child: EmptyStateView(
                      icon: Icons.local_shipping_outlined,
                      title: 'No Dispatch Loads Loaded',
                      subtitle: snap.isDemoMode
                          ? 'Try clearing filters or selecting another distributor.'
                          : 'Loads from authenticated distributor(s) appear here. Switch to "Distributor Usage" to see which other distributors use Load Delivery, or link a distributor account.',
                      actionLabel: snap.isDemoMode ? 'Refresh' : 'Link Account',
                      onAction: snap.isDemoMode
                          ? widget.onRefresh
                          : () => _openLinkDialog(context),
                    ),
                  )
                else ...[
                  ...filteredLoads.take(visibleCount).map(
                        (load) => _LoadCard(
                          load: load,
                          canManage: repo != null &&
                              (snap.isDemoMode ||
                                  snap.authenticatedDistributorTokens
                                      .containsKey(load.distributorId)),
                          onAssign: () =>
                              _openQuickAssignDialog(context, load, snap),
                          onOpen: () => _openLoadDetail(context, load, snap),
                        ),
                      ),
                  PaginatedFooter(
                    visibleCount: visibleCount,
                    totalCount: filteredLoads.length,
                    hasMore: hasMore,
                    onLoadMore: () =>
                        setState(() => _visibleLimit += _pageSize),
                  ),
                ],
              ] else ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      PillFilterChip(
                        label: 'All (${adoptions.length})',
                        selected: _adoptionFilter == 'all',
                        onTap: () => setState(() {
                          _adoptionFilter = 'all';
                          _visibleLimit = _pageSize;
                        }),
                      ),
                      const SizedBox(width: 6),
                      PillFilterChip(
                        label: 'Using ($usingCount)',
                        selected: _adoptionFilter == 'using',
                        onTap: () => setState(() {
                          _adoptionFilter = 'using';
                          _visibleLimit = _pageSize;
                        }),
                      ),
                      const SizedBox(width: 6),
                      PillFilterChip(
                        label: 'Not Using ($notUsingCount)',
                        selected: _adoptionFilter == 'not_using',
                        onTap: () => setState(() {
                          _adoptionFilter = 'not_using';
                          _visibleLimit = _pageSize;
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (filteredAdoptions.isEmpty)
                  const SectionCard(
                    child: EmptyStateView(
                      icon: Icons.storefront_outlined,
                      title: 'No Matching Distributors',
                      subtitle: 'Adjust search or usage filter.',
                    ),
                  )
                else ...[
                  ...filteredAdoptions.take(visibleCount).map(
                        (summary) => _AdoptionCard(
                          summary: summary,
                          onViewLoads: () => setState(() {
                            _selectedDistributorId = summary.distributorId;
                            _segmentIndex = 0;
                            _visibleLimit = _pageSize;
                          }),
                          onLinkAccount: repo == null
                              ? null
                              : () => _openLinkDialog(
                                    context,
                                    distributorName: summary.distributorName,
                                  ),
                        ),
                      ),
                  PaginatedFooter(
                    visibleCount: visibleCount,
                    totalCount: filteredAdoptions.length,
                    hasMore: hasMore,
                    onLoadMore: () =>
                        setState(() => _visibleLimit += _pageSize),
                  ),
                ],
              ],
            ],
          ),
        ),
      );

      if (widget.embedded) return body;

      return Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            SubScreenHeaderBar(
              title: 'Load Delivery Monitor',
              onRefresh: widget.onRefresh,
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    if (repo != null) {
      return ListenableBuilder(
        listenable: repo,
        builder: (context, _) => buildContent(repo.snapshot ?? widget.snapshot),
      );
    }
    return buildContent(widget.snapshot);
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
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
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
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

class _LoadCard extends StatelessWidget {
  const _LoadCard({
    required this.load,
    required this.canManage,
    required this.onAssign,
    required this.onOpen,
  });

  final LoadDeliveryRecord load;
  final bool canManage;
  final VoidCallback onAssign;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final statusLabel = load.isCompleted
        ? 'Completed'
        : (load.isAssigned ? 'Assigned' : 'Unassigned');
    final statusColor = load.isCompleted
        ? AppColors.green
        : (load.isAssigned ? AppColors.primary : AppColors.amber);
    final statusTint = load.isCompleted
        ? AppColors.greenTint
        : (load.isAssigned ? AppColors.blueTint : AppColors.amberTint);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
        onTap: onOpen,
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
                    code: load.loadCode,
                    prefix: 'LOAD:',
                    compact: true,
                  ),
                  StatusPill(
                    label: statusLabel,
                    color: statusColor,
                    backgroundColor: statusTint,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              load.distributorName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusPill(
                  label: load.isAssigned
                      ? '${load.assignedSalesmanName ?? "Salesman"} (${load.assignedSalesmanId})'
                      : 'Needs Salesman Assignment',
                  color: load.isAssigned
                      ? AppColors.primaryDark
                      : AppColors.amber,
                  backgroundColor: load.isAssigned
                      ? AppColors.blueTint
                      : AppColors.amberTint,
                  icon: Icons.badge_outlined,
                ),
                StatusPill(
                  label: 'Mode: ${load.groupingMode}',
                  color: AppColors.textSecondary,
                  backgroundColor: AppColors.background,
                ),
                if (load.missingGpsCount > 0)
                  StatusPill(
                    label: '${load.missingGpsCount} missing GPS',
                    color: AppColors.amber,
                    backgroundColor: AppColors.amberTint,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: load.deliveryProgress,
                minHeight: 6,
                backgroundColor: AppColors.background,
                valueColor: AlwaysStoppedAnimation<Color>(
                  load.isCompleted ? AppColors.green : AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${load.deliveredBills}/${load.totalBills} delivered • ${Formatters.relative(load.uploadedAt)}',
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
                  Formatters.currency(load.totalAmount),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (canManage)
                    OutlinedButton.icon(
                      onPressed: onAssign,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon:
                          const Icon(Icons.person_add_alt_1_outlined, size: 15),
                      label: Text(
                        load.isAssigned ? 'Reassign' : 'Assign Salesman',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  TextButton.icon(
                    onPressed: onOpen,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: const Text(
                      'Bills & Reconcile',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdoptionCard extends StatelessWidget {
  const _AdoptionCard({
    required this.summary,
    required this.onViewLoads,
    this.onLinkAccount,
  });

  final LoadDeliveryAdoptionSummary summary;
  final VoidCallback onViewLoads;
  final VoidCallback? onLinkAccount;

  @override
  Widget build(BuildContext context) {
    final using = summary.isUsingLoadDelivery;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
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
                        summary.distributorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        summary.distributorId,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: using ? 'Using Load Delivery' : 'Not Using',
                  color: using ? AppColors.green : AppColors.textMuted,
                  backgroundColor:
                      using ? AppColors.greenTint : AppColors.background,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      'Loads',
                      summary.loadsCount > 0
                          ? '${summary.loadsCount} (${summary.unassignedLoadsCount} unassigned)'
                          : (summary.distinctLoadsFromPayments > 0
                              ? '${summary.distinctLoadsFromPayments} seen in pay'
                              : '0'),
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      'Load Payments',
                      '${summary.loadPaymentsCount} • ${Formatters.currency(summary.loadPaymentTotal)}',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    summary.lastLoadActivityAt != null
                        ? 'Last load activity: ${Formatters.relative(summary.lastLoadActivityAt)}'
                        : 'No load delivery activity detected',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (summary.hasLoadDeliveryToken && summary.loadsCount > 0)
                  FilledButton.tonalIcon(
                    onPressed: onViewLoads,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.local_shipping_outlined, size: 15),
                    label: const Text(
                      'Manage',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else if (!summary.hasLoadDeliveryToken &&
                    onLinkAccount != null)
                  OutlinedButton.icon(
                    onPressed: onLinkAccount,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.vpn_key_outlined, size: 14),
                    label: const Text(
                      'Link',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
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
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
