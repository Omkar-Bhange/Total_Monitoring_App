import '../models/monitor_models.dart';

/// Analyzes raw MongoDB product and party documents for a distributor to
/// surface exact Product Upload, Stock Upload, and Party Upload errors
/// without modifying the main app or backend.
class UploadDiagnosticsAnalyzer {
  static final RegExp _threePartSku =
      RegExp(r'^(.+)_([0-9]+(?:\.[0-9]+)?)_([0-9]+(?:\.[0-9]+)?)$');
  static final RegExp _twoPartSku = RegExp(r'^(.+)_([0-9]+(?:\.[0-9]+)?)$');

  static UploadDiagnosticsReport analyze({
    required String distributorId,
    required String distributorName,
    required DistributorUsageTier usageTier,
    required int totalOrders,
    required int todayOrders,
    required int activeSalesmenCount,
    required DateTime? lastActivityAt,
    required List<Map<String, dynamic>> rawProducts,
    required List<Map<String, dynamic>> rawCustomers,
    DateTime? now,
  }) {
    final detectedAt = lastActivityAt ?? now ?? DateTime.now();
    final findings = <MonitorErrorRecord>[];

    MonitorErrorRecord buildError({
      required String id,
      required String code,
      required String title,
      required String summary,
      required ErrorSeverity severity,
      required ErrorCategory category,
      required String endpoint,
      required String rootCause,
      required List<String> resolutionSteps,
      String? sku,
      int? httpStatus,
      Map<String, dynamic> context = const {},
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
        distributorUsageTier: usageTier,
        distributorTotalOrders: totalOrders,
        distributorTodayOrders: todayOrders,
        distributorActiveSalesmen: activeSalesmenCount,
        distributorLastActiveAt: lastActivityAt,
        sku: sku,
        endpoint: endpoint,
        httpStatus: httpStatus,
        rootCause: rootCause,
        resolutionSteps: resolutionSteps,
        technicalContext: context,
      );
    }

    // ==================== 1. PRODUCT UPLOAD CHECKS ====================
    final missingCompSkus = <String>[];
    final invalidSkuSamples = <String>[];
    final invalidPriceSamples = <String>[];
    final ghostBuckets = <String, List<String>>{};
    final rateGroupBuckets = <String, Set<String>>{};
    final twoPartKeys = <String>{};
    final threePartKeys = <String>{};

    // ==================== 2. STOCK UPLOAD CHECKS ====================
    final stockSplitSamples = <String>[];
    final invalidStockSamples = <String>[];
    final productDates = <DateTime>[];

    for (final row in rawProducts) {
      final sku = (row['sku'] ?? '').toString().trim();
      final name =
          (row['productName'] ?? row['name'] ?? sku).toString().trim();
      final sysCompCode =
          (row['sysCompCode'] ?? row['sys_comp_code'] ?? '').toString().trim();
      final mrp = parseDouble(row['mrp'], double.nan);
      final price = parseDouble(row['price'], double.nan);

      if (sku.isEmpty || sysCompCode.isEmpty) {
        missingCompSkus.add(sku.isEmpty ? name : sku);
      }

      if (!price.isFinite || price <= 0 || !mrp.isFinite || mrp <= 0) {
        invalidPriceSamples.add('${sku.isEmpty ? name : sku} (MRP:$mrp, Rate:$price)');
      }

      final parsed = _parseSku(sku, mrp);
      if (parsed == null) {
        invalidSkuSamples.add(
            '${sku.isEmpty ? "<blank>" : sku} (MRP: ${row['mrp'] ?? "null"})');
      } else {
        final normKey =
            '$sysCompCode|${parsed.baseCode}|${parsed.mrpCents}|${parsed.rateCents ?? "NO_RATE"}';
        ghostBuckets.putIfAbsent(normKey, () => []).add(sku);

        final mrpGroupKey = '$sysCompCode|${parsed.baseCode}|${parsed.mrpCents}';
        rateGroupBuckets
            .putIfAbsent(mrpGroupKey, () => <String>{})
            .add(parsed.rateCents?.toString() ?? 'NO_RATE');
        if (parsed.rateCents == null) {
          twoPartKeys.add(mrpGroupKey);
        } else {
          threePartKeys.add(mrpGroupKey);
        }
      }

      final hasStock = row['stock'] != null &&
          row['stock'].toString().trim().isNotEmpty &&
          double.tryParse(row['stock'].toString()) != null;
      final hasStockQty = row['stockQuantity'] != null &&
          row['stockQuantity'].toString().trim().isNotEmpty &&
          double.tryParse(row['stockQuantity'].toString()) != null;

      if (!hasStock && !hasStockQty) {
        invalidStockSamples.add(sku.isEmpty ? name : sku);
      } else if (hasStock && hasStockQty) {
        final sVal = parseInt(row['stock']);
        final sqVal = parseInt(row['stockQuantity']);
        if (sVal != sqVal) {
          stockSplitSamples.add(
            '${sku.isEmpty ? name : sku} ($sVal vs $sqVal)',
          );
        }
      }

      final uAt = parseFlexDate(
        row['updatedAt'] ?? row['updated_at'] ?? row['createdAt'],
      );
      if (uAt != null) productDates.add(uAt);
    }

    var productIssueCount = 0;
    var stockIssueCount = 0;
    var partyIssueCount = 0;

    if (missingCompSkus.isNotEmpty) {
      productIssueCount++;
      findings.add(buildError(
        id: 'err_prod_comp_$distributorId',
        code: 'ERR-PROD-COMP',
        title: 'Product Upload: Missing Company Code ($distributorName)',
        summary:
            '${missingCompSkus.length} product(s) lack sysCompCode or SKU (e.g. ${missingCompSkus.take(3).join(", ")}).',
        severity: ErrorSeverity.critical,
        category: ErrorCategory.desktopSync,
        sku: missingCompSkus.first,
        endpoint: '/api/import/products',
        rootCause:
            'Products uploaded without SysCompCode (or added manually from Mobile App) break company filtering and Desktop ERP sync comparison.',
        resolutionSteps: const [
          'Re-upload Product Master from Desktop ERP with valid SysCompCode.',
          'Avoid adding products directly from Mobile App without Company Code.',
        ],
        context: {
          'uploadType': 'product',
          'count': missingCompSkus.length,
          'samples': missingCompSkus.take(10).toList(),
        },
      ));
    }

    if (invalidSkuSamples.isNotEmpty) {
      productIssueCount++;
      findings.add(buildError(
        id: 'err_prod_sku_$distributorId',
        code: 'ERR-PROD-SKU',
        title: 'Product Upload: Invalid SKU / MRP Mismatch ($distributorName)',
        summary:
            '${invalidSkuSamples.length} product(s) have invalid SKU format or MRP mismatch (e.g. ${invalidSkuSamples.take(2).join(", ")}).',
        severity: ErrorSeverity.critical,
        category: ErrorCategory.desktopSync,
        sku: invalidSkuSamples.first,
        endpoint: '/api/import/products',
        rootCause:
            'Backend requires SKU as SysProdCode_MRP or SysProdCode_MRP_SRate matching the MRP column. Mismatches cause stock sync failures.',
        resolutionSteps: const [
          'Verify Product code and MRP match in Desktop ERP export.',
          'Re-upload affected products via Product Master import.',
        ],
        context: {
          'uploadType': 'product',
          'count': invalidSkuSamples.length,
          'samples': invalidSkuSamples.take(10).toList(),
        },
      ));
    }

    final ghostEntries =
        ghostBuckets.entries.where((e) => e.value.length > 1).toList();
    if (ghostEntries.isNotEmpty) {
      productIssueCount++;
      final samples = ghostEntries
          .take(5)
          .map((e) => '${e.value.first} (${e.value.length} copies)')
          .toList();
      findings.add(buildError(
        id: 'err_prod_ghost_$distributorId',
        code: 'ERR-PROD-GHOST',
        title: 'Product Upload: Duplicate Ghost SKUs ($distributorName)',
        summary:
            '${ghostEntries.length} product variant(s) have duplicate decimal/copy records in MongoDB (e.g. ${samples.take(2).join(", ")}).',
        severity: ErrorSeverity.warning,
        category: ErrorCategory.desktopSync,
        sku: ghostEntries.first.value.first,
        endpoint: '/api/import/products',
        rootCause:
            'Decimal formatting drift (e.g. 10 vs 10.00 or 8.5 vs 8.50) created duplicate documents; old copies keep stale stock.',
        resolutionSteps: const [
          'Run a full Product/Stock upload from Desktop ERP using updated backend to auto-deactivate ghost copies.',
        ],
        context: {
          'uploadType': 'product',
          'duplicateGroups': ghostEntries.length,
          'samples': samples,
        },
      ));
    }

    final mixedLegacyGroups =
        twoPartKeys.intersection(threePartKeys).toList();
    final multiRateGroups = rateGroupBuckets.entries
        .where((e) => e.value.length > 1 && !mixedLegacyGroups.contains(e.key))
        .toList();
    if (mixedLegacyGroups.isNotEmpty || multiRateGroups.isNotEmpty) {
      productIssueCount++;
      findings.add(buildError(
        id: 'err_prod_rate_var_$distributorId',
        code: 'ERR-PROD-VARIANT',
        title: 'Product Upload: Mixed SKU / Multi-Rate Variants ($distributorName)',
        summary:
            '${mixedLegacyGroups.length} mixed 2-part/3-part SKU(s) and ${multiRateGroups.length} multi-rate variant group(s) detected.',
        severity: ErrorSeverity.info,
        category: ErrorCategory.desktopSync,
        endpoint: '/api/import/products',
        rootCause:
            'Same product + MRP exists with both Code_MRP and Code_MRP_SRate or multiple sales rates. If physical stock is shared, Mobile may show combined duplicate stock.',
        resolutionSteps: const [
          'Verify in Desktop ERP whether different rates share one physical stock pool or separate batch stock.',
          'Deactivate legacy Code_MRP rows if replaced by Code_MRP_SRate.',
        ],
        context: {
          'uploadType': 'product',
          'mixedLegacyCount': mixedLegacyGroups.length,
          'multiRateCount': multiRateGroups.length,
          'samples': [
            ...mixedLegacyGroups.take(5),
            ...multiRateGroups.take(5).map((e) => e.key),
          ],
        },
      ));
    }

    if (invalidPriceSamples.isNotEmpty) {
      productIssueCount++;
      findings.add(buildError(
        id: 'err_prod_price_$distributorId',
        code: 'ERR-PROD-PRICE',
        title: 'Product Upload: Zero or Invalid Rate/MRP ($distributorName)',
        summary:
            '${invalidPriceSamples.length} product(s) have Price or MRP <= 0 (e.g. ${invalidPriceSamples.take(2).join(", ")}).',
        severity: ErrorSeverity.warning,
        category: ErrorCategory.desktopSync,
        endpoint: '/api/import/products',
        rootCause:
            'Product import requires Price > 0; zero-rate items are skipped or fail billing calculations.',
        resolutionSteps: const [
          'Update valid Selling Price and MRP in Desktop ERP and re-upload.',
        ],
        context: {
          'uploadType': 'product',
          'count': invalidPriceSamples.length,
          'samples': invalidPriceSamples.take(10).toList(),
        },
      ));
    }

    // Stock upload diagnostics
    if (stockSplitSamples.isNotEmpty) {
      stockIssueCount++;
      findings.add(buildError(
        id: 'err_stk_split_$distributorId',
        code: 'ERR-STK-SPLIT',
        title: 'Stock Upload: stock vs stockQuantity Mismatch ($distributorName)',
        summary:
            '${stockSplitSamples.length} product(s) have different stock vs stockQuantity values (e.g. ${stockSplitSamples.take(2).join(", ")}).',
        severity: ErrorSeverity.warning,
        category: ErrorCategory.stockIntegrity,
        sku: stockSplitSamples.first.split(' ').first,
        endpoint: '/api/import/products/stock',
        rootCause:
            'Mobile order deductions or manual stock edits changed `stock` while `stockQuantity` stayed stale. Legacy sync-state compared against `stockQuantity`.',
        resolutionSteps: const [
          'Trigger a Desktop ERP stock upload so both `stock` and `stockQuantity` align to Desktop ERP truth.',
        ],
        context: {
          'uploadType': 'stock',
          'count': stockSplitSamples.length,
          'samples': stockSplitSamples.take(10).toList(),
        },
      ));
    }

    if (invalidStockSamples.isNotEmpty) {
      stockIssueCount++;
      findings.add(buildError(
        id: 'err_stk_invalid_$distributorId',
        code: 'ERR-STK-INVALID',
        title: 'Stock Upload: Missing / Invalid Stock Value ($distributorName)',
        summary:
            '${invalidStockSamples.length} product(s) have null or non-numeric stock (e.g. ${invalidStockSamples.take(2).join(", ")}).',
        severity: ErrorSeverity.critical,
        category: ErrorCategory.stockIntegrity,
        sku: invalidStockSamples.first,
        endpoint: '/api/import/products/stock',
        rootCause:
            'A product document lacks numeric stock and stockQuantity, which can block or skip Desktop stock sync.',
        resolutionSteps: const [
          'Run Stock Upload from Desktop ERP to populate numeric stock.',
        ],
        context: {
          'uploadType': 'stock',
          'count': invalidStockSamples.length,
          'samples': invalidStockSamples.take(10).toList(),
        },
      ));
    }

    if (rawProducts.length >= 10 && productDates.isNotEmpty) {
      productDates.sort();
      final latest = productDates.last;
      final recentCount = productDates
          .where((dt) => latest.difference(dt).abs().inMinutes <= 20)
          .length;
      final staleOlderCount = productDates
          .where((dt) => latest.difference(dt).inDays >= 3)
          .length;
      if (recentCount > 0 &&
          recentCount < (rawProducts.length * 0.6) &&
          staleOlderCount > 0) {
        stockIssueCount++;
        findings.add(buildError(
          id: 'err_stk_partial_$distributorId',
          code: 'ERR-STK-PARTIAL',
          title: 'Stock Upload: Partial Batch Sync Detected ($distributorName)',
          summary:
              'Latest push updated $recentCount/${rawProducts.length} SKUs; $staleOlderCount SKU(s) are still >3 days older.',
          severity: ErrorSeverity.warning,
          category: ErrorCategory.stockIntegrity,
          endpoint: '/api/import/products/stock',
          rootCause:
              'Either Desktop sent a partial/incremental upload, some rows failed validation (409/missing SKU), or zero-stock items were omitted from the upload.',
          resolutionSteps: const [
            'Check if Desktop ERP skips 0-stock items or aborted on a missing SKU.',
            'Run a full Stock Sync from Desktop ERP and verify all SKUs update.',
          ],
          context: {
            'uploadType': 'stock',
            'latestBatchCount': recentCount,
            'totalProducts': rawProducts.length,
            'staleOlderCount': staleOlderCount,
          },
        ));
      }
    }

    // ==================== 3. PARTY (CUSTOMER) UPLOAD CHECKS ====================
    final missingCustomerCode = <String>[];
    final missingAreaSamples = <String>[];
    final missingPartyCompSamples = <String>[];
    final keyDriftSamples = <String>[];
    final duplicatePartyCodes = <String>[];
    final mobileTempParties = <String>[];
    final seenPartyCodes = <String>{};

    for (final c in rawCustomers) {
      final code = (c['customer_id'] ?? c['customerId'] ?? '').toString().trim();
      final name = (c['name'] ?? 'Unnamed Party').toString().trim();
      final area = (c['area'] ?? '').toString().trim();
      final route = (c['route'] ?? '').toString().trim();
      final sysCompCode =
          (c['sysCompCode'] ?? c['sys_comp_code'] ?? c['companyCode'] ?? '')
              .toString()
              .trim();
      final companies = c['companies'];
      final hasCompaniesList = companies is List && companies.isNotEmpty;
      final createdBy = (c['created_by'] ?? '').toString().trim().toLowerCase();

      if (code.isEmpty) {
        missingCustomerCode.add(name);
      } else if (!seenPartyCodes.add(code)) {
        duplicatePartyCodes.add('$name ($code)');
      }

      if (area.isEmpty || route.isEmpty) {
        missingAreaSamples.add(
            '$name${code.isEmpty ? "" : " ($code)"} [area:${area.isEmpty ? "MISSING" : area}, route:${route.isEmpty ? "MISSING" : route}]');
      }

      if (sysCompCode.isEmpty && !hasCompaniesList) {
        missingPartyCompSamples.add('$name${code.isEmpty ? "" : " ($code)"}');
      }

      final camelKey = (c['customerCompanyKey'] ?? '').toString().trim();
      final snakeKey = (c['customer_company_key'] ?? '').toString().trim();
      if (camelKey.isNotEmpty && snakeKey.isEmpty) {
        keyDriftSamples.add('$name ($code)');
      }

      if (code.startsWith('GK') && createdBy != 'import') {
        mobileTempParties.add('$name ($code)');
      }
    }

    if (missingCustomerCode.isNotEmpty) {
      partyIssueCount++;
      findings.add(buildError(
        id: 'err_party_code_$distributorId',
        code: 'ERR-PARTY-CODE',
        title: 'Party Upload: Missing Customer Code ($distributorName)',
        summary:
            '${missingCustomerCode.length} party record(s) have blank customer_id (e.g. ${missingCustomerCode.take(2).join(", ")}).',
        severity: ErrorSeverity.critical,
        category: ErrorCategory.desktopSync,
        endpoint: '/api/import/customers',
        rootCause:
            'Customer records without customer_id break Desktop ERP incremental sync-state checks and order linking.',
        resolutionSteps: const [
          'Assign valid Customer Codes (SysAcCode) in Desktop ERP and re-upload Party Master.',
        ],
        context: {
          'uploadType': 'party',
          'count': missingCustomerCode.length,
          'samples': missingCustomerCode.take(10).toList(),
        },
      ));
    }

    if (missingAreaSamples.isNotEmpty) {
      partyIssueCount++;
      findings.add(buildError(
        id: 'err_party_area_$distributorId',
        code: 'ERR-PARTY-AREA',
        title: 'Party Upload: Area / Route Not Mapped ($distributorName)',
        summary:
            '${missingAreaSamples.length} party record(s) have blank Area or Route (e.g. ${missingAreaSamples.take(2).join(", ")}).',
        severity: ErrorSeverity.warning,
        category: ErrorCategory.desktopSync,
        endpoint: '/api/import/customers',
        rootCause:
            'Customer import skips new parties without Area ("AREA NOT MAPPED"), and blank Route hides existing parties in salesman route filters.',
        resolutionSteps: const [
          'Map Area and Route for these parties in Desktop ERP and re-run Party Upload.',
        ],
        context: {
          'uploadType': 'party',
          'count': missingAreaSamples.length,
          'samples': missingAreaSamples.take(10).toList(),
        },
      ));
    }

    if (missingPartyCompSamples.isNotEmpty) {
      partyIssueCount++;
      findings.add(buildError(
        id: 'err_party_comp_$distributorId',
        code: 'ERR-PARTY-COMP',
        title: 'Party Upload: Missing Company Mapping ($distributorName)',
        summary:
            '${missingPartyCompSamples.length} party record(s) have no Company mapping (e.g. ${missingPartyCompSamples.take(2).join(", ")}).',
        severity: ErrorSeverity.warning,
        category: ErrorCategory.desktopSync,
        endpoint: '/api/import/customers',
        rootCause:
            'Parties without sysCompCode or companies[] fall into __unmapped__ and do not appear under company-scoped salesman lists.',
        resolutionSteps: const [
          'Verify SysCompCode / Companies column in Desktop ERP Party export.',
        ],
        context: {
          'uploadType': 'party',
          'count': missingPartyCompSamples.length,
          'samples': missingPartyCompSamples.take(10).toList(),
        },
      ));
    }

    if (duplicatePartyCodes.isNotEmpty || keyDriftSamples.isNotEmpty) {
      partyIssueCount++;
      findings.add(buildError(
        id: 'err_party_dup_key_$distributorId',
        code: 'ERR-PARTY-KEY',
        title: 'Party Upload: Duplicate Code / Company Key Drift ($distributorName)',
        summary:
            '${duplicatePartyCodes.length} duplicate customer_id(s) and ${keyDriftSamples.length} customerCompanyKey vs customer_company_key drift record(s).',
        severity: ErrorSeverity.warning,
        category: ErrorCategory.desktopSync,
        endpoint: '/api/import/customers',
        rootCause:
            'Backend unique index uses `customer_company_key` while customer import writes `customerCompanyKey`, or historical duplicate customer_id rows exist.',
        resolutionSteps: const [
          'Verify multi-company parties are mapped cleanly in Desktop ERP.',
        ],
        context: {
          'uploadType': 'party',
          'duplicateCount': duplicatePartyCodes.length,
          'keyDriftCount': keyDriftSamples.length,
          'samples': [
            ...duplicatePartyCodes.take(5),
            ...keyDriftSamples.take(5),
          ],
        },
      ));
    }

    if (mobileTempParties.isNotEmpty) {
      partyIssueCount++;
      findings.add(buildError(
        id: 'err_party_mobile_$distributorId',
        code: 'ERR-PARTY-MOBILE',
        title: 'Party Sync: Unlinked Mobile-Created Parties ($distributorName)',
        summary:
            '${mobileTempParties.length} party record(s) have temporary mobile GK codes (e.g. ${mobileTempParties.take(2).join(", ")}).',
        severity: ErrorSeverity.info,
        category: ErrorCategory.desktopSync,
        endpoint: '/api/customers',
        rootCause:
            'Parties created in the mobile app get GK* IDs instead of official Desktop ERP SysAcCode, which can cause duplicates when added in Desktop.',
        resolutionSteps: const [
          'Create official party in Desktop ERP and merge/remove temporary GK entry if duplicated.',
        ],
        context: {
          'uploadType': 'party',
          'count': mobileTempParties.length,
          'samples': mobileTempParties.take(10).toList(),
        },
      ));
    }

    return UploadDiagnosticsReport(
      findings: findings,
      productIssueCount: productIssueCount,
      stockIssueCount: stockIssueCount,
      partyIssueCount: partyIssueCount,
    );
  }

  static _ParsedSku? _parseSku(String rawSku, double mrp) {
    final sku = rawSku.trim();
    if (sku.isEmpty || !mrp.isFinite || mrp < 0) return null;

    final three = _threePartSku.firstMatch(sku);
    if (three != null) {
      final base = three.group(1)!;
      final skuMrp = double.tryParse(three.group(2)!);
      final skuRate = double.tryParse(three.group(3)!);
      if (base.isNotEmpty &&
          skuMrp != null &&
          skuRate != null &&
          (skuMrp - mrp).abs() <= 0.001) {
        return _ParsedSku(
          baseCode: base,
          mrpCents: (skuMrp * 100).round(),
          rateCents: (skuRate * 100).round(),
        );
      }
    }

    final two = _twoPartSku.firstMatch(sku);
    if (two != null) {
      final base = two.group(1)!;
      final skuMrp = double.tryParse(two.group(2)!);
      if (base.isNotEmpty && skuMrp != null && (skuMrp - mrp).abs() <= 0.001) {
        return _ParsedSku(
          baseCode: base,
          mrpCents: (skuMrp * 100).round(),
          rateCents: null,
        );
      }
    }

    return null;
  }
}

class UploadDiagnosticsReport {
  final List<MonitorErrorRecord> findings;
  final int productIssueCount;
  final int stockIssueCount;
  final int partyIssueCount;

  const UploadDiagnosticsReport({
    required this.findings,
    required this.productIssueCount,
    required this.stockIssueCount,
    required this.partyIssueCount,
  });

  int get totalIssueCount =>
      productIssueCount + stockIssueCount + partyIssueCount;
}

class _ParsedSku {
  final String baseCode;
  final int mrpCents;
  final int? rateCents;

  const _ParsedSku({
    required this.baseCode,
    required this.mrpCents,
    required this.rateCents,
  });
}
