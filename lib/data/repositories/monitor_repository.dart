import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/monitor_models.dart';
import '../services/demo_data_provider.dart';
import '../services/monitor_api_client.dart';
import '../services/snapshot_serializer.dart';
import '../services/upload_diagnostics.dart';

class MonitorRepository extends ChangeNotifier {
  static const String _prefServerUrl = 'monitor_server_url';
  static const String _prefToken = 'monitor_session_token';
  static const String _prefUserJson = 'monitor_session_user';
  static const String _prefResolvedErrors = 'monitor_resolved_errors';
  static const String _prefDemoMode = 'monitor_demo_mode';
  static const String _prefCachedSnapshot = 'monitor_cached_snapshot_v1';

  MonitorRepository({MonitorApiClient? apiClient})
      : _apiClient = apiClient ?? MonitorApiClient();

  final MonitorApiClient _apiClient;

  MonitorSnapshot? _snapshot;
  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _isFromCache = false;
  String? _lastErrorMessage;
  String? _sessionToken;
  Map<String, dynamic>? _sessionUser;
  Set<String> _resolvedErrorIds = {};
  bool _isDemoMode = false;
  bool _isAuthenticated = false;
  final Map<String, String> _distributorTokens = {};

  MonitorSnapshot? get snapshot => _snapshot;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isFromCache => _isFromCache;
  int get cacheEntriesCount => _apiClient.cacheEntriesCount;
  String? get lastErrorMessage => _lastErrorMessage;
  String get serverUrl => _apiClient.baseUrl;
  bool get isDemoMode => _isDemoMode;
  bool get isAuthenticated => _isAuthenticated;
  Map<String, dynamic>? get sessionUser => _sessionUser;
  String? get activeDistributorId =>
      (_sessionUser?['distributor_id'] ?? _sessionUser?['distributorId'])
          ?.toString();

  bool hasDistributorToken(String distributorId) =>
      _isDemoMode || (_distributorTokens[distributorId]?.isNotEmpty ?? false);

  /// Orders stored in the current snapshot matching [salesman].
  List<OrderRecord> ordersForSalesman(SalesmanRecord salesman) {
    final snap = _snapshot;
    if (snap == null) return const [];
    final smKey = salesman.salesmanCode.trim().toLowerCase();
    final distKey = salesman.distributorId.trim().toLowerCase();
    final list = snap.orders.where((o) {
      return o.salesmanCode.trim().toLowerCase() == smKey &&
          o.distributorId.trim().toLowerCase() == distKey;
    }).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Merges live [freshOrders] into [_snapshot!.orders], replacing stale
  /// notification-archived copies when newer live status arrives.
  Future<int> _mergeLiveOrdersIntoSnapshot(
      List<OrderRecord> freshOrders) async {
    if (_snapshot == null || freshOrders.isEmpty) return 0;
    final byKey = <String, OrderRecord>{};
    for (final existing in _snapshot!.orders) {
      final key = existing.orderNumber.isNotEmpty
          ? existing.orderNumber
          : existing.id;
      if (key.isNotEmpty) byKey[key] = existing;
    }

    var changed = 0;
    for (final fresh in freshOrders) {
      final key = fresh.orderNumber.isNotEmpty ? fresh.orderNumber : fresh.id;
      if (key.isEmpty) continue;
      final prev = byKey[key];
      if (prev == null ||
          prev.status != fresh.status ||
          prev.downloadedAt != fresh.downloadedAt ||
          prev.items.length != fresh.items.length) {
        changed++;
      }
      byKey[key] = fresh;
    }

    if (changed > 0) {
      final merged = byKey.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _snapshot = _snapshot!.copyWith(orders: merged);
      await _persistSnapshotCache(_snapshot!);
      notifyListeners();
    }
    return changed;
  }

  /// Fetches live orders for [salesman] via `/api/orders/salesman/:id` when
  /// authenticated for their distributor, or falls back to open live search
  /// `/api/search/:distributorId?query=<salesmanName>` when viewing another
  /// distributor's salesman.
  Future<
      ({
        List<OrderRecord> orders,
        bool hasServerToken,
        bool fetchedFromServer,
        int newlyAdded,
      })> loadOrdersForSalesman(
    SalesmanRecord salesman, {
    int page = 1,
    int limit = 100,
    bool forceRefresh = false,
  }) async {
    if (_isDemoMode || _snapshot == null) {
      return (
        orders: ordersForSalesman(salesman),
        hasServerToken: _isDemoMode,
        fetchedFromServer: false,
        newlyAdded: 0,
      );
    }

    final token = _distributorTokens[salesman.distributorId];
    if (token == null || token.isEmpty) {
      // Unauthenticated cross-distributor path: query open `/api/search/:id`
      // by salesman name (plus first token if multi-word) to hydrate up-to-date
      // pending & downloaded orders from live MongoDB `collections.order`.
      try {
        final queries = <String>{
          if (salesman.name.trim().length >= 2) salesman.name.trim(),
          if (salesman.name.trim().contains(' ') &&
              salesman.name.trim().split(' ').first.length >= 2)
            salesman.name.trim().split(' ').first,
        };
        final liveRaw = <Map<String, dynamic>>[];
        for (final q in queries) {
          final rows = await _apiClient.searchDistributorOrders(
            salesman.distributorId,
            query: q,
            forceRefresh: forceRefresh,
          );
          liveRaw.addAll(rows);
        }
        final smKey = salesman.salesmanCode.trim().toLowerCase();
        final parsed = liveRaw
            .map((j) => OrderRecord.fromJson(
                  j,
                  distributorId: salesman.distributorId,
                  distributorName: salesman.distributorName,
                ))
            .where((o) =>
                o.salesmanCode.trim().toLowerCase() == smKey ||
                o.salesmanName.trim().toLowerCase() ==
                    salesman.name.trim().toLowerCase())
            .toList();
        final changed = await _mergeLiveOrdersIntoSnapshot(parsed);
        return (
          orders: ordersForSalesman(salesman),
          hasServerToken: false,
          fetchedFromServer: parsed.isNotEmpty,
          newlyAdded: changed,
        );
      } catch (_) {
        return (
          orders: ordersForSalesman(salesman),
          hasServerToken: false,
          fetchedFromServer: false,
          newlyAdded: 0,
        );
      }
    }

    try {
      final raw = await _apiClient.fetchOrdersForSalesman(
        salesman.salesmanCode,
        token: token,
        distributorId: salesman.distributorId,
        page: page,
        limit: limit,
        forceRefresh: forceRefresh,
      );
      final parsed = raw
          .map((j) => OrderRecord.fromJson(
                j,
                distributorId: salesman.distributorId,
                distributorName: salesman.distributorName,
              ))
          .toList();

      final changed = await _mergeLiveOrdersIntoSnapshot(parsed);

      return (
        orders: ordersForSalesman(salesman),
        hasServerToken: true,
        fetchedFromServer: true,
        newlyAdded: changed,
      );
    } catch (_) {
      return (
        orders: ordersForSalesman(salesman),
        hasServerToken: true,
        fetchedFromServer: false,
        newlyAdded: 0,
      );
    }
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_prefServerUrl);
    if (savedUrl != null && savedUrl.isNotEmpty) {
      _apiClient.setBaseUrl(savedUrl);
    }
    _sessionToken = prefs.getString(_prefToken);
    final rawUser = prefs.getString(_prefUserJson);
    if (rawUser != null && rawUser.isNotEmpty) {
      try {
        _sessionUser = Map<String, dynamic>.from(json.decode(rawUser) as Map);
        final distId = activeDistributorId;
        if (distId != null &&
            distId.isNotEmpty &&
            _sessionToken != null &&
            _sessionToken!.isNotEmpty) {
          _distributorTokens[distId] = _sessionToken!;
        }
      } catch (_) {}
    }
    _resolvedErrorIds =
        (prefs.getStringList(_prefResolvedErrors) ?? const []).toSet();
    _isDemoMode = prefs.getBool(_prefDemoMode) ?? false;

    if (_isDemoMode) {
      _isAuthenticated = true;
      _snapshot = DemoDataProvider.buildSnapshot(
        serverUrl: _apiClient.baseUrl,
        resolvedErrorIds: _resolvedErrorIds,
      );
      notifyListeners();
    } else if (_sessionToken != null && _sessionToken!.isNotEmpty) {
      _isAuthenticated = true;
      await _hydrateCachedSnapshot(prefs);
      notifyListeners();
      // Stale-while-revalidate: refresh in background
      await refreshAll();
    }
  }

  Future<void> _hydrateCachedSnapshot(SharedPreferences prefs) async {
    final cachedRaw = prefs.getString(_prefCachedSnapshot);
    if (cachedRaw == null || cachedRaw.isEmpty) return;
    try {
      final decoded = json.decode(cachedRaw);
      if (decoded is Map) {
        final hydrated = SnapshotSerializer.fromJson(
          Map<String, dynamic>.from(decoded),
          resolvedErrorIds: _resolvedErrorIds,
          tokens: Map.unmodifiable(_distributorTokens),
        );
        if (hydrated != null && hydrated.serverUrl == _apiClient.baseUrl) {
          _snapshot = hydrated;
          _isFromCache = true;
        }
      }
    } catch (_) {}
  }

  Future<void> _persistSnapshotCache(MonitorSnapshot snap) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefCachedSnapshot,
        json.encode(SnapshotSerializer.toJson(snap)),
      );
    } catch (_) {}
  }

  Future<void> setServerUrl(String url) async {
    _apiClient.setBaseUrl(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefServerUrl, _apiClient.baseUrl);
    notifyListeners();
  }

  Future<HealthResult> checkServerHealth({String? customUrl}) async {
    if (customUrl != null && customUrl.trim().isNotEmpty) {
      await setServerUrl(customUrl);
    }
    return _apiClient.checkHealth();
  }

  Future<({bool success, String? error})> loginWithBackend({
    required String emailOrPhone,
    required String password,
    String? customUrl,
  }) async {
    _isLoading = true;
    _lastErrorMessage = null;
    notifyListeners();

    try {
      if (customUrl != null && customUrl.trim().isNotEmpty) {
        await setServerUrl(customUrl);
      }
      final result = await _apiClient.login(emailOrPhone, password);
      if (!result.success || result.token == null) {
        _lastErrorMessage = result.errorMessage ?? 'Invalid credentials';
        _isLoading = false;
        notifyListeners();
        return (success: false, error: _lastErrorMessage);
      }

      _isDemoMode = false;
      _isAuthenticated = true;
      _sessionToken = result.token;
      _sessionUser = result.user;

      final distId = activeDistributorId;
      if (distId != null && distId.isNotEmpty) {
        _distributorTokens[distId] = result.token!;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDemoMode, false);
      await prefs.setString(_prefToken, result.token!);
      if (result.user != null) {
        await prefs.setString(_prefUserJson, json.encode(result.user));
      }

      _isLoading = false;
      await _hydrateCachedSnapshot(prefs);
      notifyListeners();
      // Load fresh telemetry immediately after entering MonitorShell
      await refreshAll(forceRefresh: true);
      return (success: true, error: null);
    } catch (e) {
      _lastErrorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return (success: false, error: _lastErrorMessage);
    }
  }

  /// Connects directly to open monitoring endpoints (`/api/distributors`,
  /// `/api/dashboard/stats/:id`, `/api/salesmen/:id`, `/api/products/:id`,
  /// `/api/import/sync-state`, `/api/notifications/:id`) across all distributors.
  Future<({bool success, String? error})> connectLiveMonitor({
    String? customUrl,
  }) async {
    _isLoading = true;
    _lastErrorMessage = null;
    notifyListeners();

    try {
      if (customUrl != null && customUrl.trim().isNotEmpty) {
        await setServerUrl(customUrl);
      }
      _isDemoMode = false;
      _isAuthenticated = true;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDemoMode, false);

      await _loadLiveSnapshot();
      _isLoading = false;
      notifyListeners();
      return (success: true, error: null);
    } catch (e) {
      _lastErrorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return (success: false, error: _lastErrorMessage);
    }
  }

  Future<void> enterDemoMode() async {
    _isDemoMode = true;
    _isAuthenticated = true;
    _lastErrorMessage = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDemoMode, true);
    _snapshot = DemoDataProvider.buildSnapshot(
      serverUrl: _apiClient.baseUrl,
      resolvedErrorIds: _resolvedErrorIds,
    );
    notifyListeners();
  }

  Future<void> logout() async {
    await _apiClient.logout(_sessionToken);
    _apiClient.clearCache();
    _sessionToken = null;
    _sessionUser = null;
    _distributorTokens.clear();
    _isDemoMode = false;
    _isAuthenticated = false;
    _isFromCache = false;
    _snapshot = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefToken);
    await prefs.remove(_prefUserJson);
    await prefs.remove(_prefCachedSnapshot);
    await prefs.setBool(_prefDemoMode, false);
    notifyListeners();
  }

  Future<void> refreshAll({bool forceRefresh = true}) async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    _lastErrorMessage = null;
    notifyListeners();

    try {
      if (_isDemoMode) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        _snapshot = DemoDataProvider.buildSnapshot(
          serverUrl: _apiClient.baseUrl,
          resolvedErrorIds: _resolvedErrorIds,
        );
        _isFromCache = false;
      } else {
        if (forceRefresh) {
          _apiClient.clearCache();
        }
        await _loadLiveSnapshot(forceRefresh: forceRefresh);
        _isFromCache = false;
      }
    } catch (e) {
      _lastErrorMessage = e.toString();
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  /// Loads additional paginated orders from `/api/orders/distributor/:id`
  /// when authenticated for [distributorId].
  Future<int> loadMoreOrdersForDistributor(
    String distributorId, {
    required int nextPage,
    int limit = 50,
  }) async {
    final token = _distributorTokens[distributorId];
    if (token == null || token.isEmpty || _snapshot == null) return 0;
    final distName = _snapshot!.distributors
            .where((d) => d.distributorId == distributorId)
            .map((d) => d.name)
            .firstOrNull ??
        distributorId;
    final raw = await _apiClient.fetchOrdersForDistributor(
      distributorId,
      token: token,
      page: nextPage,
      limit: limit,
    );
    if (raw.isEmpty) return 0;
    final existingIds = _snapshot!.orders.map((o) => o.orderNumber).toSet();
    final added = raw
        .map((j) => OrderRecord.fromJson(
              j,
              distributorId: distributorId,
              distributorName: distName,
            ))
        .where((o) => !existingIds.contains(o.orderNumber))
        .toList();
    if (added.isEmpty) return 0;
    final merged = [..._snapshot!.orders, ...added]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _snapshot = _snapshot!.copyWith(orders: merged);
    notifyListeners();
    return added.length;
  }

  /// Assigns a salesman & grouping mode to a Load Delivery document.
  Future<({bool success, String message})> assignLoadToSalesman({
    required LoadDeliveryRecord load,
    required String salesmanId,
    required String salesmanName,
    required String groupingMode,
  }) async {
    if (_snapshot == null) {
      return (success: false, message: 'No active telemetry snapshot');
    }

    if (_isDemoMode) {
      final now = DateTime.now();
      final updatedLoads = _snapshot!.loadDeliveries.map((l) {
        if (l.id != load.id) return l;
        return l.copyWith(
          assignedSalesmanId: salesmanId,
          assignedSalesmanName: salesmanName,
          assignedAt: now,
          assignmentStatus: 'assigned',
          groupingMode: groupingMode,
        );
      }).toList();
      _snapshot = _snapshot!.copyWith(loadDeliveries: updatedLoads);
      notifyListeners();
      return (
        success: true,
        message: 'Load ${load.loadCode} assigned to $salesmanName',
      );
    }

    final token = _distributorTokens[load.distributorId];
    if (token == null || token.isEmpty) {
      return (
        success: false,
        message: 'Distributor session token required to assign loads.',
      );
    }

    final res = await _apiClient.assignLoadDeliverySalesman(
      loadId: load.id,
      distributorId: load.distributorId,
      salesmanId: salesmanId,
      groupingMode: groupingMode,
      token: token,
    );
    if (res.success) {
      final updatedLoads = _snapshot!.loadDeliveries.map((l) {
        if (l.id != load.id) return l;
        return l.copyWith(
          assignedSalesmanId: salesmanId,
          assignedSalesmanName: salesmanName,
          assignedAt: res.assignedAt ?? DateTime.now(),
          assignmentStatus: 'assigned',
          groupingMode: groupingMode,
        );
      }).toList();
      _snapshot = _snapshot!.copyWith(loadDeliveries: updatedLoads);
      await _persistSnapshotCache(_snapshot!);
      notifyListeners();
    }
    return (success: res.success, message: res.message);
  }

  Future<LoadReconciliationReport?> fetchLoadReconciliation(
    LoadDeliveryRecord load, {
    bool forceRefresh = false,
  }) async {
    if (_isDemoMode) {
      var cash = 0.0;
      var upi = 0.0;
      var cheque = 0.0;
      for (final b in load.bills) {
        if (b.paidAmount > 0) {
          if (b.trnNo.isEven) {
            upi += b.paidAmount;
          } else {
            cash += b.paidAmount;
          }
        }
      }
      return LoadReconciliationReport(
        loadId: load.id,
        totalLoadAmount: load.totalAmount,
        totalReceived: load.collectedAmount,
        totalRemaining: load.remainingAmount,
        cashReceived: cash,
        chequeReceived: cheque,
        upiReceived: upi,
        bankTransferReceived: 0,
        totalBills: load.totalBills,
        paidBills: load.bills.where((b) => b.paymentStatus == 'paid').length,
        partialBills:
            load.bills.where((b) => b.paymentStatus == 'partial').length,
        unpaidBills:
            load.bills.where((b) => b.paymentStatus == 'unpaid').length,
        bills: load.bills,
      );
    }

    final token = _distributorTokens[load.distributorId];
    if (token == null || token.isEmpty) return null;
    final raw = await _apiClient.fetchLoadReconciliation(
      loadId: load.id,
      distributorId: load.distributorId,
      token: token,
      forceRefresh: forceRefresh,
    );
    if (raw == null) return null;
    return LoadReconciliationReport.fromJson(load.id, raw);
  }

  Future<({String optimizationSource, List<LoadRoutePlanStop> stops})>
      fetchLoadRoutePlan(LoadDeliveryRecord load) async {
    if (_isDemoMode) {
      if (!load.isAssigned) {
        return (optimizationSource: '', stops: const <LoadRoutePlanStop>[]);
      }
      final stops = <LoadRoutePlanStop>[];
      for (var i = 0; i < load.bills.length; i++) {
        final b = load.bills[i];
        stops.add(
          LoadRoutePlanStop(
            sequence: i + 1,
            customerId: b.sysAcCode,
            name: b.acName,
            latitude: double.tryParse(b.geoLatitude),
            longitude: double.tryParse(b.geoLongitude),
            locationStatus: b.hasValidGps ? 'valid' : 'needs_correction',
            status: b.isDelivered ? 'completed' : 'pending',
            billIds: [b.billNumber],
          ),
        );
      }
      return (optimizationSource: 'coordinate_distance', stops: stops);
    }

    final token = _distributorTokens[load.distributorId];
    final smId = load.assignedSalesmanId ?? '';
    if (token == null || token.isEmpty || smId.isEmpty) {
      return (optimizationSource: '', stops: const <LoadRoutePlanStop>[]);
    }
    final res = await _apiClient.fetchLoadRoutePlan(
      loadId: load.id,
      distributorId: load.distributorId,
      salesmanId: smId,
      token: token,
    );
    return (
      optimizationSource: res.optimizationSource,
      stops: res.stops.map(LoadRoutePlanStop.fromJson).toList(),
    );
  }

  Future<void> toggleErrorResolved(String errorId) async {
    if (_resolvedErrorIds.contains(errorId)) {
      _resolvedErrorIds.remove(errorId);
    } else {
      _resolvedErrorIds.add(errorId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefResolvedErrors,
      _resolvedErrorIds.toList(),
    );

    if (_snapshot != null) {
      final updatedErrors = _snapshot!.errors
          .map((e) => e.copyWith(isResolved: _resolvedErrorIds.contains(e.id)))
          .toList();
      _snapshot = _snapshot!.copyWith(errors: updatedErrors);
      notifyListeners();
    }
  }

  Future<({bool ok, int statusCode, int? byteCount, String message})>
      probeOrderDownload(String distributorId) async {
    if (_isDemoMode) {
      if (distributorId == 'DIST-1012') {
        return (
          ok: false,
          statusCode: 409,
          byteCount: null,
          message:
              'Export warning: Order ORD1796320045 has blank SSMcode (salesman_id) and blank SKU.',
        );
      }
      return (
        ok: true,
        statusCode: 200,
        byteCount: 18432,
        message: 'Excel export ready (18,432 bytes, all SSMcodes mapped)',
      );
    }

    final token = _distributorTokens[distributorId];
    final res = await _apiClient.probeOrderDownload(
      distributorId,
      token: token,
    );
    await refreshAll();
    return res;
  }

  Future<({bool success, String? error})> linkDistributorSession({
    required String emailOrPhone,
    required String password,
  }) async {
    final result = await _apiClient.login(emailOrPhone, password);
    if (!result.success || result.token == null) {
      return (success: false, error: result.errorMessage ?? 'Login failed');
    }
    final distId =
        (result.user?['distributor_id'] ?? result.user?['distributorId'] ?? '')
            .toString();
    if (distId.isNotEmpty) {
      _distributorTokens[distId] = result.token!;
    }
    await refreshAll();
    return (success: true, error: null);
  }

  Future<void> _loadLiveSnapshot({bool forceRefresh = false}) async {
    final health = await _apiClient.checkHealth();
    final rawDistributors =
        await _apiClient.fetchDistributors(forceRefresh: forceRefresh);
    final baseDistributors =
        rawDistributors.map(DistributorRecord.fromJson).toList();

    final enrichedDistributors = <DistributorRecord>[];
    final allSalesmen = <SalesmanRecord>[];
    final allOrders = <OrderRecord>[];
    final allProducts = <ProductStockRecord>[];
    final allActivities = <ActivityEvent>[];
    final allSyncSummaries = <SyncDistributorSummary>[];
    final detectedErrors = <MonitorErrorRecord>[];
    final allLoadDeliveries = <LoadDeliveryRecord>[];
    final allLoadAdoptions = <LoadDeliveryAdoptionSummary>[];

    // Fetch per-distributor telemetry in batches of 6 for high throughput
    const batchSize = 6;
    for (var i = 0; i < baseDistributors.length; i += batchSize) {
      final slice = baseDistributors.sublist(
        i,
        (i + batchSize).clamp(0, baseDistributors.length),
      );
      final results = await Future.wait(
        slice.map(
          (dist) => _fetchDistributorBundle(dist, forceRefresh: forceRefresh),
        ),
      );
      for (final bundle in results) {
        enrichedDistributors.add(bundle.distributor);
        allSalesmen.addAll(bundle.salesmen);
        allOrders.addAll(bundle.orders);
        allProducts.addAll(bundle.products);
        allActivities.addAll(bundle.activities);
        allSyncSummaries.add(bundle.syncSummary);
        detectedErrors.addAll(bundle.errors);
        allLoadDeliveries.addAll(bundle.loadDeliveries);
        allLoadAdoptions.add(bundle.loadAdoption);
      }
    }

    // Add captured live API call failures to Error Center
    for (final failure in _apiClient.recentFailures) {
      final errId = 'err_api_${failure.id}';
      detectedErrors.add(
        MonitorErrorRecord(
          id: errId,
          code: 'ERR-API-${failure.statusCode ?? 'NET'}',
          title: 'Backend API Failure (${failure.method})',
          summary: failure.message,
          severity: (failure.statusCode == 401 ||
                  failure.statusCode == 403 ||
                  (failure.statusCode ?? 500) >= 500)
              ? ErrorSeverity.critical
              : ErrorSeverity.warning,
          category: failure.endpoint.contains('/orders/download')
              ? ErrorCategory.orderDownload
              : ErrorCategory.apiNetwork,
          detectedAt: failure.timestamp,
          distributorId: failure.distributorId ?? 'SYSTEM',
          distributorName: enrichedDistributors
                  .where((d) => d.distributorId == failure.distributorId)
                  .map((d) => d.name)
                  .firstOrNull ??
              'System / Backend',
          endpoint: failure.endpoint,
          httpStatus: failure.statusCode,
          rootCause: failure.statusCode == 401
              ? 'Protected endpoint requires a valid distributor Bearer token from POST /api/login.'
              : failure.statusCode == 403
                  ? 'Authenticated user does not belong to the requested distributor tenant.'
                  : 'Request to ${failure.endpoint} failed with ${failure.message}.',
          resolutionSteps: [
            if (failure.statusCode == 401 || failure.statusCode == 403)
              'Sign in with the target distributor account in Login or Orders -> Link Distributor Session.'
            else
              'Check backend server logs and MongoDB connectivity.',
            'Retry the operation once verified.',
          ],
          technicalContext: {
            'endpoint': failure.endpoint,
            'method': failure.method,
            'statusCode': failure.statusCode,
            'responseBody': failure.responseBody,
          },
        ),
      );
    }

    allOrders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    allActivities.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    // Sort distributors: actively using first, then by todayOrders, totalOrders, lastActivityAt
    enrichedDistributors.sort((a, b) {
      final tierCmp = a.usageTier.index.compareTo(b.usageTier.index);
      if (tierCmp != 0) return tierCmp;
      final todayCmp = b.todayOrders.compareTo(a.todayOrders);
      if (todayCmp != 0) return todayCmp;
      final ordCmp = b.totalOrders.compareTo(a.totalOrders);
      if (ordCmp != 0) return ordCmp;
      final aLast = a.lastActivityAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bLast = b.lastActivityAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bLast.compareTo(aLast);
    });

    // Sort errors: active accounts first, then severity, then order volume, then recency
    detectedErrors.sort((a, b) {
      final tierCmp =
          a.distributorUsageTier.index.compareTo(b.distributorUsageTier.index);
      if (tierCmp != 0) return tierCmp;
      final sevCmp = a.severity.index.compareTo(b.severity.index);
      if (sevCmp != 0) return sevCmp;
      final ordCmp =
          b.distributorTotalOrders.compareTo(a.distributorTotalOrders);
      if (ordCmp != 0) return ordCmp;
      return b.detectedAt.compareTo(a.detectedAt);
    });

    final finalErrors = detectedErrors
        .map((e) => e.copyWith(isResolved: _resolvedErrorIds.contains(e.id)))
        .toList();

    final distOrder = {
      for (var i = 0; i < enrichedDistributors.length; i++)
        enrichedDistributors[i].distributorId: i,
    };
    allSyncSummaries.sort((a, b) => (distOrder[a.distributorId] ?? 9999)
        .compareTo(distOrder[b.distributorId] ?? 9999));

    allLoadDeliveries.sort((a, b) {
      final aDt = a.uploadedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDt = b.uploadedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final dtCmp = bDt.compareTo(aDt);
      if (dtCmp != 0) return dtCmp;
      return b.loadNo.compareTo(a.loadNo);
    });

    allLoadAdoptions.sort((a, b) {
      if (a.isUsingLoadDelivery != b.isUsingLoadDelivery) {
        return a.isUsingLoadDelivery ? -1 : 1;
      }
      if (a.loadsCount != b.loadsCount) {
        return b.loadsCount.compareTo(a.loadsCount);
      }
      if (a.loadPaymentsCount != b.loadPaymentsCount) {
        return b.loadPaymentsCount.compareTo(a.loadPaymentsCount);
      }
      return (distOrder[a.distributorId] ?? 9999)
          .compareTo(distOrder[b.distributorId] ?? 9999);
    });

    final snap = MonitorSnapshot(
      isDemoMode: false,
      backendHealthy: health.healthy,
      healthLatencyMs: health.latencyMs,
      serverUrl: _apiClient.baseUrl,
      fetchedAt: DateTime.now(),
      distributors: enrichedDistributors,
      salesmen: allSalesmen,
      orders: allOrders,
      products: allProducts,
      activities: allActivities.take(150).toList(),
      syncSummaries: allSyncSummaries,
      errors: finalErrors,
      loadDeliveries: allLoadDeliveries,
      loadAdoptionSummaries: allLoadAdoptions,
      authenticatedDistributorTokens: Map.unmodifiable(_distributorTokens),
    );
    _snapshot = snap;
    await _persistSnapshotCache(snap);
  }

  Future<_DistributorBundle> _fetchDistributorBundle(
    DistributorRecord dist, {
    bool forceRefresh = false,
  }) async {
    final distId = dist.distributorId;
    final token = _distributorTokens[distId];

    final statsFuture = _safe(
        () => _apiClient.fetchDashboardStats(distId, forceRefresh: forceRefresh),
        fallback: const <String, dynamic>{});
    final salesmenFuture = _safe(
        () => _apiClient.fetchSalesmen(distId, forceRefresh: forceRefresh),
        fallback: const <Map<String, dynamic>>[]);
    final productsFuture = _safe<List<Map<String, dynamic>>?>(
        () => _apiClient.fetchProducts(distId, forceRefresh: forceRefresh),
        fallback: null);
    final customersFuture = _safe<List<Map<String, dynamic>>?>(
        () => _apiClient.fetchCustomers(distId, forceRefresh: forceRefresh),
        fallback: null);
    final notificationsFuture = _safe(
        () => _apiClient.fetchNotifications(distId, forceRefresh: forceRefresh),
        fallback: const <Map<String, dynamic>>[]);
    final collectionsFuture = _safe(
        () => _apiClient.fetchCollectionHistory(distId,
            forceRefresh: forceRefresh),
        fallback: const <String, dynamic>{});
    final fullOrdersFuture = (token != null && token.isNotEmpty)
        ? _safe(
            () => _apiClient.fetchOrdersForDistributor(
              distId,
              token: token,
              page: 1,
              limit: 100,
              forceRefresh: forceRefresh,
            ),
            fallback: const <Map<String, dynamic>>[],
          )
        : Future.value(const <Map<String, dynamic>>[]);
    final paymentsFuture = _safe(
        () => _apiClient.fetchPayments(distId, forceRefresh: forceRefresh),
        fallback: const <Map<String, dynamic>>[]);
    final loadsFuture = (token != null && token.isNotEmpty)
        ? _safe(
            () => _apiClient.fetchLoadDeliveries(
              distId,
              token: token,
              forceRefresh: forceRefresh,
            ),
            fallback: const <Map<String, dynamic>>[],
          )
        : Future.value(const <Map<String, dynamic>>[]);

    final stats = await statsFuture;
    final rawSalesmen = await salesmenFuture;
    final rawProducts = await productsFuture;
    final rawCustomers = await customersFuture;
    final rawNotifications = await notificationsFuture;
    final collectionData = await collectionsFuture;
    final rawFullOrders = await fullOrdersFuture;
    final rawPayments = await paymentsFuture;
    final rawLoads = await loadsFuture;

    // Validate product sync-state locally from rawProducts (mirrors server.js
    // /api/import/sync-state checks without triggering 409 console noise).
    final productSync = rawProducts != null
        ? _validateProductSyncLocally(rawProducts)
        : const SyncStateResult(ok: true, statusCode: 200);
    const customerSync = SyncStateResult(ok: true, statusCode: 200);

    final summary = stats['summary'] is Map
        ? Map<String, dynamic>.from(stats['summary'] as Map)
        : const <String, dynamic>{};

    // Parse live orders first (authenticated full orders, else stats.recent_orders)
    final rawOrderList = rawFullOrders.isNotEmpty
        ? rawFullOrders
        : (stats['recent_orders'] is List
            ? (stats['recent_orders'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : <Map<String, dynamic>>[]);

    final orderMap = <String, OrderRecord>{};
    for (final j in rawOrderList) {
      final parsed = OrderRecord.fromJson(
        j,
        distributorId: distId,
        distributorName: dist.name,
      );
      final key = parsed.orderNumber.isNotEmpty ? parsed.orderNumber : parsed.id;
      if (key.isNotEmpty) orderMap[key] = parsed;
    }

    // Supplement with embedded `order_data` from open notifications endpoint so
    // salesmen across all distributors retain historical order visibility even
    // when `/api/orders/distributor/:id` is tenant-locked.
    for (final n in rawNotifications) {
      final od = n['order_data'];
      if (od is Map) {
        final parsed = OrderRecord.fromJson(
          Map<String, dynamic>.from(od),
          distributorId: distId,
          distributorName: dist.name,
        );
        final key =
            parsed.orderNumber.isNotEmpty ? parsed.orderNumber : parsed.id;
        if (key.isNotEmpty && !orderMap.containsKey(key)) {
          orderMap[key] = parsed;
        }
      }
    }

    final orders = orderMap.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    // Parse products & compute stock + latest desktop stock update.
    // If product fetch timed out/failed (null), preserve previously cached
    // products for this distributor instead of wiping them to 0.
    final products = rawProducts != null
        ? rawProducts
            .map((j) => ProductStockRecord.fromJson(
                  j,
                  distributorId: distId,
                  distributorName: dist.name,
                ))
            .toList()
        : (_snapshot?.products
                .where((p) => p.distributorId == distId)
                .toList() ??
            const <ProductStockRecord>[]);

    DateTime? latestStockUpdate;
    String? latestStockUpdatedBy;
    var lowStockCount = 0;
    var outOfStockCount = 0;

    for (final p in products) {
      if (p.isOutOfStock) {
        outOfStockCount++;
      } else if (p.isLowStock) {
        lowStockCount++;
      }
      final uAt = p.updatedAt ?? p.createdAt;
      if (uAt != null &&
          (latestStockUpdate == null || uAt.isAfter(latestStockUpdate))) {
        latestStockUpdate = uAt;
        latestStockUpdatedBy = p.updatedBy.isNotEmpty ? p.updatedBy : 'sync';
      }
    }

    final latestBatchCount = latestStockUpdate == null
        ? 0
        : products.where((p) {
            final uAt = p.updatedAt ?? p.createdAt;
            return uAt != null &&
                latestStockUpdate!.difference(uAt).abs().inMinutes <= 15;
          }).length;

    // Build salesman performance lookup from dashboard/stats & collection-history
    final perfMap = <String, Map<String, dynamic>>{};
    if (stats['salesman_performance'] is List) {
      for (final row in (stats['salesman_performance'] as List)) {
        if (row is Map && row['salesman_id'] != null) {
          perfMap[row['salesman_id'].toString().trim().toUpperCase()] =
              Map<String, dynamic>.from(row);
        }
      }
    }
    final colSummaryMap = <String, Map<String, dynamic>>{};
    if (collectionData['salesman_summary'] is List) {
      for (final row in (collectionData['salesman_summary'] as List)) {
        if (row is Map && row['salesman_id'] != null) {
          colSummaryMap[row['salesman_id'].toString().trim().toUpperCase()] =
              Map<String, dynamic>.from(row);
        }
      }
    }

    // Last order per salesman from loaded orders
    final lastOrderBySm = <String, DateTime>{};
    final todayOrdersBySm = <String, int>{};
    final now = DateTime.now();
    for (final ord in orders) {
      final smKey = ord.salesmanCode.trim().toUpperCase();
      if (smKey.isEmpty) continue;
      final existing = lastOrderBySm[smKey];
      if (existing == null || ord.createdAt.isAfter(existing)) {
        lastOrderBySm[smKey] = ord.createdAt;
      }
      if (ord.createdAt.year == now.year &&
          ord.createdAt.month == now.month &&
          ord.createdAt.day == now.day) {
        todayOrdersBySm[smKey] = (todayOrdersBySm[smKey] ?? 0) + 1;
      }
    }

    final salesmen = <SalesmanRecord>[];
    for (final rawSm in rawSalesmen) {
      var sm = SalesmanRecord.fromJson(
        rawSm,
        distributorId: distId,
        distributorName: dist.name,
      );
      final smKey = sm.salesmanCode.trim().toUpperCase();
      final perf = perfMap[smKey];
      final col = colSummaryMap[smKey];
      final ordersCount = parseInt(perf?['orders_count']);
      final totalSales = parseDouble(perf?['total_sales']);
      final collectionsCount =
          parseInt(perf?['collections_count'] ?? col?['count']);
      final totalCollected =
          parseDouble(perf?['total_collection'] ?? col?['total_collected']);
      final ratio = parseDouble(perf?['collection_ratio']);
      final lastOrderAt = lastOrderBySm[smKey];
      final lastCollectionAt = parseFlexDate(col?['last_collection']);

      final latestActivity = [lastOrderAt, lastCollectionAt]
          .whereType<DateTime>()
          .fold<DateTime?>(
              null, (a, b) => a == null || b.isAfter(a) ? b : a);

      SalesmanRegularity regularity;
      double score;
      if (!sm.isActive) {
        regularity = SalesmanRegularity.inactive;
        score = 0;
      } else if (latestActivity != null &&
          now.difference(latestActivity).inDays <= 2) {
        regularity = SalesmanRegularity.regular;
        score = 0.85 + (ordersCount > 10 ? 0.15 : ordersCount * 0.015);
      } else if (ordersCount > 0 || collectionsCount > 0) {
        regularity = SalesmanRegularity.occasional;
        score = 0.45 + (ordersCount > 5 ? 0.15 : 0.05);
      } else {
        regularity = SalesmanRegularity.idle;
        score = 0.08;
      }

      String primaryUsage;
      if (!sm.isActive) {
        primaryUsage = 'Deactivated';
      } else if (ordersCount > 0 && collectionsCount > 0) {
        primaryUsage = 'Orders & Collections';
      } else if (ordersCount > 0) {
        primaryUsage = 'Order Taking';
      } else if (collectionsCount > 0) {
        primaryUsage = 'Collections Only';
      } else {
        primaryUsage = 'New — Needs ERP Linking';
      }

      sm = sm.copyWith(
        ordersCount: ordersCount,
        todayOrdersCount: todayOrdersBySm[sm.salesmanCode] ?? 0,
        totalOrderValue: totalSales,
        collectionsCount: collectionsCount,
        totalCollected: totalCollected,
        collectionRatio: ratio,
        lastOrderAt: lastOrderAt,
        lastCollectionAt: lastCollectionAt,
        primaryUsage: primaryUsage,
        regularity: regularity,
        usageScore: score.clamp(0.0, 1.0),
      );
      salesmen.add(sm);
    }

    // Orders by status
    final rawStatusMap = stats['orders_by_status'];
    final ordersByStatus = <String, int>{};
    if (rawStatusMap is Map) {
      for (final entry in rawStatusMap.entries) {
        ordersByStatus[entry.key.toString()] = parseInt(entry.value);
      }
    }

    final pendingCount = ordersByStatus['pending'] ??
        orders.where((o) => o.status == 'pending').length;
    final downloadedCount = ordersByStatus['downloaded'] ??
        orders.where((o) => o.isDownloaded).length;

    DateTime? lastOrderAt;
    DateTime? lastDownloadAt;
    for (final o in orders) {
      if (lastOrderAt == null || o.createdAt.isAfter(lastOrderAt)) {
        lastOrderAt = o.createdAt;
      }
      if (o.downloadedAt != null &&
          (lastDownloadAt == null || o.downloadedAt!.isAfter(lastDownloadAt))) {
        lastDownloadAt = o.downloadedAt;
      }
    }

    DateTime? lastCollectionAt;
    if (stats['recent_collections'] is List) {
      for (final c in (stats['recent_collections'] as List)) {
        if (c is Map) {
          final dt = parseFlexDate(c['collection_date'] ?? c['created_at']);
          if (dt != null &&
              (lastCollectionAt == null || dt.isAfter(lastCollectionAt))) {
            lastCollectionAt = dt;
          }
        }
      }
    }

    DateTime? lastNotificationAt;
    for (final n in rawNotifications) {
      final dt = parseFlexDate(n['createdAt']);
      if (dt != null &&
          (lastNotificationAt == null || dt.isAfter(lastNotificationAt))) {
        lastNotificationAt = dt;
      }
    }

    // Build activities
    final activities = <ActivityEvent>[];
    if (latestStockUpdate != null) {
      activities.add(
        ActivityEvent(
          id: 'act_stk_$distId',
          kind: ActivityKind.stockUpdate,
          title: '${dist.name} updated stock',
          subtitle:
              '$latestBatchCount SKU(s) • UpdatedBy: ${latestStockUpdatedBy ?? 'sync'}',
          distributorId: distId,
          distributorName: dist.name,
          timestamp: latestStockUpdate,
          badgeLabel: 'Stock Update',
        ),
      );
    }

    for (final n in rawNotifications.take(15)) {
      final type = (n['type'] ?? '').toString();
      final ts = parseFlexDate(n['createdAt']) ?? now;
      final kind = type == 'payment_collected'
          ? ActivityKind.paymentCollected
          : ActivityKind.newOrder;
      activities.add(
        ActivityEvent(
          id: 'notif_${n['_id'] ?? ts.microsecondsSinceEpoch}',
          kind: kind,
          title: (n['message'] ?? 'Order activity').toString(),
          subtitle:
              '${n['customer_name'] ?? ''} • Order #${n['order_number'] ?? ''}',
          distributorId: distId,
          distributorName: dist.name,
          timestamp: ts,
          badgeLabel: kind == ActivityKind.paymentCollected
              ? 'Collection'
              : 'Order',
        ),
      );
    }

    DateTime? latestCustomerUpdate;
    if (rawCustomers != null) {
      for (final c in rawCustomers) {
        final dt = parseFlexDate(c['updated_at'] ?? c['created_at']);
        if (dt != null &&
            (latestCustomerUpdate == null || dt.isAfter(latestCustomerUpdate))) {
          latestCustomerUpdate = dt;
        }
      }
    }

    final enrichedBase = dist.copyWith(
      salesmenCount: parseInt(summary['total_salesmen'], salesmen.length),
      activeSalesmenCount: salesmen
          .where((s) =>
              s.isActive && s.regularity != SalesmanRegularity.idle)
          .length,
      customersCount: parseInt(
        summary['total_customers'],
        rawCustomers?.length ?? customerSync.records.length,
      ),
      productsCount: parseInt(summary['total_products'], products.length),
      lowStockCount: lowStockCount,
      outOfStockCount: outOfStockCount,
      totalOrders: parseInt(summary['total_orders'], orders.length),
      todayOrders: parseInt(summary['today_orders']),
      pendingOrders: pendingCount,
      downloadedOrders: downloadedCount,
      totalOrderValue: parseDouble(summary['total_order_value']),
      totalCollected: parseDouble(summary['total_collected']),
      totalOutstanding: parseDouble(summary['total_outstanding']),
      ordersByStatus: ordersByStatus,
      lastStockUpdate: latestStockUpdate,
      lastStockUpdatedBy: latestStockUpdatedBy,
      lastCustomerSync: latestCustomerUpdate,
      lastOrderAt: lastOrderAt,
      lastOrderDownloadAt: lastDownloadAt,
      lastCollectionAt: lastCollectionAt,
      lastNotificationAt: lastNotificationAt,
    );

    final salesmanByCode = {
      for (final s in salesmen) s.salesmanCode: s,
    };

    // Automatic Diagnostics -> Errors enriched with Distributor & Salesman activity context
    final errors = <MonitorErrorRecord>[];
    if (!productSync.ok) {
      final errId = 'err_prod_sync_$distId';
      errors.add(
        MonitorErrorRecord(
          id: errId,
          code: 'ERR-SYNC-${productSync.statusCode}',
          title: 'Product / Stock Sync Blocker (${dist.name})',
          summary: productSync.error ?? 'Product sync-state check failed',
          severity: ErrorSeverity.critical,
          category: ErrorCategory.desktopSync,
          detectedAt: enrichedBase.lastActivityAt ?? now,
          distributorId: distId,
          distributorName: dist.name,
          distributorUsageTier: enrichedBase.usageTier,
          distributorTotalOrders: enrichedBase.totalOrders,
          distributorTodayOrders: enrichedBase.todayOrders,
          distributorActiveSalesmen: enrichedBase.activeSalesmenCount,
          distributorLastActiveAt: enrichedBase.lastActivityAt,
          sku: productSync.code,
          endpoint:
              '/api/import/sync-state?distributorId=$distId&type=products',
          httpStatus: productSync.statusCode,
          rootCause:
              'Desktop ERP incremental sync validates every product in mas_product via /api/import/sync-state. Missing SKU, missing sysCompCode, duplicate SKU/MRP, or invalid stock causes a 409 abort.',
          resolutionSteps: [
            if (productSync.code != null)
              'Search for SKU "${productSync.code}" in Stock screen for ${dist.name}.',
            'Ensure every active product has valid SKU (Code_MRP), sysCompCode, and numeric stock.',
            'Re-run Desktop ERP stock sync and refresh Monitor.',
          ],
          technicalContext: {
            'statusCode': productSync.statusCode,
            'error': productSync.error,
            'code': productSync.code,
            'sysCompCode': productSync.sysCompCode,
            'distributorUsageTier': enrichedBase.usageTierLabel,
            'distributorTotalOrders': enrichedBase.totalOrders,
          },
        ),
      );
      if (enrichedBase.isActivelyUsing) {
        activities.add(
          ActivityEvent(
            id: 'act_$errId',
            kind: ActivityKind.syncError,
            title: 'Product Sync Conflict (${dist.name})',
            subtitle: productSync.error ?? '409 Conflict',
            distributorId: distId,
            distributorName: dist.name,
            timestamp: now,
            badgeLabel: 'Sync Error',
            linkedErrorId: errId,
          ),
        );
      }
    }

    if (!customerSync.ok) {
      errors.add(
        MonitorErrorRecord(
          id: 'err_cust_sync_$distId',
          code: 'ERR-CUST-SYNC-${customerSync.statusCode}',
          title: 'Customer Master Sync Issue (${dist.name})',
          summary: customerSync.error ?? 'Customer sync-state failed',
          severity: ErrorSeverity.warning,
          category: ErrorCategory.desktopSync,
          detectedAt: enrichedBase.lastActivityAt ?? now,
          distributorId: distId,
          distributorName: dist.name,
          distributorUsageTier: enrichedBase.usageTier,
          distributorTotalOrders: enrichedBase.totalOrders,
          distributorTodayOrders: enrichedBase.todayOrders,
          distributorActiveSalesmen: enrichedBase.activeSalesmenCount,
          distributorLastActiveAt: enrichedBase.lastActivityAt,
          endpoint:
              '/api/import/sync-state?distributorId=$distId&type=customers',
          httpStatus: customerSync.statusCode,
          rootCause:
              'A customer document in mas_customer is missing customer_id, making desktop diff comparison unsafe.',
          resolutionSteps: const [
            'Check recently added customers for missing Customer Code.',
            'Re-import Customer Master from Desktop ERP with valid Customer Code.',
          ],
        ),
      );
    }

    for (final ord in orders) {
      if (!ord.isExportReady) {
        final sm = salesmanByCode[ord.salesmanCode];
        errors.add(
          MonitorErrorRecord(
            id: 'err_ord_export_${ord.orderNumber}',
            code: 'ERR-ORD-EXPORT',
            title: 'Order Export / Desktop Link Warning #${ord.orderNumber}',
            summary: ord.exportWarnings.join(' • '),
            severity: ord.salesmanCode.isEmpty
                ? ErrorSeverity.critical
                : ErrorSeverity.warning,
            category: ErrorCategory.orderDownload,
            detectedAt: ord.createdAt,
            distributorId: distId,
            distributorName: dist.name,
            distributorUsageTier: enrichedBase.usageTier,
            distributorTotalOrders: enrichedBase.totalOrders,
            distributorTodayOrders: enrichedBase.todayOrders,
            distributorActiveSalesmen: enrichedBase.activeSalesmenCount,
            distributorLastActiveAt: enrichedBase.lastActivityAt,
            salesmanCode:
                ord.salesmanCode.isEmpty ? null : ord.salesmanCode,
            salesmanName: sm?.name ??
                (ord.salesmanName.isEmpty ? null : ord.salesmanName),
            salesmanOrdersCount: sm?.ordersCount,
            salesmanLastActiveAt: sm?.lastActiveAt,
            orderNumber: ord.orderNumber,
            endpoint: '/api/orders/download/$distId',
            rootCause:
                'Desktop ERP relies on SSMcode (salesman_id), Party code (customerId), and Product code (sku) columns in the downloaded Excel.',
            resolutionSteps: [
              ...ord.exportWarnings,
              'Verify Salesman Code in Desktop ERP before importing this Excel.',
            ],
            technicalContext: {
              'orderNumber': ord.orderNumber,
              'salesman_id': ord.salesmanCode,
              'salesmanName': sm?.name ?? ord.salesmanName,
              'customerId': ord.customerId,
              'warnings': ord.exportWarnings,
            },
          ),
        );
      }
    }

    // Only flag stale stock when the distributor is ACTIVELY taking orders
    if (enrichedBase.isActivelyUsing &&
        products.isNotEmpty &&
        latestStockUpdate != null &&
        now.difference(latestStockUpdate).inDays >= 7) {
      errors.add(
        MonitorErrorRecord(
          id: 'err_stale_stock_$distId',
          code: 'ERR-STK-STALE',
          title: 'Active Distributor Has Stale Stock (${dist.name})',
          summary:
              'Taking orders (${enrichedBase.totalOrders} total), but desktop stock was not updated for ${now.difference(latestStockUpdate).inDays} days.',
          severity: ErrorSeverity.warning,
          category: ErrorCategory.stockIntegrity,
          detectedAt: now,
          distributorId: distId,
          distributorName: dist.name,
          distributorUsageTier: enrichedBase.usageTier,
          distributorTotalOrders: enrichedBase.totalOrders,
          distributorTodayOrders: enrichedBase.todayOrders,
          distributorActiveSalesmen: enrichedBase.activeSalesmenCount,
          distributorLastActiveAt: enrichedBase.lastActivityAt,
          rootCause:
              'Salesmen are actively placing orders while stock counts in the app are older than 7 days.',
          resolutionSteps: const [
            'Ask distributor to push stock from Desktop ERP.',
            'Verify updatedAt advances in Stock Monitor.',
          ],
        ),
      );
    }

    final uploadReport = UploadDiagnosticsAnalyzer.analyze(
      distributorId: distId,
      distributorName: dist.name,
      usageTier: enrichedBase.usageTier,
      totalOrders: enrichedBase.totalOrders,
      todayOrders: enrichedBase.todayOrders,
      activeSalesmenCount: enrichedBase.activeSalesmenCount,
      lastActivityAt: enrichedBase.lastActivityAt,
      rawProducts: rawProducts ?? const [],
      rawCustomers: rawCustomers ?? const [],
      now: now,
    );
    errors.addAll(uploadReport.findings);

    final enrichedDist = enrichedBase.copyWith(
      errorCount: errors.length,
      syncHealthy: productSync.ok &&
          customerSync.ok &&
          uploadReport.totalIssueCount == 0,
      syncIssueSummary: !productSync.ok
          ? productSync.error
          : (!customerSync.ok
              ? customerSync.error
              : (uploadReport.findings.isNotEmpty
                  ? uploadReport.findings.first.summary
                  : null)),
    );

    // Load Delivery adoption & Mas_Delivery load records
    final loadDeliveries = rawLoads
        .map((j) => LoadDeliveryRecord.fromJson(
              j,
              distributorId: distId,
              distributorName: dist.name,
            ))
        .toList();

    for (final load in loadDeliveries.take(5)) {
      if (load.uploadedAt != null) {
        activities.add(
          ActivityEvent(
            id: 'act_load_${load.id}',
            kind: ActivityKind.loadDelivery,
            title:
                '${dist.name} uploaded Load ${load.loadCode} (${load.totalBills} bills)',
            subtitle: load.isAssigned
                ? 'Assigned to ${load.assignedSalesmanName ?? load.assignedSalesmanId} • ${load.deliveredBills}/${load.totalBills} delivered'
                : 'Unassigned dispatch load • Ready for salesman assignment',
            distributorId: distId,
            distributorName: dist.name,
            salesmanCode: load.assignedSalesmanId,
            timestamp: load.uploadedAt!,
            badgeLabel: 'Load Delivery',
          ),
        );
      }
    }

    // Scan open payments + collectionHistory for load_details across ALL distributors
    final loadPayIds = <String>{};
    final distinctPayLoadKeys = <String>{};
    var loadPayCount = 0;
    var loadPayTotal = 0.0;
    DateTime? lastLoadActivityAt;

    for (final l in loadDeliveries) {
      final dt = l.assignedAt ?? l.uploadedAt;
      if (dt != null &&
          (lastLoadActivityAt == null || dt.isAfter(lastLoadActivityAt))) {
        lastLoadActivityAt = dt;
      }
    }

    final combinedPayRows = <Map<String, dynamic>>[
      ...rawPayments,
      if (collectionData['collections'] is List)
        ...(collectionData['collections'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e)),
    ];

    for (final p in combinedPayRows) {
      final ld = p['load_details'] is Map
          ? Map<String, dynamic>.from(p['load_details'] as Map)
          : const <String, dynamic>{};
      final lId = (p['load_id'] ?? ld['load_id'] ?? '').toString().trim();
      final lSeries =
          (p['load_series'] ?? ld['load_series'] ?? '').toString().trim();
      final lNo = (p['load_no'] ?? ld['load_no'] ?? '').toString().trim();
      if (lId.isEmpty && lSeries.isEmpty && lNo.isEmpty) continue;

      final pKey = (p['collection_id'] ?? p['_id'] ?? '').toString();
      if (pKey.isNotEmpty && !loadPayIds.add(pKey)) continue;

      loadPayCount++;
      loadPayTotal += parseDouble(p['amount_collected']);
      final loadKey = lId.isNotEmpty ? lId : '$lSeries-$lNo';
      distinctPayLoadKeys.add(loadKey);
      final dt = parseFlexDate(p['collection_date'] ?? p['created_at']);
      if (dt != null &&
          (lastLoadActivityAt == null || dt.isAfter(lastLoadActivityAt))) {
        lastLoadActivityAt = dt;
      }
    }

    final loadAdoption = LoadDeliveryAdoptionSummary(
      distributorId: distId,
      distributorName: dist.name,
      distributorUsageTier: enrichedDist.usageTier,
      hasLoadDeliveryToken: token != null && token.isNotEmpty,
      loadsCount: loadDeliveries.length,
      assignedLoadsCount: loadDeliveries.where((l) => l.isAssigned).length,
      unassignedLoadsCount: loadDeliveries.where((l) => !l.isAssigned).length,
      totalBillsCount:
          loadDeliveries.fold<int>(0, (sum, l) => sum + l.totalBills),
      deliveredBillsCount:
          loadDeliveries.fold<int>(0, (sum, l) => sum + l.deliveredBills),
      totalLoadAmount:
          loadDeliveries.fold<double>(0, (sum, l) => sum + l.totalAmount),
      loadPaymentsCount: loadPayCount,
      loadPaymentTotal: loadPayTotal,
      distinctLoadsFromPayments: distinctPayLoadKeys.length,
      lastLoadActivityAt: lastLoadActivityAt,
    );

    final syncSummary = SyncDistributorSummary(
      distributorId: distId,
      distributorName: dist.name,
      lastStockUpdate: latestStockUpdate,
      stockUpdatedBy: latestStockUpdatedBy,
      productsUpdatedInLatestBatch: latestBatchCount,
      totalProducts: products.length,
      lastCustomerImport: latestCustomerUpdate,
      totalCustomers: parseInt(
        summary['total_customers'],
        rawCustomers?.length ?? customerSync.records.length,
      ),
      lastOrderDownload: lastDownloadAt,
      pendingDownloadOrders: pendingCount,
      productSyncStateOk: productSync.ok,
      productSyncStateMessage: productSync.error,
      customerSyncStateOk: customerSync.ok,
      customerSyncStateMessage: customerSync.error,
      productUploadIssueCount: uploadReport.productIssueCount,
      stockUploadIssueCount: uploadReport.stockIssueCount,
      partyUploadIssueCount: uploadReport.partyIssueCount,
    );

    return _DistributorBundle(
      distributor: enrichedDist,
      salesmen: salesmen,
      orders: orders,
      products: products,
      activities: activities,
      syncSummary: syncSummary,
      errors: errors,
      loadDeliveries: loadDeliveries,
      loadAdoption: loadAdoption,
    );
  }

  Future<T> _safe<T>(Future<T> Function() loader, {required T fallback}) async {
    try {
      return await loader();
    } catch (_) {
      return fallback;
    }
  }

  /// Mirrors `server.js` `/api/import/sync-state?type=products` validation
  /// using already-fetched product documents, avoiding HTTP 409 browser noise.
  SyncStateResult _validateProductSyncLocally(
      List<Map<String, dynamic>> rawProducts) {
    final seen = <String>{};
    final threePart =
        RegExp(r'^(.+)_([0-9]+(?:\.[0-9]+)?)_([0-9]+(?:\.[0-9]+)?)$');
    final twoPart = RegExp(r'^(.+)_([0-9]+(?:\.[0-9]+)?)$');
    for (final row in rawProducts) {
      final sku = (row['sku'] ?? '').toString().trim();
      final sysCompCode = (row['sysCompCode'] ?? '').toString().trim();
      if (sku.isEmpty || sysCompCode.isEmpty) {
        return SyncStateResult(
          ok: false,
          statusCode: 409,
          error: 'A product lacks SKU or company code; sync comparison unsafe',
          code: sku,
          sysCompCode: sysCompCode,
        );
      }
      final mrp = parseDouble(row['mrp'], double.nan);
      final m3 = threePart.firstMatch(sku);
      final m2 = m3 == null ? twoPart.firstMatch(sku) : null;
      final skuMrpStr = m3?.group(2) ?? m2?.group(2);
      final skuMrp = skuMrpStr != null ? double.tryParse(skuMrpStr) : null;
      final validFormat = (m3 != null || m2 != null) &&
          mrp.isFinite &&
          mrp >= 0 &&
          skuMrp != null &&
          (skuMrp - mrp).abs() <= 0.001;
      if (!validFormat) {
        return SyncStateResult(
          ok: false,
          statusCode: 409,
          error: 'Invalid product SKU/MRP pair: $sku / ${row['mrp']}',
          code: sku,
          sysCompCode: sysCompCode,
        );
      }
      final key = '$sysCompCode|$sku';
      if (!seen.add(key)) {
        return SyncStateResult(
          ok: false,
          statusCode: 409,
          error: 'Duplicate company/SKU/MRP after normalization',
          code: sku,
          sysCompCode: sysCompCode,
        );
      }
      final rawStock = row['stock'] ?? row['stockQuantity'];
      if (rawStock == null ||
          rawStock.toString().trim().isEmpty ||
          double.tryParse(rawStock.toString()) == null) {
        return SyncStateResult(
          ok: false,
          statusCode: 409,
          error: 'Existing product has missing or invalid stock quantity',
          code: sku,
          sysCompCode: sysCompCode,
        );
      }
    }
    return const SyncStateResult(ok: true, statusCode: 200);
  }

  /// Runs a fresh live Product, Stock, and Party Upload audit for a single
  /// distributor (including live `/api/import/sync-state` probes) and updates
  /// the current snapshot immediately.
  Future<UploadDiagnosticsReport?> runDistributorUploadAudit(
    String distributorId,
  ) async {
    if (_isDemoMode || _snapshot == null || distributorId.isEmpty) return null;
    final snap = _snapshot!;
    final dist = snap.distributors
        .where((d) => d.distributorId == distributorId)
        .firstOrNull;
    if (dist == null) return null;

    final rawProductsFuture = _safe<List<Map<String, dynamic>>>(
      () => _apiClient.fetchProducts(distributorId, forceRefresh: true),
      fallback: const [],
    );
    final rawCustomersFuture = _safe<List<Map<String, dynamic>>>(
      () => _apiClient.fetchCustomers(distributorId, forceRefresh: true),
      fallback: const [],
    );
    final prodStateFuture =
        _apiClient.checkImportSyncState(distributorId, type: 'products');
    final custStateFuture =
        _apiClient.checkImportSyncState(distributorId, type: 'customers');

    final rawProducts = await rawProductsFuture;
    final rawCustomers = await rawCustomersFuture;
    final prodState = await prodStateFuture;
    final custState = await custStateFuture;

    final report = UploadDiagnosticsAnalyzer.analyze(
      distributorId: distributorId,
      distributorName: dist.name,
      usageTier: dist.usageTier,
      totalOrders: dist.totalOrders,
      todayOrders: dist.todayOrders,
      activeSalesmenCount: dist.activeSalesmenCount,
      lastActivityAt: dist.lastActivityAt,
      rawProducts: rawProducts,
      rawCustomers: rawCustomers,
    );

    final liveFindings = <MonitorErrorRecord>[
      ...report.findings,
      if (!prodState.ok)
        MonitorErrorRecord(
          id: 'err_prod_sync_$distributorId',
          code: 'ERR-SYNC-${prodState.statusCode}',
          title: 'Product / Stock Sync Blocker (${dist.name})',
          summary: prodState.error ?? 'Product sync-state check failed',
          severity: ErrorSeverity.critical,
          category: ErrorCategory.desktopSync,
          detectedAt: DateTime.now(),
          distributorId: distributorId,
          distributorName: dist.name,
          distributorUsageTier: dist.usageTier,
          distributorTotalOrders: dist.totalOrders,
          distributorTodayOrders: dist.todayOrders,
          distributorActiveSalesmen: dist.activeSalesmenCount,
          distributorLastActiveAt: dist.lastActivityAt,
          sku: prodState.code,
          endpoint:
              '/api/import/sync-state?distributorId=$distributorId&type=products',
          httpStatus: prodState.statusCode,
          rootCause:
              'Live /api/import/sync-state check returned ${prodState.statusCode}.',
          resolutionSteps: const [
            'Resolve the reported SKU/company issue and re-run Desktop ERP sync.',
          ],
          technicalContext: {
            'uploadType': 'product',
            'statusCode': prodState.statusCode,
            'error': prodState.error,
            'code': prodState.code,
          },
        ),
      if (!custState.ok)
        MonitorErrorRecord(
          id: 'err_cust_sync_$distributorId',
          code: 'ERR-CUST-SYNC-${custState.statusCode}',
          title: 'Party Sync Blocker (${dist.name})',
          summary: custState.error ?? 'Customer sync-state check failed',
          severity: ErrorSeverity.warning,
          category: ErrorCategory.desktopSync,
          detectedAt: DateTime.now(),
          distributorId: distributorId,
          distributorName: dist.name,
          distributorUsageTier: dist.usageTier,
          distributorTotalOrders: dist.totalOrders,
          distributorTodayOrders: dist.todayOrders,
          distributorActiveSalesmen: dist.activeSalesmenCount,
          distributorLastActiveAt: dist.lastActivityAt,
          endpoint:
              '/api/import/sync-state?distributorId=$distributorId&type=customers',
          httpStatus: custState.statusCode,
          rootCause:
              'Live /api/import/sync-state?type=customers returned ${custState.statusCode}.',
          resolutionSteps: const [
            'Check missing Customer Code in Party Master and re-upload.',
          ],
          technicalContext: {
            'uploadType': 'party',
            'statusCode': custState.statusCode,
            'error': custState.error,
          },
        ),
    ];

    const uploadPrefixes = {
      'err_prod_',
      'err_stk_',
      'err_party_',
      'err_cust_sync_',
    };
    final keptErrors = snap.errors.where((e) {
      if (e.distributorId != distributorId) return true;
      return !uploadPrefixes.any((p) => e.id.startsWith(p));
    }).toList();
    final updatedErrors = [
      ...keptErrors,
      ...liveFindings.map(
        (e) => e.copyWith(isResolved: _resolvedErrorIds.contains(e.id)),
      ),
    ];

    final updatedSummaries = snap.syncSummaries.map((s) {
      if (s.distributorId != distributorId) return s;
      return SyncDistributorSummary(
        distributorId: s.distributorId,
        distributorName: s.distributorName,
        lastStockUpdate: s.lastStockUpdate,
        stockUpdatedBy: s.stockUpdatedBy,
        productsUpdatedInLatestBatch: s.productsUpdatedInLatestBatch,
        totalProducts: rawProducts.length,
        lastCustomerImport: s.lastCustomerImport,
        totalCustomers: rawCustomers.length,
        lastOrderDownload: s.lastOrderDownload,
        pendingDownloadOrders: s.pendingDownloadOrders,
        productSyncStateOk: prodState.ok,
        productSyncStateMessage: prodState.error,
        customerSyncStateOk: custState.ok,
        customerSyncStateMessage: custState.error,
        productUploadIssueCount: report.productIssueCount,
        stockUploadIssueCount: report.stockIssueCount,
        partyUploadIssueCount: report.partyIssueCount,
      );
    }).toList();

    final freshProducts = rawProducts
        .map((j) => ProductStockRecord.fromJson(
              j,
              distributorId: distributorId,
              distributorName: dist.name,
            ))
        .toList();
    final mergedProducts = [
      ...snap.products.where((p) => p.distributorId != distributorId),
      ...freshProducts,
    ];

    _snapshot = MonitorSnapshot(
      isDemoMode: snap.isDemoMode,
      backendHealthy: snap.backendHealthy,
      healthLatencyMs: snap.healthLatencyMs,
      serverUrl: snap.serverUrl,
      fetchedAt: DateTime.now(),
      distributors: snap.distributors,
      salesmen: snap.salesmen,
      orders: snap.orders,
      products: mergedProducts,
      activities: snap.activities,
      syncSummaries: updatedSummaries,
      errors: updatedErrors,
      loadDeliveries: snap.loadDeliveries,
      loadAdoptionSummaries: snap.loadAdoptionSummaries,
      authenticatedDistributorTokens: snap.authenticatedDistributorTokens,
    );
    await _persistSnapshotCache(_snapshot!);
    notifyListeners();
    return report;
  }

  /// Refreshes products for a single distributor on demand and updates the
  /// current snapshot without waiting for every other distributor.
  Future<void> refreshDistributorProducts(String distributorId) async {
    if (_isDemoMode ||
        distributorId.isEmpty ||
        distributorId == 'ALL' ||
        _snapshot == null) {
      return;
    }
    try {
      final snap = _snapshot!;
      final dist = snap.distributors
          .where((d) => d.distributorId == distributorId)
          .firstOrNull;
      final distName = dist?.name ?? distributorId;
      final rawProducts = await _apiClient.fetchProducts(
        distributorId,
        forceRefresh: true,
      );
      final freshProducts = rawProducts
          .map((j) => ProductStockRecord.fromJson(
                j,
                distributorId: distributorId,
                distributorName: distName,
              ))
          .toList();

      var lowCount = 0;
      var outCount = 0;
      DateTime? latestStockUpdate;
      String? latestUpdatedBy;
      for (final p in freshProducts) {
        if (p.isOutOfStock) {
          outCount++;
        } else if (p.isLowStock) {
          lowCount++;
        }
        final uAt = p.updatedAt ?? p.createdAt;
        if (uAt != null &&
            (latestStockUpdate == null || uAt.isAfter(latestStockUpdate))) {
          latestStockUpdate = uAt;
          latestUpdatedBy = p.updatedBy.isNotEmpty ? p.updatedBy : 'sync';
        }
      }

      final mergedProducts = [
        ...snap.products.where((p) => p.distributorId != distributorId),
        ...freshProducts,
      ];
      final updatedDistributors = snap.distributors.map((d) {
        if (d.distributorId != distributorId) return d;
        return d.copyWith(
          productsCount: freshProducts.length,
          lowStockCount: lowCount,
          outOfStockCount: outCount,
          lastStockUpdate: latestStockUpdate ?? d.lastStockUpdate,
          lastStockUpdatedBy: latestUpdatedBy ?? d.lastStockUpdatedBy,
        );
      }).toList();

      _snapshot = snap.copyWith(
        fetchedAt: DateTime.now(),
        distributors: updatedDistributors,
        products: mergedProducts,
      );
      await _persistSnapshotCache(_snapshot!);
      notifyListeners();
    } catch (_) {
      // Errors are already recorded in _apiClient.recentFailures.
    }
  }
}

class _DistributorBundle {
  final DistributorRecord distributor;
  final List<SalesmanRecord> salesmen;
  final List<OrderRecord> orders;
  final List<ProductStockRecord> products;
  final List<ActivityEvent> activities;
  final SyncDistributorSummary syncSummary;
  final List<MonitorErrorRecord> errors;
  final List<LoadDeliveryRecord> loadDeliveries;
  final LoadDeliveryAdoptionSummary loadAdoption;

  const _DistributorBundle({
    required this.distributor,
    required this.salesmen,
    required this.orders,
    required this.products,
    required this.activities,
    required this.syncSummary,
    required this.errors,
    required this.loadDeliveries,
    required this.loadAdoption,
  });
}
