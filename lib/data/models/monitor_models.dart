// Core domain models for Total Solution Monitoring App.
// Designed around the exact MongoDB collections & Express endpoints in
// TotalMobileApp/totalsolution/backend/server.js.

DateTime? parseFlexDate(dynamic raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw;
  final str = raw.toString().trim();
  if (str.isEmpty) return null;
  return DateTime.tryParse(str);
}

double parseDouble(dynamic raw, [double fallback = 0]) {
  if (raw == null) return fallback;
  if (raw is num) return raw.toDouble();
  return double.tryParse(raw.toString().trim()) ?? fallback;
}

int parseInt(dynamic raw, [int fallback = 0]) {
  if (raw == null) return fallback;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw.toString().trim()) ?? fallback;
}

enum DistributorUsageTier { active, low, dormant }

class DistributorRecord {
  final String id;
  final String distributorId;
  final String name;
  final String email;
  final String phone;
  final String city;
  final bool isActive;
  final DateTime? createdAt;

  // Aggregated monitoring metrics
  final int salesmenCount;
  final int activeSalesmenCount;
  final int customersCount;
  final int productsCount;
  final int lowStockCount;
  final int outOfStockCount;
  final int totalOrders;
  final int todayOrders;
  final int pendingOrders;
  final int downloadedOrders;
  final double totalOrderValue;
  final double totalCollected;
  final double totalOutstanding;
  final Map<String, int> ordersByStatus;
  final DateTime? lastStockUpdate;
  final String? lastStockUpdatedBy;
  final DateTime? lastCustomerSync;
  final DateTime? lastOrderAt;
  final DateTime? lastOrderDownloadAt;
  final DateTime? lastCollectionAt;
  final DateTime? lastNotificationAt;
  final int errorCount;
  final bool syncHealthy;
  final String? syncIssueSummary;

  const DistributorRecord({
    required this.id,
    required this.distributorId,
    required this.name,
    required this.email,
    required this.phone,
    this.city = '',
    this.isActive = true,
    this.createdAt,
    this.salesmenCount = 0,
    this.activeSalesmenCount = 0,
    this.customersCount = 0,
    this.productsCount = 0,
    this.lowStockCount = 0,
    this.outOfStockCount = 0,
    this.totalOrders = 0,
    this.todayOrders = 0,
    this.pendingOrders = 0,
    this.downloadedOrders = 0,
    this.totalOrderValue = 0,
    this.totalCollected = 0,
    this.totalOutstanding = 0,
    this.ordersByStatus = const {},
    this.lastStockUpdate,
    this.lastStockUpdatedBy,
    this.lastCustomerSync,
    this.lastOrderAt,
    this.lastOrderDownloadAt,
    this.lastCollectionAt,
    this.lastNotificationAt,
    this.errorCount = 0,
    this.syncHealthy = true,
    this.syncIssueSummary,
  });

  /// Most recent operational timestamp across orders, collections, stock sync,
  /// order downloads, and notifications.
  DateTime? get lastActivityAt {
    final candidates = [
      lastOrderAt,
      lastCollectionAt,
      lastStockUpdate,
      lastOrderDownloadAt,
      lastNotificationAt,
    ].whereType<DateTime>();
    if (candidates.isEmpty) return createdAt;
    return candidates.reduce((a, b) => a.isAfter(b) ? a : b);
  }

  DistributorUsageTier get usageTier {
    if (!isActive) return DistributorUsageTier.dormant;
    final last = lastActivityAt;
    if (last == null) return DistributorUsageTier.dormant;
    final daysSince = DateTime.now().difference(last).inDays;
    if (todayOrders > 0 ||
        (daysSince <= 14 && (totalOrders > 0 || activeSalesmenCount > 0))) {
      return DistributorUsageTier.active;
    }
    if (daysSince <= 30 && (totalOrders > 0 || productsCount > 0)) {
      return DistributorUsageTier.low;
    }
    return DistributorUsageTier.dormant;
  }

  bool get isActivelyUsing => usageTier == DistributorUsageTier.active;

  String get usageTierLabel {
    switch (usageTier) {
      case DistributorUsageTier.active:
        return 'Actively Using';
      case DistributorUsageTier.low:
        return 'Low Activity';
      case DistributorUsageTier.dormant:
        return 'Dormant';
    }
  }

  factory DistributorRecord.fromJson(Map<String, dynamic> json) {
    return DistributorRecord(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      distributorId: (json['distributor_id'] ?? json['distributorId'] ?? '')
          .toString(),
      name: (json['name'] ?? json['fullName'] ?? 'Unnamed Distributor')
          .toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? json['phoneNumber'] ?? '').toString(),
      city: (json['city'] ?? json['address'] ?? json['area'] ?? '').toString(),
      isActive: json['isActive'] != false,
      createdAt: parseFlexDate(json['created_at'] ?? json['createdAt']),
    );
  }

  DistributorRecord copyWith({
    int? salesmenCount,
    int? activeSalesmenCount,
    int? customersCount,
    int? productsCount,
    int? lowStockCount,
    int? outOfStockCount,
    int? totalOrders,
    int? todayOrders,
    int? pendingOrders,
    int? downloadedOrders,
    double? totalOrderValue,
    double? totalCollected,
    double? totalOutstanding,
    Map<String, int>? ordersByStatus,
    DateTime? lastStockUpdate,
    String? lastStockUpdatedBy,
    DateTime? lastCustomerSync,
    DateTime? lastOrderAt,
    DateTime? lastOrderDownloadAt,
    DateTime? lastCollectionAt,
    DateTime? lastNotificationAt,
    int? errorCount,
    bool? syncHealthy,
    String? syncIssueSummary,
  }) {
    return DistributorRecord(
      id: id,
      distributorId: distributorId,
      name: name,
      email: email,
      phone: phone,
      city: city,
      isActive: isActive,
      createdAt: createdAt,
      salesmenCount: salesmenCount ?? this.salesmenCount,
      activeSalesmenCount: activeSalesmenCount ?? this.activeSalesmenCount,
      customersCount: customersCount ?? this.customersCount,
      productsCount: productsCount ?? this.productsCount,
      lowStockCount: lowStockCount ?? this.lowStockCount,
      outOfStockCount: outOfStockCount ?? this.outOfStockCount,
      totalOrders: totalOrders ?? this.totalOrders,
      todayOrders: todayOrders ?? this.todayOrders,
      pendingOrders: pendingOrders ?? this.pendingOrders,
      downloadedOrders: downloadedOrders ?? this.downloadedOrders,
      totalOrderValue: totalOrderValue ?? this.totalOrderValue,
      totalCollected: totalCollected ?? this.totalCollected,
      totalOutstanding: totalOutstanding ?? this.totalOutstanding,
      ordersByStatus: ordersByStatus ?? this.ordersByStatus,
      lastStockUpdate: lastStockUpdate ?? this.lastStockUpdate,
      lastStockUpdatedBy: lastStockUpdatedBy ?? this.lastStockUpdatedBy,
      lastCustomerSync: lastCustomerSync ?? this.lastCustomerSync,
      lastOrderAt: lastOrderAt ?? this.lastOrderAt,
      lastOrderDownloadAt: lastOrderDownloadAt ?? this.lastOrderDownloadAt,
      lastCollectionAt: lastCollectionAt ?? this.lastCollectionAt,
      lastNotificationAt: lastNotificationAt ?? this.lastNotificationAt,
      errorCount: errorCount ?? this.errorCount,
      syncHealthy: syncHealthy ?? this.syncHealthy,
      syncIssueSummary: syncIssueSummary ?? this.syncIssueSummary,
    );
  }
}

enum SalesmanRegularity { regular, occasional, idle, inactive }

class SalesmanRecord {
  final String id;
  final String salesmanCode; // salesman_id (SSMcode used in Desktop ERP!)
  final String distributorId;
  final String distributorName;
  final String name;
  final String email;
  final String phone;
  final String areaAssigned;
  final String status;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final Map<String, bool> permissions;

  // Computed usage & activity telemetry
  final int ordersCount;
  final int todayOrdersCount;
  final double totalOrderValue;
  final int collectionsCount;
  final double totalCollected;
  final double collectionRatio;
  final DateTime? lastOrderAt;
  final DateTime? lastCollectionAt;
  final String primaryUsage; // e.g. "Orders & Collections", "Order Taking", "Collections Only", "Not Used Yet"
  final SalesmanRegularity regularity;
  final double usageScore; // 0.0 to 1.0

  const SalesmanRecord({
    required this.id,
    required this.salesmanCode,
    required this.distributorId,
    required this.distributorName,
    required this.name,
    required this.email,
    required this.phone,
    this.areaAssigned = '',
    this.status = 'active',
    this.createdAt,
    this.updatedAt,
    this.permissions = const {},
    this.ordersCount = 0,
    this.todayOrdersCount = 0,
    this.totalOrderValue = 0,
    this.collectionsCount = 0,
    this.totalCollected = 0,
    this.collectionRatio = 0,
    this.lastOrderAt,
    this.lastCollectionAt,
    this.primaryUsage = 'Setup Only',
    this.regularity = SalesmanRegularity.idle,
    this.usageScore = 0,
  });

  bool get isActive => status.toLowerCase() != 'inactive';

  DateTime? get lastActiveAt {
    if (lastOrderAt == null) return lastCollectionAt;
    if (lastCollectionAt == null) return lastOrderAt;
    return lastOrderAt!.isAfter(lastCollectionAt!)
        ? lastOrderAt
        : lastCollectionAt;
  }

  factory SalesmanRecord.fromJson(
    Map<String, dynamic> json, {
    required String distributorId,
    required String distributorName,
  }) {
    final rawPerms = json['permissions'];
    final parsedPerms = <String, bool>{};
    if (rawPerms is Map) {
      for (final entry in rawPerms.entries) {
        parsedPerms[entry.key.toString()] = entry.value == true;
      }
    }

    return SalesmanRecord(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      salesmanCode:
          (json['salesman_id'] ?? json['code'] ?? '').toString().trim(),
      distributorId:
          (json['distributor_id'] ?? json['distributorId'] ?? distributorId)
              .toString(),
      distributorName: distributorName,
      name: (json['name'] ?? json['fullName'] ?? 'Unnamed Salesman')
          .toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? json['phoneNumber'] ?? '').toString(),
      areaAssigned: (json['area_assigned'] ?? json['area'] ?? json['route'] ?? '')
          .toString(),
      status: (json['status'] ?? 'active').toString(),
      createdAt: parseFlexDate(json['created_at'] ?? json['createdAt']),
      updatedAt: parseFlexDate(json['updated_at'] ?? json['updatedAt']),
      permissions: parsedPerms,
    );
  }

  SalesmanRecord copyWith({
    Map<String, bool>? permissions,
    int? ordersCount,
    int? todayOrdersCount,
    double? totalOrderValue,
    int? collectionsCount,
    double? totalCollected,
    double? collectionRatio,
    DateTime? lastOrderAt,
    DateTime? lastCollectionAt,
    String? primaryUsage,
    SalesmanRegularity? regularity,
    double? usageScore,
  }) {
    return SalesmanRecord(
      id: id,
      salesmanCode: salesmanCode,
      distributorId: distributorId,
      distributorName: distributorName,
      name: name,
      email: email,
      phone: phone,
      areaAssigned: areaAssigned,
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt,
      permissions: permissions ?? this.permissions,
      ordersCount: ordersCount ?? this.ordersCount,
      todayOrdersCount: todayOrdersCount ?? this.todayOrdersCount,
      totalOrderValue: totalOrderValue ?? this.totalOrderValue,
      collectionsCount: collectionsCount ?? this.collectionsCount,
      totalCollected: totalCollected ?? this.totalCollected,
      collectionRatio: collectionRatio ?? this.collectionRatio,
      lastOrderAt: lastOrderAt ?? this.lastOrderAt,
      lastCollectionAt: lastCollectionAt ?? this.lastCollectionAt,
      primaryUsage: primaryUsage ?? this.primaryUsage,
      regularity: regularity ?? this.regularity,
      usageScore: usageScore ?? this.usageScore,
    );
  }
}

class OrderLineItem {
  final String productId;
  final String productName;
  final String sku;
  final int quantity;
  final int freeQty;
  final double rate;
  final double mrp;
  final double netAmount;
  final String companyName;

  const OrderLineItem({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.quantity,
    this.freeQty = 0,
    required this.rate,
    required this.mrp,
    required this.netAmount,
    this.companyName = '',
  });

  factory OrderLineItem.fromJson(Map<String, dynamic> json) {
    final qty = parseInt(json['quantity'] ?? json['qty']);
    final rate = parseDouble(json['rate'] ?? json['price']);
    return OrderLineItem(
      productId: (json['productId'] ?? json['product_id'] ?? '').toString(),
      productName: (json['productName'] ?? json['name'] ?? 'Item').toString(),
      sku: (json['sku'] ?? json['productCode'] ?? '').toString(),
      quantity: qty,
      freeQty: parseInt(json['freeQty'] ?? json['free_qty']),
      rate: rate,
      mrp: parseDouble(json['mrp']),
      netAmount: parseDouble(json['netAmt'] ?? json['amount'], qty * rate),
      companyName: (json['companyName'] ?? json['sysCompCode'] ?? '').toString(),
    );
  }
}

class OrderRecord {
  final String id;
  final String orderNumber;
  final String distributorId;
  final String distributorName;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String areaName;
  final String routeName;
  final String salesmanCode;
  final String salesmanName;
  final double grandTotal;
  final double paidAmount;
  final double dueAmount;
  final String status;
  final String paymentStatus;
  final String paymentMode;
  final DateTime createdAt;
  final DateTime? downloadedAt;
  final List<OrderLineItem> items;

  const OrderRecord({
    required this.id,
    required this.orderNumber,
    required this.distributorId,
    required this.distributorName,
    required this.customerId,
    required this.customerName,
    this.customerPhone = '',
    this.areaName = '',
    this.routeName = '',
    required this.salesmanCode,
    required this.salesmanName,
    required this.grandTotal,
    this.paidAmount = 0,
    this.dueAmount = 0,
    required this.status,
    this.paymentStatus = 'pending',
    this.paymentMode = '',
    required this.createdAt,
    this.downloadedAt,
    this.items = const [],
  });

  bool get isDownloaded {
    final s = status.toLowerCase();
    return s == 'downloaded' ||
        s == 'delivered' ||
        s == 'completed' ||
        s == 'synced' ||
        downloadedAt != null;
  }

  bool get isExportReady =>
      salesmanCode.trim().isNotEmpty &&
      customerId.trim().isNotEmpty &&
      items.isNotEmpty &&
      items.every((i) => i.sku.trim().isNotEmpty);

  List<String> get exportWarnings {
    final warnings = <String>[];
    if (salesmanCode.trim().isEmpty) {
      warnings.add('Missing SSMcode (salesman_id) for Desktop ERP linking');
    }
    if (customerId.trim().isEmpty) {
      warnings.add('Missing Party code (customerId)');
    }
    if (items.isEmpty) {
      warnings.add('Order has 0 line items');
    } else {
      final missingSku = items.where((i) => i.sku.trim().isEmpty).length;
      final zeroMrp = items.where((i) => i.mrp <= 0).length;
      if (missingSku > 0) {
        warnings.add('$missingSku item(s) missing Product SKU');
      }
      if (zeroMrp > 0) {
        warnings.add('$zeroMrp item(s) have MRP = 0');
      }
    }
    return warnings;
  }

  factory OrderRecord.fromJson(
    Map<String, dynamic> json, {
    required String distributorId,
    required String distributorName,
  }) {
    final rawItems = json['items'];
    final parsedItems = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map((e) => OrderLineItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <OrderLineItem>[];

    final grandTotal = parseDouble(json['grand_total'] ?? json['totalAmount']);
    final paidAmount = parseDouble(json['paidAmount']);
    final dueAmount = json['dueAmount'] != null
        ? parseDouble(json['dueAmount'])
        : (grandTotal - paidAmount).clamp(0.0, double.infinity);

    final rawStatus =
        (json['status'] ?? json['download_status'] ?? 'pending')
            .toString()
            .trim()
            .toLowerCase();
    final dlStatus =
        (json['download_status'] ?? '').toString().trim().toLowerCase();
    final effectiveStatus =
        (rawStatus == 'pending' && dlStatus == 'downloaded')
            ? 'downloaded'
            : rawStatus;

    return OrderRecord(
      id: (json['_id'] ?? json['id'] ?? json['orderNumber'] ?? '').toString(),
      orderNumber:
          (json['orderNumber'] ?? json['order_id'] ?? '').toString().trim(),
      distributorId:
          (json['distributor_id'] ?? json['distributorId'] ?? distributorId)
              .toString(),
      distributorName: distributorName,
      customerId: (json['customerId'] ?? json['customer_id'] ?? '').toString(),
      customerName: (json['customerName'] ?? 'Customer').toString(),
      customerPhone: (json['customerPhone'] ?? '').toString(),
      areaName: (json['areaName'] ?? '').toString(),
      routeName: (json['routeName'] ?? '').toString(),
      salesmanCode: (json['salesman_id'] ??
              json['salesmanId'] ??
              json['salesman_code'] ??
              json['ssmCode'] ??
              '')
          .toString()
          .trim(),
      salesmanName: (json['salesmanName'] ?? '').toString(),
      grandTotal: grandTotal,
      paidAmount: paidAmount,
      dueAmount: dueAmount,
      status: effectiveStatus,
      paymentStatus: (json['payment_status'] ?? 'pending').toString(),
      paymentMode: (json['paymentMode'] ?? json['payment_method'] ?? '')
          .toString(),
      createdAt: parseFlexDate(
              json['createdAt'] ?? json['order_date'] ?? json['created_at']) ??
          DateTime.now(),
      downloadedAt: parseFlexDate(json['downloadedAt']),
      items: parsedItems,
    );
  }
}

class ProductStockRecord {
  final String id;
  final String distributorId;
  final String distributorName;
  final String productName;
  final String sku;
  final String category;
  final String sysCompCode;
  final String companyName;
  final double mrp;
  final double price;
  final int stock;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String updatedBy;

  const ProductStockRecord({
    required this.id,
    required this.distributorId,
    required this.distributorName,
    required this.productName,
    required this.sku,
    this.category = 'General',
    this.sysCompCode = '',
    this.companyName = '',
    required this.mrp,
    required this.price,
    required this.stock,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
    this.updatedBy = '',
  });

  bool get isOutOfStock => stock <= 0;
  bool get isLowStock => stock > 0 && stock <= 10;
  bool get isInStock => stock > 10;
  double get stockValue => (stock > 0 ? stock : 0) * price;

  String get stockStatusLabel {
    if (stock <= 0) return 'Out of Stock';
    if (stock <= 10) return 'Low Stock';
    return 'In Stock';
  }

  factory ProductStockRecord.fromJson(
    Map<String, dynamic> json, {
    required String distributorId,
    required String distributorName,
  }) {
    final stockVal = parseInt(json['stock'] ?? json['stockQuantity']);
    return ProductStockRecord(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      distributorId:
          (json['distributorId'] ?? json['distributor_id'] ?? distributorId)
              .toString(),
      distributorName: distributorName,
      productName:
          (json['productName'] ?? json['name'] ?? 'Unnamed Product').toString(),
      sku: (json['sku'] ?? '').toString(),
      category: (json['category'] ?? 'General').toString(),
      sysCompCode:
          (json['sysCompCode'] ?? json['sys_comp_code'] ?? '').toString(),
      companyName: (json['companyName'] ??
              json['company_name'] ??
              json['companyCode'] ??
              '')
          .toString(),
      mrp: parseDouble(json['mrp']),
      price: parseDouble(json['price']),
      stock: stockVal,
      isActive: json['isActive'] != false,
      createdAt: parseFlexDate(json['createdAt'] ?? json['created_at']),
      updatedAt: parseFlexDate(json['updatedAt'] ?? json['updated_at']),
      updatedBy: (json['updatedBy'] ?? json['createdBy'] ?? '').toString(),
    );
  }
}

enum ActivityKind {
  stockUpdate,
  masterImport,
  newOrder,
  orderDownload,
  paymentCollected,
  salesmanAdded,
  distributorActivated,
  syncError,
}

class ActivityEvent {
  final String id;
  final ActivityKind kind;
  final String title;
  final String subtitle;
  final String distributorId;
  final String distributorName;
  final String? salesmanCode;
  final DateTime timestamp;
  final String badgeLabel;
  final String? linkedErrorId;

  const ActivityEvent({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.distributorId,
    required this.distributorName,
    this.salesmanCode,
    required this.timestamp,
    required this.badgeLabel,
    this.linkedErrorId,
  });
}

enum ErrorSeverity { critical, warning, info }

enum ErrorCategory {
  orderDownload,
  desktopSync,
  salesmanLinking,
  stockIntegrity,
  apiNetwork,
}

class MonitorErrorRecord {
  final String id;
  final String code;
  final String title;
  final String summary;
  final ErrorSeverity severity;
  final ErrorCategory category;
  final DateTime detectedAt;
  final String distributorId;
  final String distributorName;
  final DistributorUsageTier distributorUsageTier;
  final int distributorTotalOrders;
  final int distributorTodayOrders;
  final int distributorActiveSalesmen;
  final DateTime? distributorLastActiveAt;
  final String? salesmanCode;
  final String? salesmanName;
  final int? salesmanOrdersCount;
  final DateTime? salesmanLastActiveAt;
  final String? orderNumber;
  final String? sku;
  final String? endpoint;
  final int? httpStatus;
  final String rootCause;
  final List<String> resolutionSteps;
  final Map<String, dynamic> technicalContext;
  final bool isResolved;

  const MonitorErrorRecord({
    required this.id,
    required this.code,
    required this.title,
    required this.summary,
    required this.severity,
    required this.category,
    required this.detectedAt,
    required this.distributorId,
    required this.distributorName,
    this.distributorUsageTier = DistributorUsageTier.active,
    this.distributorTotalOrders = 0,
    this.distributorTodayOrders = 0,
    this.distributorActiveSalesmen = 0,
    this.distributorLastActiveAt,
    this.salesmanCode,
    this.salesmanName,
    this.salesmanOrdersCount,
    this.salesmanLastActiveAt,
    this.orderNumber,
    this.sku,
    this.endpoint,
    this.httpStatus,
    required this.rootCause,
    required this.resolutionSteps,
    this.technicalContext = const {},
    this.isResolved = false,
  });

  bool get isActiveAccount =>
      distributorUsageTier == DistributorUsageTier.active;

  MonitorErrorRecord copyWith({
    bool? isResolved,
    DistributorUsageTier? distributorUsageTier,
    int? distributorTotalOrders,
    int? distributorTodayOrders,
    int? distributorActiveSalesmen,
    DateTime? distributorLastActiveAt,
    String? salesmanName,
    int? salesmanOrdersCount,
    DateTime? salesmanLastActiveAt,
  }) {
    return MonitorErrorRecord(
      id: id,
      code: code,
      title: title,
      summary: summary,
      severity: severity,
      category: category,
      detectedAt: detectedAt,
      distributorId: distributorId,
      distributorName: distributorName,
      distributorUsageTier: distributorUsageTier ?? this.distributorUsageTier,
      distributorTotalOrders:
          distributorTotalOrders ?? this.distributorTotalOrders,
      distributorTodayOrders:
          distributorTodayOrders ?? this.distributorTodayOrders,
      distributorActiveSalesmen:
          distributorActiveSalesmen ?? this.distributorActiveSalesmen,
      distributorLastActiveAt:
          distributorLastActiveAt ?? this.distributorLastActiveAt,
      salesmanCode: salesmanCode,
      salesmanName: salesmanName ?? this.salesmanName,
      salesmanOrdersCount: salesmanOrdersCount ?? this.salesmanOrdersCount,
      salesmanLastActiveAt: salesmanLastActiveAt ?? this.salesmanLastActiveAt,
      orderNumber: orderNumber,
      sku: sku,
      endpoint: endpoint,
      httpStatus: httpStatus,
      rootCause: rootCause,
      resolutionSteps: resolutionSteps,
      technicalContext: technicalContext,
      isResolved: isResolved ?? this.isResolved,
    );
  }
}

class SyncDistributorSummary {
  final String distributorId;
  final String distributorName;
  final DateTime? lastStockUpdate;
  final String? stockUpdatedBy;
  final int productsUpdatedInLatestBatch;
  final int totalProducts;
  final DateTime? lastCustomerImport;
  final int totalCustomers;
  final DateTime? lastOrderDownload;
  final int pendingDownloadOrders;
  final bool productSyncStateOk;
  final String? productSyncStateMessage;
  final bool customerSyncStateOk;
  final String? customerSyncStateMessage;

  const SyncDistributorSummary({
    required this.distributorId,
    required this.distributorName,
    this.lastStockUpdate,
    this.stockUpdatedBy,
    this.productsUpdatedInLatestBatch = 0,
    this.totalProducts = 0,
    this.lastCustomerImport,
    this.totalCustomers = 0,
    this.lastOrderDownload,
    this.pendingDownloadOrders = 0,
    this.productSyncStateOk = true,
    this.productSyncStateMessage,
    this.customerSyncStateOk = true,
    this.customerSyncStateMessage,
  });
}

class MonitorSnapshot {
  final bool isDemoMode;
  final bool backendHealthy;
  final int? healthLatencyMs;
  final String serverUrl;
  final DateTime fetchedAt;
  final List<DistributorRecord> distributors;
  final List<SalesmanRecord> salesmen;
  final List<OrderRecord> orders;
  final List<ProductStockRecord> products;
  final List<ActivityEvent> activities;
  final List<SyncDistributorSummary> syncSummaries;
  final List<MonitorErrorRecord> errors;
  final Map<String, String> authenticatedDistributorTokens;

  const MonitorSnapshot({
    required this.isDemoMode,
    required this.backendHealthy,
    this.healthLatencyMs,
    required this.serverUrl,
    required this.fetchedAt,
    required this.distributors,
    required this.salesmen,
    required this.orders,
    required this.products,
    required this.activities,
    required this.syncSummaries,
    required this.errors,
    this.authenticatedDistributorTokens = const {},
  });

  int get totalDistributors => distributors.length;
  int get activeDistributors =>
      distributors.where((d) => d.isActivelyUsing).length;
  int get enabledDistributors => distributors.where((d) => d.isActive).length;
  int get totalSalesmen => salesmen.length;
  int get activeRegularSalesmen => salesmen
      .where((s) =>
          s.isActive &&
          (s.regularity == SalesmanRegularity.regular ||
              s.regularity == SalesmanRegularity.occasional))
      .length;
  int get totalOrders =>
      distributors.fold<int>(0, (sum, d) => sum + d.totalOrders);
  int get pendingOrders =>
      distributors.fold<int>(0, (sum, d) => sum + d.pendingOrders);
  double get totalOrderValue =>
      distributors.fold<double>(0, (sum, d) => sum + d.totalOrderValue);
  int get stockUpdatedTodayCount {
    final now = DateTime.now();
    return distributors.where((d) {
      final dt = d.lastStockUpdate;
      return dt != null &&
          dt.year == now.year &&
          dt.month == now.month &&
          dt.day == now.day;
    }).length;
  }

  /// Open errors on distributors actively using the app.
  int get openErrorCount =>
      errors.where((e) => !e.isResolved && e.isActiveAccount).length;
  int get dormantOpenErrorCount =>
      errors.where((e) => !e.isResolved && !e.isActiveAccount).length;
  int get criticalErrorCount => errors
      .where((e) =>
          !e.isResolved &&
          e.isActiveAccount &&
          e.severity == ErrorSeverity.critical)
      .length;
}
