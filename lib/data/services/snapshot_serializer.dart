import '../models/monitor_models.dart';

/// Compact JSON serializer for caching [MonitorSnapshot] in SharedPreferences
/// so the UI renders instantaneously on startup / login (stale-while-revalidate).
class SnapshotSerializer {
  static Map<String, dynamic> toJson(MonitorSnapshot s) {
    return {
      'isDemoMode': s.isDemoMode,
      'backendHealthy': s.backendHealthy,
      'healthLatencyMs': s.healthLatencyMs,
      'serverUrl': s.serverUrl,
      'fetchedAt': s.fetchedAt.toIso8601String(),
      'distributors': s.distributors.map(_distToJson).toList(),
      'salesmen': s.salesmen.map(_salesmanToJson).toList(),
      'orders': s.orders.take(200).map(_orderToJson).toList(),
      'products': _balancedProducts(s.products, maxTotal: 1200)
          .map(_productToJson)
          .toList(),
      'activities': s.activities.take(120).map(_activityToJson).toList(),
      'syncSummaries': s.syncSummaries.map(_syncToJson).toList(),
      'errors': s.errors.take(150).map(_errorToJson).toList(),
      'loadDeliveries': s.loadDeliveries.take(80).map(_loadToJson).toList(),
      'loadAdoptionSummaries':
          s.loadAdoptionSummaries.map(_adoptionToJson).toList(),
    };
  }

  static MonitorSnapshot? fromJson(
    Map<String, dynamic> j, {
    Set<String> resolvedErrorIds = const {},
    Map<String, String> tokens = const {},
  }) {
    try {
      final distributors = (j['distributors'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => _distFromJson(Map<String, dynamic>.from(e)))
          .toList();
      final salesmen = (j['salesmen'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => _salesmanFromJson(Map<String, dynamic>.from(e)))
          .toList();
      final orders = (j['orders'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => _orderFromJson(Map<String, dynamic>.from(e)))
          .toList();
      final products = (j['products'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => _productFromJson(Map<String, dynamic>.from(e)))
          .toList();
      final activities = (j['activities'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => _activityFromJson(Map<String, dynamic>.from(e)))
          .toList();
      final syncSummaries = (j['syncSummaries'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => _syncFromJson(Map<String, dynamic>.from(e)))
          .toList();
      final errors = (j['errors'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => _errorFromJson(
                Map<String, dynamic>.from(e),
                resolvedErrorIds: resolvedErrorIds,
              ))
          .toList();
      final loadDeliveries = (j['loadDeliveries'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => _loadFromJson(Map<String, dynamic>.from(e)))
          .toList();
      final loadAdoptionSummaries =
          (j['loadAdoptionSummaries'] as List? ?? const [])
              .whereType<Map>()
              .map((e) => _adoptionFromJson(Map<String, dynamic>.from(e)))
              .toList();

      return MonitorSnapshot(
        isDemoMode: j['isDemoMode'] == true,
        backendHealthy: j['backendHealthy'] != false,
        healthLatencyMs: j['healthLatencyMs'] as int?,
        serverUrl: (j['serverUrl'] ?? '').toString(),
        fetchedAt: parseFlexDate(j['fetchedAt']) ?? DateTime.now(),
        distributors: distributors,
        salesmen: salesmen,
        orders: orders,
        products: products,
        activities: activities,
        syncSummaries: syncSummaries,
        errors: errors,
        loadDeliveries: loadDeliveries,
        loadAdoptionSummaries: loadAdoptionSummaries,
        authenticatedDistributorTokens: tokens,
      );
    } catch (_) {
      return null;
    }
  }

  static List<ProductStockRecord> _balancedProducts(
    List<ProductStockRecord> products, {
    int maxTotal = 1200,
  }) {
    if (products.length <= maxTotal) return products;
    final byDist = <String, List<ProductStockRecord>>{};
    for (final p in products) {
      byDist.putIfAbsent(p.distributorId, () => []).add(p);
    }
    final result = <ProductStockRecord>[];
    var index = 0;
    while (result.length < maxTotal) {
      var added = false;
      for (final list in byDist.values) {
        if (index < list.length) {
          result.add(list[index]);
          added = true;
          if (result.length >= maxTotal) break;
        }
      }
      if (!added) break;
      index++;
    }
    return result;
  }

  static Map<String, dynamic> _distToJson(DistributorRecord d) => {
        'id': d.id,
        'distributorId': d.distributorId,
        'name': d.name,
        'email': d.email,
        'phone': d.phone,
        'city': d.city,
        'isActive': d.isActive,
        'createdAt': d.createdAt?.toIso8601String(),
        'salesmenCount': d.salesmenCount,
        'activeSalesmenCount': d.activeSalesmenCount,
        'customersCount': d.customersCount,
        'productsCount': d.productsCount,
        'lowStockCount': d.lowStockCount,
        'outOfStockCount': d.outOfStockCount,
        'totalOrders': d.totalOrders,
        'todayOrders': d.todayOrders,
        'pendingOrders': d.pendingOrders,
        'downloadedOrders': d.downloadedOrders,
        'totalOrderValue': d.totalOrderValue,
        'totalCollected': d.totalCollected,
        'totalOutstanding': d.totalOutstanding,
        'ordersByStatus': d.ordersByStatus,
        'lastStockUpdate': d.lastStockUpdate?.toIso8601String(),
        'lastStockUpdatedBy': d.lastStockUpdatedBy,
        'lastCustomerSync': d.lastCustomerSync?.toIso8601String(),
        'lastOrderAt': d.lastOrderAt?.toIso8601String(),
        'lastOrderDownloadAt': d.lastOrderDownloadAt?.toIso8601String(),
        'lastCollectionAt': d.lastCollectionAt?.toIso8601String(),
        'lastNotificationAt': d.lastNotificationAt?.toIso8601String(),
        'errorCount': d.errorCount,
        'syncHealthy': d.syncHealthy,
        'syncIssueSummary': d.syncIssueSummary,
      };

  static DistributorRecord _distFromJson(Map<String, dynamic> j) =>
      DistributorRecord(
        id: (j['id'] ?? '').toString(),
        distributorId: (j['distributorId'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        email: (j['email'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        city: (j['city'] ?? '').toString(),
        isActive: j['isActive'] != false,
        createdAt: parseFlexDate(j['createdAt']),
        salesmenCount: parseInt(j['salesmenCount']),
        activeSalesmenCount: parseInt(j['activeSalesmenCount']),
        customersCount: parseInt(j['customersCount']),
        productsCount: parseInt(j['productsCount']),
        lowStockCount: parseInt(j['lowStockCount']),
        outOfStockCount: parseInt(j['outOfStockCount']),
        totalOrders: parseInt(j['totalOrders']),
        todayOrders: parseInt(j['todayOrders']),
        pendingOrders: parseInt(j['pendingOrders']),
        downloadedOrders: parseInt(j['downloadedOrders']),
        totalOrderValue: parseDouble(j['totalOrderValue']),
        totalCollected: parseDouble(j['totalCollected']),
        totalOutstanding: parseDouble(j['totalOutstanding']),
        ordersByStatus: (j['ordersByStatus'] as Map? ?? const {})
            .map((k, v) => MapEntry(k.toString(), parseInt(v))),
        lastStockUpdate: parseFlexDate(j['lastStockUpdate']),
        lastStockUpdatedBy: j['lastStockUpdatedBy']?.toString(),
        lastCustomerSync: parseFlexDate(j['lastCustomerSync']),
        lastOrderAt: parseFlexDate(j['lastOrderAt']),
        lastOrderDownloadAt: parseFlexDate(j['lastOrderDownloadAt']),
        lastCollectionAt: parseFlexDate(j['lastCollectionAt']),
        lastNotificationAt: parseFlexDate(j['lastNotificationAt']),
        errorCount: parseInt(j['errorCount']),
        syncHealthy: j['syncHealthy'] != false,
        syncIssueSummary: j['syncIssueSummary']?.toString(),
      );

  static Map<String, dynamic> _salesmanToJson(SalesmanRecord s) => {
        'id': s.id,
        'salesmanCode': s.salesmanCode,
        'distributorId': s.distributorId,
        'distributorName': s.distributorName,
        'name': s.name,
        'email': s.email,
        'phone': s.phone,
        'areaAssigned': s.areaAssigned,
        'status': s.status,
        'createdAt': s.createdAt?.toIso8601String(),
        'updatedAt': s.updatedAt?.toIso8601String(),
        'permissions': s.permissions,
        'ordersCount': s.ordersCount,
        'todayOrdersCount': s.todayOrdersCount,
        'totalOrderValue': s.totalOrderValue,
        'collectionsCount': s.collectionsCount,
        'totalCollected': s.totalCollected,
        'collectionRatio': s.collectionRatio,
        'lastOrderAt': s.lastOrderAt?.toIso8601String(),
        'lastCollectionAt': s.lastCollectionAt?.toIso8601String(),
        'primaryUsage': s.primaryUsage,
        'regularity': s.regularity.index,
        'usageScore': s.usageScore,
      };

  static SalesmanRecord _salesmanFromJson(Map<String, dynamic> j) =>
      SalesmanRecord(
        id: (j['id'] ?? '').toString(),
        salesmanCode: (j['salesmanCode'] ?? '').toString(),
        distributorId: (j['distributorId'] ?? '').toString(),
        distributorName: (j['distributorName'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        email: (j['email'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        areaAssigned: (j['areaAssigned'] ?? '').toString(),
        status: (j['status'] ?? 'active').toString(),
        createdAt: parseFlexDate(j['createdAt']),
        updatedAt: parseFlexDate(j['updatedAt']),
        permissions: (j['permissions'] as Map? ?? const {})
            .map((k, v) => MapEntry(k.toString(), v == true)),
        ordersCount: parseInt(j['ordersCount']),
        todayOrdersCount: parseInt(j['todayOrdersCount']),
        totalOrderValue: parseDouble(j['totalOrderValue']),
        collectionsCount: parseInt(j['collectionsCount']),
        totalCollected: parseDouble(j['totalCollected']),
        collectionRatio: parseDouble(j['collectionRatio']),
        lastOrderAt: parseFlexDate(j['lastOrderAt']),
        lastCollectionAt: parseFlexDate(j['lastCollectionAt']),
        primaryUsage: (j['primaryUsage'] ?? 'Setup Only').toString(),
        regularity: SalesmanRegularity.values[
            parseInt(j['regularity']).clamp(0, SalesmanRegularity.values.length - 1)],
        usageScore: parseDouble(j['usageScore']),
      );

  static Map<String, dynamic> _orderToJson(OrderRecord o) => {
        'id': o.id,
        'orderNumber': o.orderNumber,
        'distributorId': o.distributorId,
        'distributorName': o.distributorName,
        'customerId': o.customerId,
        'customerName': o.customerName,
        'customerPhone': o.customerPhone,
        'areaName': o.areaName,
        'routeName': o.routeName,
        'salesmanCode': o.salesmanCode,
        'salesmanName': o.salesmanName,
        'grandTotal': o.grandTotal,
        'paidAmount': o.paidAmount,
        'dueAmount': o.dueAmount,
        'status': o.status,
        'paymentStatus': o.paymentStatus,
        'paymentMode': o.paymentMode,
        'createdAt': o.createdAt.toIso8601String(),
        'downloadedAt': o.downloadedAt?.toIso8601String(),
        'items': o.items
            .map((i) => {
                  'productId': i.productId,
                  'productName': i.productName,
                  'sku': i.sku,
                  'quantity': i.quantity,
                  'freeQty': i.freeQty,
                  'rate': i.rate,
                  'mrp': i.mrp,
                  'netAmount': i.netAmount,
                  'companyName': i.companyName,
                })
            .toList(),
      };

  static OrderRecord _orderFromJson(Map<String, dynamic> j) => OrderRecord(
        id: (j['id'] ?? '').toString(),
        orderNumber: (j['orderNumber'] ?? '').toString(),
        distributorId: (j['distributorId'] ?? '').toString(),
        distributorName: (j['distributorName'] ?? '').toString(),
        customerId: (j['customerId'] ?? '').toString(),
        customerName: (j['customerName'] ?? '').toString(),
        customerPhone: (j['customerPhone'] ?? '').toString(),
        areaName: (j['areaName'] ?? '').toString(),
        routeName: (j['routeName'] ?? '').toString(),
        salesmanCode: (j['salesmanCode'] ?? '').toString(),
        salesmanName: (j['salesmanName'] ?? '').toString(),
        grandTotal: parseDouble(j['grandTotal']),
        paidAmount: parseDouble(j['paidAmount']),
        dueAmount: parseDouble(j['dueAmount']),
        status: (j['status'] ?? 'pending').toString(),
        paymentStatus: (j['paymentStatus'] ?? 'pending').toString(),
        paymentMode: (j['paymentMode'] ?? '').toString(),
        createdAt: parseFlexDate(j['createdAt']) ?? DateTime.now(),
        downloadedAt: parseFlexDate(j['downloadedAt']),
        items: (j['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => OrderLineItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );

  static Map<String, dynamic> _productToJson(ProductStockRecord p) => {
        'id': p.id,
        'distributorId': p.distributorId,
        'distributorName': p.distributorName,
        'productName': p.productName,
        'sku': p.sku,
        'category': p.category,
        'sysCompCode': p.sysCompCode,
        'companyName': p.companyName,
        'mrp': p.mrp,
        'price': p.price,
        'stock': p.stock,
        'isActive': p.isActive,
        'createdAt': p.createdAt?.toIso8601String(),
        'updatedAt': p.updatedAt?.toIso8601String(),
        'updatedBy': p.updatedBy,
      };

  static ProductStockRecord _productFromJson(Map<String, dynamic> j) =>
      ProductStockRecord(
        id: (j['id'] ?? '').toString(),
        distributorId: (j['distributorId'] ?? '').toString(),
        distributorName: (j['distributorName'] ?? '').toString(),
        productName: (j['productName'] ?? '').toString(),
        sku: (j['sku'] ?? '').toString(),
        category: (j['category'] ?? 'General').toString(),
        sysCompCode: (j['sysCompCode'] ?? '').toString(),
        companyName: (j['companyName'] ?? '').toString(),
        mrp: parseDouble(j['mrp']),
        price: parseDouble(j['price']),
        stock: parseInt(j['stock']),
        isActive: j['isActive'] != false,
        createdAt: parseFlexDate(j['createdAt']),
        updatedAt: parseFlexDate(j['updatedAt']),
        updatedBy: (j['updatedBy'] ?? '').toString(),
      );

  static Map<String, dynamic> _activityToJson(ActivityEvent a) => {
        'id': a.id,
        'kind': a.kind.index,
        'title': a.title,
        'subtitle': a.subtitle,
        'distributorId': a.distributorId,
        'distributorName': a.distributorName,
        'salesmanCode': a.salesmanCode,
        'timestamp': a.timestamp.toIso8601String(),
        'badgeLabel': a.badgeLabel,
        'linkedErrorId': a.linkedErrorId,
      };

  static ActivityEvent _activityFromJson(Map<String, dynamic> j) =>
      ActivityEvent(
        id: (j['id'] ?? '').toString(),
        kind: ActivityKind.values[
            parseInt(j['kind']).clamp(0, ActivityKind.values.length - 1)],
        title: (j['title'] ?? '').toString(),
        subtitle: (j['subtitle'] ?? '').toString(),
        distributorId: (j['distributorId'] ?? '').toString(),
        distributorName: (j['distributorName'] ?? '').toString(),
        salesmanCode: j['salesmanCode']?.toString(),
        timestamp: parseFlexDate(j['timestamp']) ?? DateTime.now(),
        badgeLabel: (j['badgeLabel'] ?? '').toString(),
        linkedErrorId: j['linkedErrorId']?.toString(),
      );

  static Map<String, dynamic> _syncToJson(SyncDistributorSummary s) => {
        'distributorId': s.distributorId,
        'distributorName': s.distributorName,
        'lastStockUpdate': s.lastStockUpdate?.toIso8601String(),
        'stockUpdatedBy': s.stockUpdatedBy,
        'productsUpdatedInLatestBatch': s.productsUpdatedInLatestBatch,
        'totalProducts': s.totalProducts,
        'lastCustomerImport': s.lastCustomerImport?.toIso8601String(),
        'totalCustomers': s.totalCustomers,
        'lastOrderDownload': s.lastOrderDownload?.toIso8601String(),
        'pendingDownloadOrders': s.pendingDownloadOrders,
        'productSyncStateOk': s.productSyncStateOk,
        'productSyncStateMessage': s.productSyncStateMessage,
        'customerSyncStateOk': s.customerSyncStateOk,
        'customerSyncStateMessage': s.customerSyncStateMessage,
        'productUploadIssueCount': s.productUploadIssueCount,
        'stockUploadIssueCount': s.stockUploadIssueCount,
        'partyUploadIssueCount': s.partyUploadIssueCount,
      };

  static SyncDistributorSummary _syncFromJson(Map<String, dynamic> j) =>
      SyncDistributorSummary(
        distributorId: (j['distributorId'] ?? '').toString(),
        distributorName: (j['distributorName'] ?? '').toString(),
        lastStockUpdate: parseFlexDate(j['lastStockUpdate']),
        stockUpdatedBy: j['stockUpdatedBy']?.toString(),
        productsUpdatedInLatestBatch:
            parseInt(j['productsUpdatedInLatestBatch']),
        totalProducts: parseInt(j['totalProducts']),
        lastCustomerImport: parseFlexDate(j['lastCustomerImport']),
        totalCustomers: parseInt(j['totalCustomers']),
        lastOrderDownload: parseFlexDate(j['lastOrderDownload']),
        pendingDownloadOrders: parseInt(j['pendingDownloadOrders']),
        productSyncStateOk: j['productSyncStateOk'] != false,
        productSyncStateMessage: j['productSyncStateMessage']?.toString(),
        customerSyncStateOk: j['customerSyncStateOk'] != false,
        customerSyncStateMessage: j['customerSyncStateMessage']?.toString(),
        productUploadIssueCount: parseInt(j['productUploadIssueCount']),
        stockUploadIssueCount: parseInt(j['stockUploadIssueCount']),
        partyUploadIssueCount: parseInt(j['partyUploadIssueCount']),
      );

  static Map<String, dynamic> _errorToJson(MonitorErrorRecord e) => {
        'id': e.id,
        'code': e.code,
        'title': e.title,
        'summary': e.summary,
        'severity': e.severity.index,
        'category': e.category.index,
        'detectedAt': e.detectedAt.toIso8601String(),
        'distributorId': e.distributorId,
        'distributorName': e.distributorName,
        'distributorUsageTier': e.distributorUsageTier.index,
        'distributorTotalOrders': e.distributorTotalOrders,
        'distributorTodayOrders': e.distributorTodayOrders,
        'distributorActiveSalesmen': e.distributorActiveSalesmen,
        'distributorLastActiveAt':
            e.distributorLastActiveAt?.toIso8601String(),
        'salesmanCode': e.salesmanCode,
        'salesmanName': e.salesmanName,
        'salesmanOrdersCount': e.salesmanOrdersCount,
        'salesmanLastActiveAt': e.salesmanLastActiveAt?.toIso8601String(),
        'orderNumber': e.orderNumber,
        'sku': e.sku,
        'endpoint': e.endpoint,
        'httpStatus': e.httpStatus,
        'rootCause': e.rootCause,
        'resolutionSteps': e.resolutionSteps,
        'technicalContext': e.technicalContext,
      };

  static MonitorErrorRecord _errorFromJson(
    Map<String, dynamic> j, {
    required Set<String> resolvedErrorIds,
  }) {
    final id = (j['id'] ?? '').toString();
    return MonitorErrorRecord(
      id: id,
      code: (j['code'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      summary: (j['summary'] ?? '').toString(),
      severity: ErrorSeverity.values[
          parseInt(j['severity']).clamp(0, ErrorSeverity.values.length - 1)],
      category: ErrorCategory.values[
          parseInt(j['category']).clamp(0, ErrorCategory.values.length - 1)],
      detectedAt: parseFlexDate(j['detectedAt']) ?? DateTime.now(),
      distributorId: (j['distributorId'] ?? '').toString(),
      distributorName: (j['distributorName'] ?? '').toString(),
      distributorUsageTier: DistributorUsageTier.values[
          parseInt(j['distributorUsageTier'])
              .clamp(0, DistributorUsageTier.values.length - 1)],
      distributorTotalOrders: parseInt(j['distributorTotalOrders']),
      distributorTodayOrders: parseInt(j['distributorTodayOrders']),
      distributorActiveSalesmen: parseInt(j['distributorActiveSalesmen']),
      distributorLastActiveAt: parseFlexDate(j['distributorLastActiveAt']),
      salesmanCode: j['salesmanCode']?.toString(),
      salesmanName: j['salesmanName']?.toString(),
      salesmanOrdersCount: j['salesmanOrdersCount'] as int?,
      salesmanLastActiveAt: parseFlexDate(j['salesmanLastActiveAt']),
      orderNumber: j['orderNumber']?.toString(),
      sku: j['sku']?.toString(),
      endpoint: j['endpoint']?.toString(),
      httpStatus: j['httpStatus'] as int?,
      rootCause: (j['rootCause'] ?? '').toString(),
      resolutionSteps: (j['resolutionSteps'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      technicalContext: (j['technicalContext'] as Map? ?? const {})
          .map((k, v) => MapEntry(k.toString(), v)),
      isResolved: resolvedErrorIds.contains(id),
    );
  }

  static Map<String, dynamic> _loadToJson(LoadDeliveryRecord l) => {
        'id': l.id,
        'distributorId': l.distributorId,
        'distributorName': l.distributorName,
        'loadSeries': l.loadSeries,
        'loadNo': l.loadNo,
        'uploadedAt': l.uploadedAt?.toIso8601String(),
        'assignedSalesmanId': l.assignedSalesmanId,
        'assignedSalesmanName': l.assignedSalesmanName,
        'assignedAt': l.assignedAt?.toIso8601String(),
        'assignmentStatus': l.assignmentStatus,
        'groupingMode': l.groupingMode,
        'bills': l.bills
            .map((b) => {
                  'TrnSeries': b.trnSeries,
                  'TrnNo': b.trnNo,
                  'SysAcCode': b.sysAcCode,
                  'AcName': b.acName,
                  'BillAmount': b.billAmount,
                  'CompanyId': b.companyId,
                  'CompanyName': b.companyName,
                  'RouteId': b.routeId,
                  'RouteName': b.routeName,
                  'GeoLatitude': b.geoLatitude,
                  'GeoLongitude': b.geoLongitude,
                  'delivery_status': b.deliveryStatus,
                  'delivered_at': b.deliveredAt?.toIso8601String(),
                  'payment_status': b.paymentStatus,
                  'paid_amount': b.paidAmount,
                  'balance_amount': b.balanceAmount,
                  'delivery_exception': b.deliveryExceptionReason,
                  'distance_from_store_meters': b.distanceFromStoreMeters,
                })
            .toList(),
      };

  static LoadDeliveryRecord _loadFromJson(Map<String, dynamic> j) =>
      LoadDeliveryRecord.fromJson(
        j,
        distributorId: (j['distributorId'] ?? '').toString(),
        distributorName: (j['distributorName'] ?? '').toString(),
      );

  static Map<String, dynamic> _adoptionToJson(LoadDeliveryAdoptionSummary a) =>
      {
        'distributorId': a.distributorId,
        'distributorName': a.distributorName,
        'distributorUsageTier': a.distributorUsageTier.index,
        'hasLoadDeliveryToken': a.hasLoadDeliveryToken,
        'loadsCount': a.loadsCount,
        'assignedLoadsCount': a.assignedLoadsCount,
        'unassignedLoadsCount': a.unassignedLoadsCount,
        'totalBillsCount': a.totalBillsCount,
        'deliveredBillsCount': a.deliveredBillsCount,
        'totalLoadAmount': a.totalLoadAmount,
        'loadPaymentsCount': a.loadPaymentsCount,
        'loadPaymentTotal': a.loadPaymentTotal,
        'distinctLoadsFromPayments': a.distinctLoadsFromPayments,
        'lastLoadActivityAt': a.lastLoadActivityAt?.toIso8601String(),
      };

  static LoadDeliveryAdoptionSummary _adoptionFromJson(
          Map<String, dynamic> j) =>
      LoadDeliveryAdoptionSummary(
        distributorId: (j['distributorId'] ?? '').toString(),
        distributorName: (j['distributorName'] ?? '').toString(),
        distributorUsageTier: DistributorUsageTier.values[
            parseInt(j['distributorUsageTier'])
                .clamp(0, DistributorUsageTier.values.length - 1)],
        hasLoadDeliveryToken: j['hasLoadDeliveryToken'] == true,
        loadsCount: parseInt(j['loadsCount']),
        assignedLoadsCount: parseInt(j['assignedLoadsCount']),
        unassignedLoadsCount: parseInt(j['unassignedLoadsCount']),
        totalBillsCount: parseInt(j['totalBillsCount']),
        deliveredBillsCount: parseInt(j['deliveredBillsCount']),
        totalLoadAmount: parseDouble(j['totalLoadAmount']),
        loadPaymentsCount: parseInt(j['loadPaymentsCount']),
        loadPaymentTotal: parseDouble(j['loadPaymentTotal']),
        distinctLoadsFromPayments: parseInt(j['distinctLoadsFromPayments']),
        lastLoadActivityAt: parseFlexDate(j['lastLoadActivityAt']),
      );
}
