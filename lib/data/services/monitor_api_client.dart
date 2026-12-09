import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'monitor_cache.dart';

class ApiCallFailure {
  final String id;
  final String endpoint;
  final String method;
  final int? statusCode;
  final String message;
  final String? responseBody;
  final String? distributorId;
  final DateTime timestamp;

  const ApiCallFailure({
    required this.id,
    required this.endpoint,
    required this.method,
    this.statusCode,
    required this.message,
    this.responseBody,
    this.distributorId,
    required this.timestamp,
  });
}

class SyncStateResult {
  final bool ok;
  final int statusCode;
  final String? error;
  final String? code;
  final String? sysCompCode;
  final List<Map<String, dynamic>> records;

  const SyncStateResult({
    required this.ok,
    required this.statusCode,
    this.error,
    this.code,
    this.sysCompCode,
    this.records = const [],
  });
}

class HealthResult {
  final bool healthy;
  final int latencyMs;
  final bool mongoConnected;
  final Map<String, bool> collections;
  final String? error;

  const HealthResult({
    required this.healthy,
    required this.latencyMs,
    required this.mongoConnected,
    this.collections = const {},
    this.error,
  });
}

class LoginResult {
  final bool success;
  final String? token;
  final Map<String, dynamic>? user;
  final String? errorMessage;

  const LoginResult({
    required this.success,
    this.token,
    this.user,
    this.errorMessage,
  });
}

/// Stateless HTTP client targeting the unmodified TotalMobileApp Express API.
/// Records failed calls so ErrorCenterScreen can display real network/API traces.
class MonitorApiClient {
  static const String productionBaseUrl =
      'https://totalmobileapp.onrender.com/api';
  static const String localBaseUrl = 'http://localhost:3000/api';
  static const String androidEmulatorBaseUrl = 'http://10.0.2.2:3000/api';

  MonitorApiClient({
    String? baseUrl,
    http.Client? httpClient,
  })  : _baseUrl = _normalizeBaseUrl(baseUrl ?? productionBaseUrl),
        _client = httpClient ?? http.Client();

  String _baseUrl;
  final http.Client _client;
  final List<ApiCallFailure> _recentFailures = [];
  final MemoryTtlCache<String, dynamic> _memoryCache = MemoryTtlCache(
    defaultTtl: const Duration(seconds: 60),
    maxEntries: 300,
  );

  String get baseUrl => _baseUrl;
  int get cacheEntriesCount => _memoryCache.length;
  List<ApiCallFailure> get recentFailures => List.unmodifiable(_recentFailures);

  void setBaseUrl(String url) {
    _baseUrl = _normalizeBaseUrl(url);
    _memoryCache.clear();
  }

  void clearCache() {
    _memoryCache.clear();
  }

  void clearFailures() {
    _recentFailures.clear();
  }

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return productionBaseUrl;
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (!trimmed.endsWith('/api')) {
      trimmed = '$trimmed/api';
    }
    return trimmed;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$_baseUrl$normalizedPath').replace(
      queryParameters: (query != null && query.isNotEmpty) ? query : null,
    );
  }

  void _recordFailure({
    required String endpoint,
    required String method,
    int? statusCode,
    required String message,
    String? responseBody,
    String? distributorId,
  }) {
    _recentFailures.insert(
      0,
      ApiCallFailure(
        id: 'api_${DateTime.now().microsecondsSinceEpoch}',
        endpoint: endpoint,
        method: method,
        statusCode: statusCode,
        message: message,
        responseBody: responseBody,
        distributorId: distributorId,
        timestamp: DateTime.now(),
      ),
    );
    if (_recentFailures.length > 100) {
      _recentFailures.removeRange(100, _recentFailures.length);
    }
  }

  Future<dynamic> _getJson(
    String path, {
    Map<String, String>? query,
    String? token,
    String? distributorId,
    Duration timeout = const Duration(seconds: 35),
    bool suppressFailureLog = false,
  }) async {
    final uri = _uri(path, query);
    try {
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };
      final response = await _client.get(uri, headers: headers).timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.trim().isEmpty) return <String, dynamic>{};
        return json.decode(response.body);
      }
      if (!suppressFailureLog) {
        _recordFailure(
          endpoint: uri.toString(),
          method: 'GET',
          statusCode: response.statusCode,
          message: 'HTTP ${response.statusCode} on $path',
          responseBody: response.body,
          distributorId: distributorId,
        );
      }
      throw HttpExceptionWithStatus(
        response.statusCode,
        response.body,
        uri.toString(),
      );
    } on HttpExceptionWithStatus {
      rethrow;
    } catch (e) {
      if (!suppressFailureLog) {
        _recordFailure(
          endpoint: uri.toString(),
          method: 'GET',
          message: e.toString(),
          distributorId: distributorId,
        );
      }
      rethrow;
    }
  }

  Future<HealthResult> checkHealth() async {
    final sw = Stopwatch()..start();
    try {
      final data = await _getJson(
        '/health',
        timeout: const Duration(seconds: 25),
      );
      sw.stop();
      if (data is Map<String, dynamic>) {
        final rawCols = data['collections'];
        final cols = <String, bool>{};
        if (rawCols is Map) {
          for (final entry in rawCols.entries) {
            cols[entry.key.toString()] = entry.value == true;
          }
        }
        return HealthResult(
          healthy: data['status'] == 'OK' && data['mongodb'] == true,
          latencyMs: sw.elapsedMilliseconds,
          mongoConnected: data['mongodb'] == true,
          collections: cols,
        );
      }
      return HealthResult(
        healthy: false,
        latencyMs: sw.elapsedMilliseconds,
        mongoConnected: false,
        error: 'Unexpected /api/health response format',
      );
    } catch (e) {
      sw.stop();
      return HealthResult(
        healthy: false,
        latencyMs: sw.elapsedMilliseconds,
        mongoConnected: false,
        error: e.toString(),
      );
    }
  }

  Future<LoginResult> login(String emailOrPhone, String password) async {
    final uri = _uri('/login');
    try {
      final response = await _client
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: json.encode({
              'email': emailOrPhone.trim(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 35));
      final body = response.body.trim().isEmpty
          ? <String, dynamic>{}
          : json.decode(response.body);
      if (response.statusCode == 200 &&
          body is Map &&
          body['success'] == true) {
        return LoginResult(
          success: true,
          token: body['token']?.toString(),
          user: body['user'] is Map
              ? Map<String, dynamic>.from(body['user'] as Map)
              : null,
        );
      }
      final msg = body is Map
          ? (body['message'] ?? body['error'] ?? 'Login failed').toString()
          : 'Login failed (${response.statusCode})';
      _recordFailure(
        endpoint: uri.toString(),
        method: 'POST',
        statusCode: response.statusCode,
        message: msg,
        responseBody: response.body,
      );
      return LoginResult(success: false, errorMessage: msg);
    } catch (e) {
      _recordFailure(
        endpoint: uri.toString(),
        method: 'POST',
        message: e.toString(),
      );
      return LoginResult(success: false, errorMessage: e.toString());
    }
  }

  Future<void> logout(String? token) async {
    if (token == null || token.isEmpty) return;
    try {
      await _client
          .post(
            _uri('/logout'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> fetchDistributors({
    bool forceRefresh = false,
  }) async {
    final result = await _memoryCache.getOrLoad(
      'distributors',
      () async {
        final data = await _getJson('/distributors');
        if (data is List) {
          return data
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
    );
    return result as List<Map<String, dynamic>>;
  }

  Future<Map<String, dynamic>> fetchDashboardStats(
    String distributorId, {
    bool forceRefresh = false,
  }) async {
    final result = await _memoryCache.getOrLoad(
      'stats:$distributorId',
      () async {
        final data = await _getJson(
          '/dashboard/stats/${Uri.encodeComponent(distributorId)}',
          distributorId: distributorId,
        );
        if (data is Map) return Map<String, dynamic>.from(data);
        return const <String, dynamic>{};
      },
      forceRefresh: forceRefresh,
    );
    return result as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchSalesmen(
    String distributorId, {
    bool forceRefresh = false,
  }) async {
    final result = await _memoryCache.getOrLoad(
      'salesmen:$distributorId',
      () async {
        final data = await _getJson(
          '/salesmen/${Uri.encodeComponent(distributorId)}',
          distributorId: distributorId,
        );
        if (data is List) {
          return data
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
    );
    return result as List<Map<String, dynamic>>;
  }

  Future<Map<String, bool>> fetchSalesmanPermissions(String salesmanId) async {
    try {
      final data = await _getJson(
        '/salesmen/permissions/${Uri.encodeComponent(salesmanId)}',
        suppressFailureLog: true,
      );
      if (data is Map && data['permissions'] is Map) {
        final raw = data['permissions'] as Map;
        return raw.map((k, v) => MapEntry(k.toString(), v == true));
      }
    } catch (_) {}
    return const {};
  }

  Future<List<Map<String, dynamic>>> fetchProducts(
    String distributorId, {
    bool forceRefresh = false,
  }) async {
    final result = await _memoryCache.getOrLoad(
      'products:$distributorId',
      () async {
        dynamic data;
        Object? lastError;
        for (var attempt = 0; attempt < 2; attempt++) {
          try {
            data = await _getJson(
              '/products/${Uri.encodeComponent(distributorId)}',
              distributorId: distributorId,
              timeout: const Duration(seconds: 60),
              suppressFailureLog: attempt == 0,
            );
            lastError = null;
            break;
          } catch (e) {
            lastError = e;
            if (attempt == 0) {
              await Future<void>.delayed(const Duration(milliseconds: 400));
            }
          }
        }
        if (lastError != null) throw lastError;
        if (data is List) {
          return data
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
      ttl: const Duration(minutes: 2),
    );
    return result as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchCustomers(
    String distributorId, {
    bool forceRefresh = false,
  }) async {
    final result = await _memoryCache.getOrLoad(
      'customers:$distributorId',
      () async {
        final data = await _getJson(
          '/customers/${Uri.encodeComponent(distributorId)}',
          distributorId: distributorId,
          timeout: const Duration(seconds: 45),
        );
        if (data is List) {
          return data
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
      ttl: const Duration(minutes: 2),
    );
    return result as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchNotifications(
    String distributorId, {
    bool forceRefresh = false,
  }) async {
    final result = await _memoryCache.getOrLoad(
      'notifications:$distributorId',
      () async {
        final data = await _getJson(
          '/notifications/${Uri.encodeComponent(distributorId)}',
          distributorId: distributorId,
        );
        if (data is List) {
          return data
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
    );
    return result as List<Map<String, dynamic>>;
  }

  Future<Map<String, dynamic>> fetchCollectionHistory(
    String distributorId, {
    bool forceRefresh = false,
  }) async {
    final result = await _memoryCache.getOrLoad(
      'collections:$distributorId',
      () async {
        final data = await _getJson(
          '/collection-history/distributor/${Uri.encodeComponent(distributorId)}',
          distributorId: distributorId,
        );
        if (data is Map) return Map<String, dynamic>.from(data);
        return const <String, dynamic>{};
      },
      forceRefresh: forceRefresh,
    );
    return result as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchOrdersForDistributor(
    String distributorId, {
    String? token,
    String? salesmanId,
    int page = 1,
    int limit = 50,
    bool forceRefresh = false,
  }) async {
    if (token == null || token.isEmpty) return const [];
    final smPart =
        (salesmanId != null && salesmanId.trim().isNotEmpty) ? salesmanId.trim() : 'all';
    final result = await _memoryCache.getOrLoad(
      'orders:$distributorId:$smPart:$page:$limit',
      () async {
        final query = <String, String>{
          'page': '$page',
          'limit': '$limit',
          if (salesmanId != null && salesmanId.trim().isNotEmpty)
            'salesmanId': salesmanId.trim(),
        };
        final data = await _getJson(
          '/orders/distributor/${Uri.encodeComponent(distributorId)}',
          query: query,
          token: token,
          distributorId: distributorId,
        );
        if (data is List) {
          return data
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
    );
    return result as List<Map<String, dynamic>>;
  }

  /// Fetches paginated orders for a specific salesman code (`SSMcode`).
  /// Uses the distributor's or salesman's Bearer token on `/api/orders/salesman/:salesmanId`.
  Future<List<Map<String, dynamic>>> fetchOrdersForSalesman(
    String salesmanId, {
    required String token,
    String? distributorId,
    int page = 1,
    int limit = 100,
    bool forceRefresh = false,
  }) async {
    final trimmedId = salesmanId.trim();
    if (token.isEmpty || trimmedId.isEmpty) return const [];
    final result = await _memoryCache.getOrLoad(
      'orders:sm:$trimmedId:$page:$limit',
      () async {
        final data = await _getJson(
          '/orders/salesman/${Uri.encodeComponent(trimmedId)}',
          query: {'page': '$page', 'limit': '$limit'},
          token: token,
          distributorId: distributorId,
          suppressFailureLog: true,
        );
        if (data is List) {
          return data
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
    );
    return result as List<Map<String, dynamic>>;
  }

  /// Queries open `/api/search/:distributorId` to pull live order records
  /// (both pending and downloaded) by salesman name or order prefix even when
  /// no tenant Bearer token is held for [distributorId].
  Future<List<Map<String, dynamic>>> searchDistributorOrders(
    String distributorId, {
    required String query,
    bool forceRefresh = false,
  }) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final result = await _memoryCache.getOrLoad(
      'search:orders:$distributorId:${q.toLowerCase()}',
      () async {
        final data = await _getJson(
          '/search/${Uri.encodeComponent(distributorId)}',
          query: {'query': q},
          distributorId: distributorId,
          suppressFailureLog: true,
        );
        if (data is Map && data['orders'] is List) {
          return (data['orders'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
      ttl: const Duration(minutes: 2),
    );
    return result as List<Map<String, dynamic>>;
  }

  /// Probes `/api/import/sync-state` which returns 409 with exact SKU / customer
  /// integrity diagnostics if anything would block Desktop ERP sync.
  Future<SyncStateResult> checkImportSyncState(
    String distributorId, {
    required String type,
  }) async {
    final uri = _uri('/import/sync-state', {
      'distributorId': distributorId,
      'type': type,
    });
    try {
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 25));
      final decoded = response.body.trim().isEmpty
          ? <String, dynamic>{}
          : json.decode(response.body);
      if (response.statusCode == 200 && decoded is Map) {
        final rawRecords = decoded['records'];
        final records = rawRecords is List
            ? rawRecords
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : <Map<String, dynamic>>[];
        return SyncStateResult(
          ok: decoded['success'] != false,
          statusCode: response.statusCode,
          records: records,
        );
      }
      final errMap = decoded is Map ? decoded : <String, dynamic>{};
      return SyncStateResult(
        ok: false,
        statusCode: response.statusCode,
        error: errMap['error']?.toString() ?? 'Sync state error',
        code: errMap['code']?.toString(),
        sysCompCode: errMap['sysCompCode']?.toString(),
      );
    } catch (e) {
      return SyncStateResult(
        ok: false,
        statusCode: 0,
        error: e.toString(),
      );
    }
  }

  /// Probes `/api/orders/download/:distributorId` to trace Excel download issues.
  Future<({bool ok, int statusCode, int? byteCount, String message})>
      probeOrderDownload(
    String distributorId, {
    String? token,
    String filterType = 'today',
  }) async {
    final uri = _uri(
      '/orders/download/${Uri.encodeComponent(distributorId)}',
      {'filterType': filterType},
    );
    try {
      final response = await _client
          .get(
            uri,
            headers: {
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 35));
      if (response.statusCode == 200) {
        return (
          ok: true,
          statusCode: 200,
          byteCount: response.bodyBytes.length,
          message:
              'Excel export succeeded (${response.bodyBytes.length} bytes)',
        );
      }
      String msg = 'HTTP ${response.statusCode}';
      try {
        final decoded = json.decode(response.body);
        if (decoded is Map && (decoded['error'] ?? decoded['message']) != null) {
          msg = (decoded['error'] ?? decoded['message']).toString();
        }
      } catch (_) {}
      _recordFailure(
        endpoint: uri.toString(),
        method: 'GET',
        statusCode: response.statusCode,
        message: msg,
        responseBody: response.body,
        distributorId: distributorId,
      );
      return (
        ok: false,
        statusCode: response.statusCode,
        byteCount: null,
        message: msg,
      );
    } catch (e) {
      _recordFailure(
        endpoint: uri.toString(),
        method: 'GET',
        message: e.toString(),
        distributorId: distributorId,
      );
      return (
        ok: false,
        statusCode: 0,
        byteCount: null,
        message: e.toString(),
      );
    }
  }

  /// Open endpoint `/api/payments/distributor/:id` returning payment receipts
  /// including `load_details` / `load_series` / `load_no` when Load Delivery is used.
  Future<List<Map<String, dynamic>>> fetchPayments(
    String distributorId, {
    bool forceRefresh = false,
  }) async {
    final result = await _memoryCache.getOrLoad(
      'payments:$distributorId',
      () async {
        final data = await _getJson(
          '/payments/distributor/${Uri.encodeComponent(distributorId)}',
          distributorId: distributorId,
          suppressFailureLog: true,
        );
        if (data is List) {
          return data
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
    );
    return result as List<Map<String, dynamic>>;
  }

  /// Protected tenant endpoint `GET /api/load-delivery/:distributorId` returning
  /// uploaded `Mas_Delivery` loads & bills.
  Future<List<Map<String, dynamic>>> fetchLoadDeliveries(
    String distributorId, {
    required String token,
    String? salesmanId,
    bool forceRefresh = false,
  }) async {
    if (token.isEmpty) return const [];
    final smPart = (salesmanId != null && salesmanId.trim().isNotEmpty)
        ? salesmanId.trim()
        : 'all';
    final result = await _memoryCache.getOrLoad(
      'loads:$distributorId:$smPart',
      () async {
        final data = await _getJson(
          '/load-delivery/${Uri.encodeComponent(distributorId)}',
          query: {
            if (salesmanId != null && salesmanId.trim().isNotEmpty)
              'salesmanId': salesmanId.trim(),
          },
          token: token,
          distributorId: distributorId,
          suppressFailureLog: true,
        );
        if (data is Map && data['loads'] is List) {
          return (data['loads'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        return const <Map<String, dynamic>>[];
      },
      forceRefresh: forceRefresh,
    );
    return result as List<Map<String, dynamic>>;
  }

  /// Assigns a salesman and grouping mode (`none`, `company`, `route`,
  /// `company_route`) to a Load Delivery document via `PUT /api/load-delivery/:loadId/assign`.
  Future<({bool success, String message, DateTime? assignedAt})>
      assignLoadDeliverySalesman({
    required String loadId,
    required String distributorId,
    required String salesmanId,
    required String groupingMode,
    required String token,
  }) async {
    final uri = _uri('/load-delivery/${Uri.encodeComponent(loadId)}/assign');
    try {
      final response = await _client
          .put(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: json.encode({
              'distributorId': distributorId,
              'salesmanId': salesmanId,
              'groupingMode': groupingMode,
            }),
          )
          .timeout(const Duration(seconds: 25));
      final body = response.body.trim().isEmpty
          ? <String, dynamic>{}
          : json.decode(response.body);
      final ok = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          body is Map &&
          body['success'] == true;
      final msg = body is Map
          ? (body['message'] ?? (ok ? 'Load assigned' : 'Assignment failed'))
              .toString()
          : 'HTTP ${response.statusCode}';
      if (ok) {
        _memoryCache.invalidateWhere(
          (k) =>
              k.startsWith('loads:$distributorId:') ||
              k == 'load_recon:$loadId',
        );
      } else {
        _recordFailure(
          endpoint: uri.toString(),
          method: 'PUT',
          statusCode: response.statusCode,
          message: msg,
          responseBody: response.body,
          distributorId: distributorId,
        );
      }
      return (
        success: ok,
        message: msg,
        assignedAt: (body is Map && body['assignedAt'] != null)
            ? DateTime.tryParse(body['assignedAt'].toString())
            : null,
      );
    } catch (e) {
      return (success: false, message: e.toString(), assignedAt: null);
    }
  }

  /// Fetches bill-by-bill payment reconciliation for a single Load Delivery.
  Future<Map<String, dynamic>?> fetchLoadReconciliation({
    required String loadId,
    required String distributorId,
    required String token,
    bool forceRefresh = false,
  }) async {
    if (token.isEmpty) return null;
    final result = await _memoryCache.getOrLoad(
      'load_recon:$loadId',
      () async {
        final data = await _getJson(
          '/load-delivery/${Uri.encodeComponent(loadId)}/reconciliation',
          query: {'distributorId': distributorId},
          token: token,
          distributorId: distributorId,
          suppressFailureLog: true,
        );
        if (data is Map && data['success'] == true) {
          return Map<String, dynamic>.from(data);
        }
        return null;
      },
      forceRefresh: forceRefresh,
    );
    return result as Map<String, dynamic>?;
  }

  /// Fetches saved route stops (`GET /api/load-delivery/:loadId/plan`) if a
  /// salesman route plan has been created for [loadId].
  Future<({String optimizationSource, List<Map<String, dynamic>> stops})>
      fetchLoadRoutePlan({
    required String loadId,
    required String distributorId,
    required String salesmanId,
    required String token,
  }) async {
    if (token.isEmpty || salesmanId.trim().isEmpty) {
      return (optimizationSource: '', stops: const <Map<String, dynamic>>[]);
    }
    try {
      final data = await _getJson(
        '/load-delivery/${Uri.encodeComponent(loadId)}/plan',
        query: {
          'distributorId': distributorId,
          'salesmanId': salesmanId.trim(),
        },
        token: token,
        distributorId: distributorId,
        suppressFailureLog: true,
      );
      if (data is Map && data['success'] == true && data['stops'] is List) {
        return (
          optimizationSource:
              (data['optimizationSource'] ?? 'coordinate_distance').toString(),
          stops: (data['stops'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(),
        );
      }
    } catch (_) {}
    return (optimizationSource: '', stops: const <Map<String, dynamic>>[]);
  }

  void dispose() {
    _client.close();
  }
}

class HttpExceptionWithStatus implements Exception {
  final int statusCode;
  final String body;
  final String url;

  const HttpExceptionWithStatus(this.statusCode, this.body, this.url);

  @override
  String toString() => 'HTTP $statusCode from $url';
}
