import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:total_solution_monitor/data/models/monitor_models.dart';
import 'package:total_solution_monitor/data/repositories/monitor_repository.dart';
import 'package:total_solution_monitor/data/services/demo_data_provider.dart';
import 'package:total_solution_monitor/data/services/monitor_api_client.dart';
import 'package:total_solution_monitor/data/services/monitor_cache.dart';
import 'package:total_solution_monitor/data/services/snapshot_serializer.dart';
import 'package:total_solution_monitor/data/services/support_actions.dart';
import 'package:total_solution_monitor/data/services/upload_diagnostics.dart';
import 'package:total_solution_monitor/main.dart';
import 'package:total_solution_monitor/ui/core/app_theme.dart';
import 'package:total_solution_monitor/ui/features/errors/error_details_screen.dart';
import 'package:total_solution_monitor/ui/features/salesmen/salesman_details_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Domain models & export diagnostics', () {
    test('OrderRecord flags missing SSMcode and blank SKU for Desktop ERP', () {
      final order = OrderRecord.fromJson(
        {
          'orderNumber': 'ORD1001',
          'customerId': 'GK001',
          'customerName': 'Test Mart',
          'salesman_id': '',
          'grand_total': 1500,
          'items': [
            {'productName': 'Item A', 'sku': '', 'quantity': 2, 'rate': 750},
          ],
        },
        distributorId: 'DIST1',
        distributorName: 'Test Dist',
      );

      expect(order.isExportReady, isFalse);
      expect(order.exportWarnings.length, greaterThanOrEqualTo(2));
      expect(
        order.exportWarnings.any((w) => w.contains('SSMcode')),
        isTrue,
      );
      expect(order.exportWarnings.any((w) => w.contains('SKU')), isTrue);
    });

    test('ProductStockRecord classifies out, low, and in-stock accurately', () {
      final out = ProductStockRecord.fromJson(
        {'productName': 'A', 'sku': 'S1_10.00', 'stock': 0, 'price': 10},
        distributorId: 'D1',
        distributorName: 'Dist',
      );
      final low = ProductStockRecord.fromJson(
        {'productName': 'B', 'sku': 'S2_20.00', 'stockQuantity': 8, 'price': 20},
        distributorId: 'D1',
        distributorName: 'Dist',
      );
      final ok = ProductStockRecord.fromJson(
        {'productName': 'C', 'sku': 'S3_30.00', 'stock': 50, 'price': 30},
        distributorId: 'D1',
        distributorName: 'Dist',
      );

      expect(out.isOutOfStock, isTrue);
      expect(low.isLowStock, isTrue);
      expect(ok.isInStock, isTrue);
      expect(ok.stockValue, 1500);
    });

    test('DistributorRecord classifies active vs dormant usage tier accurately',
        () {
      final now = DateTime.now();
      final activeDist = DistributorRecord(
        id: 'd_active',
        distributorId: 'D1',
        name: 'Active Dist',
        email: '',
        phone: '',
        totalOrders: 40,
        todayOrders: 3,
        activeSalesmenCount: 2,
        lastOrderAt: now.subtract(const Duration(hours: 2)),
      );
      final dormantDist = DistributorRecord(
        id: 'd_dormant',
        distributorId: 'D2',
        name: 'Old Test Dist',
        email: '',
        phone: '',
        totalOrders: 5,
        todayOrders: 0,
        activeSalesmenCount: 0,
        lastOrderAt: now.subtract(const Duration(days: 90)),
        lastStockUpdate: now.subtract(const Duration(days: 120)),
      );

      expect(activeDist.usageTier, DistributorUsageTier.active);
      expect(activeDist.isActivelyUsing, isTrue);
      expect(dormantDist.usageTier, DistributorUsageTier.dormant);
      expect(dormantDist.isActivelyUsing, isFalse);
    });

    test('MemoryTtlCache coalesces concurrent loads & SnapshotSerializer roundtrips',
        () async {
      final cache = MemoryTtlCache<String, int>(maxEntries: 2);
      var loads = 0;
      final results = await Future.wait([
        cache.getOrLoad('k1', () async {
          loads++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return 42;
        }),
        cache.getOrLoad('k1', () async {
          loads++;
          return 99;
        }),
      ]);
      expect(loads, 1);
      expect(results, [42, 42]);

      cache.set('k2', 2);
      cache.set('k3', 3); // evicts LRU 'k1'
      expect(cache.get('k1'), isNull);
      expect(cache.get('k3'), 3);

      final snap = DemoDataProvider.buildSnapshot(
        serverUrl: 'https://totalmobileapp.onrender.com/api',
      );
      final encoded = SnapshotSerializer.toJson(snap);
      final decoded = SnapshotSerializer.fromJson(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.distributors.length, snap.distributors.length);
      expect(decoded.salesmen.length, snap.salesmen.length);
      expect(decoded.orders.length, snap.orders.length);
    });
  });

  group('MonitorApiClient & MonitorRepository live integration checks', () {
    test('Captures 409 sync-state conflict and 401 order download error', () async {
      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/api/health')) {
          return http.Response(
            json.encode({
              'status': 'OK',
              'mongodb': true,
              'collections': {'distributor': true, 'order': true},
            }),
            200,
          );
        }
        if (path.endsWith('/api/distributors')) {
          return http.Response(
            json.encode([
              {
                '_id': 'd1',
                'distributor_id': 'DIST-900',
                'name': 'APEX TRADERS',
                'email': 'apex@demo.in',
                'phone': '9999999999',
                'isActive': true,
              }
            ]),
            200,
          );
        }
        if (path.endsWith('/api/dashboard/stats/DIST-900')) {
          return http.Response(
            json.encode({
              'summary': {
                'total_salesmen': 1,
                'total_customers': 120,
                'total_products': 1,
                'total_orders': 1,
                'total_order_value': 2500,
                'today_orders': 1,
                'total_collected': 0,
                'total_outstanding': 2500,
              },
              'recent_orders': [
                {
                  'orderNumber': 'ORD9001',
                  'customerId': 'GK99',
                  'customerName': 'Kiran Store',
                  'salesman_id': 'SM0001',
                  'salesmanName': 'Ravi',
                  'grand_total': 2500,
                  'status': 'pending',
                  'createdAt': DateTime.now().toIso8601String(),
                  'items': [
                    {
                      'productName': 'Soap',
                      'sku': 'SP_40.00',
                      'quantity': 10,
                      'rate': 250,
                      'mrp': 280,
                    }
                  ],
                }
              ],
              'recent_collections': [],
              'orders_by_status': {'pending': 1},
              'salesman_performance': [
                {
                  'salesman_id': 'SM0001',
                  'name': 'Ravi',
                  'total_sales': 2500,
                  'total_collection': 0,
                  'collection_ratio': 0,
                  'orders_count': 1,
                  'collections_count': 0,
                }
              ],
            }),
            200,
          );
        }
        if (path.endsWith('/api/salesmen/DIST-900')) {
          return http.Response(
            json.encode([
              {
                '_id': 's1',
                'salesman_id': 'SM0001',
                'distributor_id': 'DIST-900',
                'name': 'Ravi',
                'email': 'ravi@apex.in',
                'phone': '9876543210',
                'status': 'active',
              }
            ]),
            200,
          );
        }
        if (path.endsWith('/api/products/DIST-900')) {
          return http.Response(
            json.encode([
              {
                '_id': 'p1',
                'productName': 'Soap',
                'sku': 'SP_40.00',
                'sysCompCode': 'C1',
                'companyName': 'COMP ONE',
                'mrp': 40,
                'price': 35,
                'stock': 25,
                'updatedAt': DateTime.now().toIso8601String(),
                'updatedBy': 'desktop-stock-sync',
              },
              {
                '_id': 'p2',
                'productName': 'Soap Duplicate',
                'sku': 'SP_40.00',
                'sysCompCode': 'C1',
                'companyName': 'COMP ONE',
                'mrp': 40,
                'price': 35,
                'stock': 10,
                'updatedAt': DateTime.now().toIso8601String(),
                'updatedBy': 'import',
              }
            ]),
            200,
          );
        }
        if (path.endsWith('/api/notifications/DIST-900')) {
          return http.Response(json.encode([]), 200);
        }
        if (path.endsWith('/api/collection-history/distributor/DIST-900')) {
          return http.Response(json.encode({'salesman_summary': []}), 200);
        }
        if (path.endsWith('/api/import/sync-state')) {
          final type = request.url.queryParameters['type'];
          if (type == 'products') {
            return http.Response(
              json.encode({
                'success': false,
                'error': 'Duplicate company/SKU/MRP after normalization',
                'code': 'SP_40.00',
                'sysCompCode': 'C1',
              }),
              409,
            );
          }
          return http.Response(
            json.encode({'success': true, 'records': [{'code': 'GK99'}]}),
            200,
          );
        }
        if (path.endsWith('/api/orders/download/DIST-900')) {
          return http.Response(
            json.encode({'error': 'Please sign in again'}),
            401,
          );
        }
        return http.Response('{}', 404);
      });

      final apiClient = MonitorApiClient(
        baseUrl: 'http://localhost:3000/api',
        httpClient: mockClient,
      );
      final repo = MonitorRepository(apiClient: apiClient);

      final res = await repo.connectLiveMonitor();
      expect(res.success, isTrue);
      expect(repo.snapshot, isNotNull);
      expect(repo.snapshot!.distributors.single.name, 'APEX TRADERS');
      expect(repo.snapshot!.salesmen.single.salesmanCode, 'SM0001');
      expect(
        repo.snapshot!.errors.any((e) => e.code == 'ERR-SYNC-409'),
        isTrue,
      );

      final dl = await repo.probeOrderDownload('DIST-900');
      expect(dl.ok, isFalse);
      expect(dl.statusCode, 401);
      expect(
        repo.snapshot!.errors.any((e) => e.code == 'ERR-API-401'),
        isTrue,
      );
    });
  });

  group('End-to-end UI navigation across all required screens', () {
    testWidgets(
        'Login screen signs in cleanly with mobile & password against backend',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/api/login')) {
          return http.Response(
            json.encode({
              'success': true,
              'token': 'tok_test_123',
              'user': {
                'fullName': 'Balaji Admin',
                'role': 'distributor',
                'distributor_id': 'DIST-1',
              },
            }),
            200,
          );
        }
        if (path.endsWith('/api/health')) {
          return http.Response(
            json.encode({'status': 'OK', 'mongodb': true, 'collections': {}}),
            200,
          );
        }
        if (path.endsWith('/api/distributors')) {
          return http.Response(
            json.encode([
              {
                '_id': 'd1',
                'distributor_id': 'DIST-1',
                'name': 'BALAJI TRADERS',
                'email': 'balaji@demo.in',
                'phone': '9823044567',
                'isActive': true,
              }
            ]),
            200,
          );
        }
        if (path.contains('/api/dashboard/stats/')) {
          return http.Response(
            json.encode({
              'summary': {
                'total_salesmen': 1,
                'total_customers': 10,
                'total_products': 1,
                'total_orders': 1,
                'total_order_value': 1200,
                'today_orders': 1,
                'total_collected': 0,
                'total_outstanding': 1200,
              },
              'recent_orders': [],
              'recent_collections': [],
              'orders_by_status': {'pending': 1},
              'salesman_performance': [],
            }),
            200,
          );
        }
        if (path.contains('/api/import/sync-state')) {
          return http.Response(
            json.encode({'success': true, 'records': []}),
            200,
          );
        }
        if (path.contains('/api/collection-history/')) {
          return http.Response(json.encode({'salesman_summary': []}), 200);
        }
        return http.Response('[]', 200);
      });

      final repo = MonitorRepository(
        apiClient: MonitorApiClient(
          baseUrl: 'http://localhost:3000/api',
          httpClient: mockClient,
        ),
      );
      await tester.pumpWidget(
        TotalSolutionMonitorApp(repository: repo, allowFontFetching: false),
      );
      await tester.pumpAndSettle();

      expect(find.text('Total Solution Monitor'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Sign In'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mobile Number or Email'),
        '9823044567',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'secret123',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Total Distributors'), findsOneWidget);
      await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Distributors'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('BALAJI TRADERS'), findsOneWidget);
    });

    testWidgets('Navigates Dashboard -> Distributors -> Salesmen -> Stock -> Error Center',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = MonitorRepository();
      await repo.enterDemoMode();
      await tester.pumpWidget(
        TotalSolutionMonitorApp(repository: repo, allowFontFetching: false),
      );
      await tester.pumpAndSettle();

      // 2. Dashboard Screen
      expect(find.text('Total Distributors'), findsOneWidget);
      expect(find.text('Total Salesmen'), findsOneWidget);
      expect(find.text('Stock Updates'), findsOneWidget);

      // 3. Open Stock Screen via shortcut
      await tester.tap(find.text('Stock'));
      await tester.pumpAndSettle();
      expect(find.text('Distributor Stock Monitor'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 4. Distributors -> Distributor Details
      await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Distributors'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('BALAJI TRADERS'), findsOneWidget);
      await tester.tap(find.text('BALAJI TRADERS'));
      await tester.pumpAndSettle();
      expect(find.text('Distributor Details'), findsOneWidget);
      await tester.drag(find.byType(TabBarView), const Offset(0, -550));
      await tester.pumpAndSettle();
      expect(find.text('Operational Traceability'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 5. Salesmen -> Salesman Details (with SSMcode)
      await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Salesmen'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('SM22780'), findsOneWidget);
      await tester.tap(find.text('Vaibhav Sonawane'));
      await tester.pumpAndSettle();
      expect(find.text('Salesman Details'), findsOneWidget);
      expect(
        find.text('DESKTOP ERP LINKING CODE (SSMcode)'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 6. Orders
      await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Orders'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('ORD1796370101'), findsOneWidget);

      // 7. More -> Sync & Activity + Error Center -> Error Details
      await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('More'),
      ));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Sync & Activity Tracker'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sync & Activity Tracker'));
      await tester.pumpAndSettle();
      expect(find.text('Desktop ERP Sync Status per Distributor'), findsOneWidget);
      await tester.tap(find.textContaining('Activity Timeline'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Error Center & Traceability'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Error Center & Traceability'));
      await tester.pumpAndSettle();
      expect(
        find.text('Duplicate Company/SKU/MRP Blocking Stock Sync'),
        findsOneWidget,
      );
      await tester.tap(
        find.text('Duplicate Company/SKU/MRP Blocking Stock Sync'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Error Details'), findsOneWidget);
      expect(find.text('Root Cause Analysis'), findsOneWidget);
    });

    testWidgets('Wide layout renders NavigationRail with Stock & Errors tabs',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = MonitorRepository();
      await repo.enterDemoMode();
      await tester.pumpWidget(
        TotalSolutionMonitorApp(repository: repo, allowFontFetching: false),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      // Wait for navigation to Dashboard, then check Error Center triage
      await tester.tap(find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Errors'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Active Critical'), findsOneWidget);
      expect(find.text('Showing Active Accounts Only'), findsOneWidget);
    });

    testWidgets('SalesmanDetailsScreen displays orders and filters Today/Week/Month/All cleanly at 360x800',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime.now();
      const sm = SalesmanRecord(
        id: 's1',
        salesmanCode: 'SM22780',
        distributorId: 'D1',
        distributorName: 'BALAJI TRADERS',
        name: 'Vaibhav Sonawane',
        email: 'vaibhav@test.com',
        phone: '9800000001',
        ordersCount: 3,
      );
      final snap = MonitorSnapshot(
        isDemoMode: true,
        backendHealthy: true,
        healthLatencyMs: 20,
        serverUrl: 'http://localhost:3000/api',
        fetchedAt: now,
        distributors: const [],
        salesmen: const [sm],
        orders: [
          OrderRecord(
            id: 'o1',
            orderNumber: 'ORD-TODAY-1',
            distributorId: 'D1',
            distributorName: 'BALAJI TRADERS',
            customerId: 'C1',
            customerName: 'Shree Chemist',
            salesmanCode: 'sm22780', // verifies case-insensitive matching
            salesmanName: 'Vaibhav Sonawane',
            grandTotal: 1200,
            status: 'pending',
            createdAt: now.subtract(const Duration(hours: 1)),
            items: const [
              OrderLineItem(
                productId: 'p1',
                productName: 'Dolo 650',
                sku: 'SKU1_30',
                quantity: 10,
                rate: 120,
                mrp: 30,
                netAmount: 1200,
              ),
            ],
          ),
          OrderRecord(
            id: 'o2',
            orderNumber: 'ORD-WEEK-1',
            distributorId: 'D1',
            distributorName: 'BALAJI TRADERS',
            customerId: 'C2',
            customerName: 'Modern Medical',
            salesmanCode: 'SM22780',
            salesmanName: 'Vaibhav Sonawane',
            grandTotal: 2500,
            status: 'downloaded',
            createdAt: now.subtract(const Duration(days: 4)),
            downloadedAt: now.subtract(const Duration(days: 3)),
          ),
          OrderRecord(
            id: 'o3',
            orderNumber: 'ORD-MONTH-1',
            distributorId: 'D1',
            distributorName: 'BALAJI TRADERS',
            customerId: 'C3',
            customerName: 'City Pharma',
            salesmanCode: 'SM22780',
            salesmanName: 'Vaibhav Sonawane',
            grandTotal: 3400,
            status: 'downloaded',
            createdAt: now.subtract(const Duration(days: 20)),
            downloadedAt: now.subtract(const Duration(days: 19)),
          ),
        ],
        products: const [],
        activities: const [],
        syncSummaries: const [],
        errors: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildTheme(allowFontFetching: false),
          home: SalesmanDetailsScreen(salesman: sm, snapshot: snap),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll down to Salesman Orders section
      await tester.drag(find.byType(ListView), const Offset(0, -760));
      await tester.pumpAndSettle();

      expect(find.text('Salesman Orders (3)'), findsOneWidget);
      expect(find.text('ORD-TODAY-1'), findsOneWidget);
      expect(find.text('ORD-WEEK-1'), findsOneWidget);
      expect(find.text('ORD-MONTH-1'), findsOneWidget);

      // Filter by Today
      await tester.ensureVisible(find.text('Today (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today (1)'));
      await tester.pumpAndSettle();
      expect(find.text('ORD-TODAY-1'), findsOneWidget);
      expect(find.text('ORD-WEEK-1'), findsNothing);

      // Filter by Week
      await tester.tap(find.text('Week (2)'));
      await tester.pumpAndSettle();
      expect(find.text('ORD-TODAY-1'), findsOneWidget);
      expect(find.text('ORD-WEEK-1'), findsOneWidget);
      expect(find.text('ORD-MONTH-1'), findsNothing);

      // Filter by Month
      await tester.ensureVisible(find.text('Month (3)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Month (3)'));
      await tester.pumpAndSettle();
      expect(find.text('ORD-MONTH-1'), findsOneWidget);

      // Filter by Downloaded status
      await tester.ensureVisible(find.text('Downloaded (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Downloaded (2)'));
      await tester.pumpAndSettle();
      expect(find.text('ORD-TODAY-1'), findsNothing);
      expect(find.text('ORD-WEEK-1'), findsOneWidget);

      // Reset to All Status to expand today's order
      await tester.ensureVisible(find.text('All Status (3)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Status (3)'));
      await tester.pumpAndSettle();

      // Expand today's order to view line items
      await tester.tap(find.text('ORD-TODAY-1'));
      await tester.pumpAndSettle();
      expect(find.text('Dolo 650 (SKU1_30)'), findsOneWidget);
    });

    test('MonitorRepository.loadOrdersForSalesman fetches /api/orders/salesman/:id and merges orders',
        () async {
      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/health') {
          return http.Response(
            json.encode({'status': 'OK', 'mongodb': true}),
            200,
          );
        }
        if (path == '/api/login') {
          return http.Response(
            json.encode({
              'success': true,
              'token': 'dist-tok',
              'user': {'distributor_id': 'DIST-1', 'fullName': 'Balaji'},
            }),
            200,
          );
        }
        if (path == '/api/distributors') {
          return http.Response(
            json.encode([
              {'_id': 'd1', 'distributor_id': 'DIST-1', 'name': 'Balaji'},
            ]),
            200,
          );
        }
        if (path.startsWith('/api/dashboard/stats/')) {
          return http.Response(
            json.encode({
              'summary': {'total_orders': 1},
              'recent_orders': [],
              'salesman_performance': [],
            }),
            200,
          );
        }
        if (path.startsWith('/api/salesmen/')) {
          return http.Response(
            json.encode([
              {'_id': 's1', 'salesman_id': 'SM999', 'name': 'Ravi'},
            ]),
            200,
          );
        }
        if (path == '/api/orders/salesman/SM999') {
          expect(request.headers['Authorization'], 'Bearer dist-tok');
          return http.Response(
            json.encode([
              {
                'orderNumber': 'ORD-SM999-1',
                'distributor_id': 'DIST-1',
                'salesman_id': 'SM999',
                'customerName': 'Care Chemists',
                'grand_total': 950,
                'status': 'pending',
                'createdAt': DateTime.now().toIso8601String(),
              },
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final repo = MonitorRepository(
        apiClient: MonitorApiClient(
          baseUrl: 'http://localhost:3000/api',
          httpClient: mockClient,
        ),
      );
      await repo.loginWithBackend(
        emailOrPhone: '9999999999',
        password: 'pass',
      );
      final sm = repo.snapshot!.salesmen.first;
      final res = await repo.loadOrdersForSalesman(sm);

      expect(res.hasServerToken, isTrue);
      expect(res.fetchedFromServer, isTrue);
      expect(res.newlyAdded, 1);
      expect(res.orders.length, 1);
      expect(res.orders.first.orderNumber, 'ORD-SM999-1');
    });

    test('Cross-distributor salesman loads notification order_data and open /api/search orders',
        () async {
      final now = DateTime.now();
      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/health') {
          return http.Response(
            json.encode({'status': 'OK', 'mongodb': true}),
            200,
          );
        }
        if (path == '/api/distributors') {
          return http.Response(
            json.encode([
              {'_id': 'd2', 'distributor_id': 'DIST-2', 'name': 'Ratnhira'},
            ]),
            200,
          );
        }
        if (path.startsWith('/api/dashboard/stats/')) {
          return http.Response(
            json.encode({
              'summary': {'total_orders': 24},
              'recent_orders': [],
              'salesman_performance': [
                {
                  'salesman_id': 'SM200',
                  'name': 'Rohan Patil',
                  'orders_count': 24,
                  'total_sales': 15000,
                },
              ],
            }),
            200,
          );
        }
        if (path.startsWith('/api/salesmen/')) {
          return http.Response(
            json.encode([
              {'_id': 's2', 'salesman_id': 'SM200', 'name': 'Rohan Patil'},
            ]),
            200,
          );
        }
        if (path.startsWith('/api/notifications/')) {
          return http.Response(
            json.encode([
              {
                '_id': 'n1',
                'type': 'new_order',
                'createdAt': now.subtract(const Duration(days: 3)).toIso8601String(),
                'order_data': {
                  'orderNumber': 'ORD-HIST-1',
                  'distributor_id': 'DIST-2',
                  'salesman_id': 'SM200',
                  'customerName': 'Old Medical',
                  'grand_total': 1800,
                  'status': 'pending',
                  'createdAt':
                      now.subtract(const Duration(days: 3)).toIso8601String(),
                },
              },
            ]),
            200,
          );
        }
        if (path == '/api/search/DIST-2') {
          return http.Response(
            json.encode({
              'products': [],
              'customers': [],
              'orders': [
                {
                  'orderNumber': 'ORD-HIST-1',
                  'distributor_id': 'DIST-2',
                  'salesman_id': 'SM200',
                  'salesmanName': 'Rohan Patil',
                  'customerName': 'Old Medical',
                  'grand_total': 1800,
                  'status': 'downloaded',
                  'downloadedAt':
                      now.subtract(const Duration(days: 2)).toIso8601String(),
                  'createdAt':
                      now.subtract(const Duration(days: 3)).toIso8601String(),
                },
                {
                  'orderNumber': 'ORD-LIVE-2',
                  'distributor_id': 'DIST-2',
                  'salesman_id': 'SM200',
                  'salesmanName': 'Rohan Patil',
                  'customerName': 'Sunrise Chemist',
                  'grand_total': 2200,
                  'status': 'pending',
                  'createdAt': now.toIso8601String(),
                },
              ],
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final repo = MonitorRepository(
        apiClient: MonitorApiClient(
          baseUrl: 'http://localhost:3000/api',
          httpClient: mockClient,
        ),
      );
      await repo.connectLiveMonitor();
      final sm = repo.snapshot!.salesmen.first;
      // Initially hydrated from notification archive
      expect(repo.ordersForSalesman(sm).length, 1);

      // Opening SalesmanDetailsScreen triggers loadOrdersForSalesman via open /api/search
      final res = await repo.loadOrdersForSalesman(sm);
      expect(res.hasServerToken, isFalse);
      expect(res.fetchedFromServer, isTrue);
      expect(res.orders.length, 2);
      final hist = res.orders.firstWhere((o) => o.orderNumber == 'ORD-HIST-1');
      expect(hist.isDownloaded, isTrue);
    });

    test('Load Delivery tracks distributor adoption, fetches loads, and assigns salesman',
        () async {
      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/health') {
          return http.Response(
            json.encode({'status': 'OK', 'mongodb': true}),
            200,
          );
        }
        if (path == '/api/login') {
          return http.Response(
            json.encode({
              'success': true,
              'token': 'dist1-tok',
              'user': {'distributor_id': 'DIST-1', 'fullName': 'Balaji'},
            }),
            200,
          );
        }
        if (path == '/api/distributors') {
          return http.Response(
            json.encode([
              {'_id': 'd1', 'distributor_id': 'DIST-1', 'name': 'Balaji'},
              {'_id': 'd2', 'distributor_id': 'DIST-2', 'name': 'Shree Sai'},
              {'_id': 'd3', 'distributor_id': 'DIST-3', 'name': 'Unused Dist'},
            ]),
            200,
          );
        }
        if (path.startsWith('/api/dashboard/stats/')) {
          return http.Response(
            json.encode({'summary': {}, 'recent_orders': []}),
            200,
          );
        }
        if (path.startsWith('/api/salesmen/')) {
          return http.Response(
            json.encode([
              {'_id': 's1', 'salesman_id': 'SM101', 'name': 'Sagar'},
            ]),
            200,
          );
        }
        if (path == '/api/load-delivery/DIST-1') {
          expect(request.headers['Authorization'], 'Bearer dist1-tok');
          return http.Response(
            json.encode({
              'success': true,
              'loads': [
                {
                  '_id': '675400000000000000000001',
                  'distributorId': 'DIST-1',
                  'LoadSeries': 'LD',
                  'LoadNo': 901,
                  'assignmentStatus': 'unassigned',
                  'groupingMode': 'none',
                  'uploadedAt': DateTime.now().toIso8601String(),
                  'bills': [
                    {
                      'TrnSeries': 'INV',
                      'TrnNo': 12,
                      'SysAcCode': 'C1',
                      'AcName': 'Om Medical',
                      'BillAmount': 4200,
                      'RouteName': 'City East',
                      'GeoLatitude': '18.52',
                      'GeoLongitude': '73.85',
                      'delivery_status': 'pending',
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }
        if (path == '/api/payments/distributor/DIST-2') {
          return http.Response(
            json.encode([
              {
                'collection_id': 'PAY-L2',
                'amount_collected': 3100,
                'collection_date': DateTime.now().toIso8601String(),
                'load_details': {
                  'load_id': 'L99',
                  'load_series': 'LD',
                  'load_no': 99,
                },
              },
            ]),
            200,
          );
        }
        if (path == '/api/load-delivery/675400000000000000000001/assign') {
          expect(request.method, 'PUT');
          expect(request.headers['Authorization'], 'Bearer dist1-tok');
          final body = json.decode(request.body) as Map<String, dynamic>;
          expect(body['salesmanId'], 'SM101');
          expect(body['groupingMode'], 'route');
          return http.Response(
            json.encode({
              'success': true,
              'message': 'Load assigned successfully',
              'assignedAt': DateTime.now().toIso8601String(),
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final repo = MonitorRepository(
        apiClient: MonitorApiClient(
          baseUrl: 'http://localhost:3000/api',
          httpClient: mockClient,
        ),
      );
      await repo.loginWithBackend(
        emailOrPhone: '9823044567',
        password: 'pass',
      );

      final snap = repo.snapshot!;
      expect(snap.loadDeliveries.length, 1);
      expect(snap.loadDeliveries.first.loadCode, 'LD-901');
      expect(snap.loadDeliveryUsersCount, 2); // DIST-1 (loads) + DIST-2 (payments)

      final unused = snap.loadAdoptionSummaries
          .firstWhere((a) => a.distributorId == 'DIST-3');
      expect(unused.isUsingLoadDelivery, isFalse);

      final assignRes = await repo.assignLoadToSalesman(
        load: snap.loadDeliveries.first,
        salesmanId: 'SM101',
        salesmanName: 'Sagar',
        groupingMode: 'route',
      );
      expect(assignRes.success, isTrue);
      expect(repo.snapshot!.loadDeliveries.first.isAssigned, isTrue);
      expect(repo.snapshot!.loadDeliveries.first.assignedSalesmanId, 'SM101');
      expect(repo.snapshot!.loadDeliveries.first.groupingMode, 'route');
    });

    testWidgets('Load Delivery Monitor & Details render cleanly at 360x800 and assign loads',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = MonitorRepository();
      await repo.enterDemoMode();
      await tester.pumpWidget(
        TotalSolutionMonitorApp(repository: repo, allowFontFetching: false),
      );
      await tester.pumpAndSettle();

      // Open Load Delivery from Dashboard card
      await tester.scrollUntilVisible(
        find.text('Load Delivery Dispatch'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Load Delivery Dispatch'));
      await tester.pumpAndSettle();

      expect(find.text('Load Delivery Monitor'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('LD-1042'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('LD-1042'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('LD-1043'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('LD-1043'), findsOneWidget);

      // Switch to Distributor Usage tab to see who uses Load Delivery
      await tester.drag(find.byType(ListView).first, const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Distributor Usage'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('SHREE SAI DISTRIBUTORS'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('SHREE SAI DISTRIBUTORS'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('UNIQUE ENTERPRISES'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('UNIQUE ENTERPRISES'), findsOneWidget);

      // Switch back to Loads & Dispatch and open LD-1042 details
      await tester.drag(find.byType(ListView).first, const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Loads & Dispatch'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Bills & Reconcile').first,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Bills & Reconcile').first);
      await tester.pumpAndSettle();

      expect(find.text('Load LD-1042'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Mahalaxmi Super Market'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Mahalaxmi Super Market'), findsOneWidget);

      // Check Reconciliation tab
      await tester.ensureVisible(find.text('Reconciliation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reconciliation'));
      await tester.pumpAndSettle();
      expect(find.text('Payment Mode Breakdown'), findsOneWidget);

      // Check Route tab
      await tester.ensureVisible(find.textContaining('Route ('));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Route ('));
      await tester.pumpAndSettle();
      expect(find.text('Optimized Delivery Stops'), findsOneWidget);
    });

    test('SupportActions normalizes phones & DailyDigestBuilder formats network/error reports',
        () {
      expect(
        SupportActions.normalizeDialPhone('+91 98230-44567'),
        '+919823044567',
      );
      expect(
        SupportActions.normalizeWhatsAppPhone('098230 44567'),
        '919823044567',
      );
      expect(
        SupportActions.buildTelUri('9823044567')?.toString(),
        'tel:9823044567',
      );

      final snap = DemoDataProvider.buildSnapshot(
        serverUrl: 'http://localhost:3000/api',
      );
      final digest = DailyDigestBuilder.buildNetworkDigest(snap);
      expect(digest, contains('Total Solution ERP'));
      expect(digest, contains('Active Distributors'));
      expect(digest, contains('Load Delivery Dispatch'));
      expect(digest, contains('BALAJI TRADERS'));

      final errMsg = DailyDigestBuilder.buildErrorFollowUpMessage(
        snap.errors.first,
      );
      expect(errMsg, contains(snap.errors.first.distributorName));
      expect(errMsg, contains(snap.errors.first.code));
    });

    testWidgets('Daily WhatsApp Digest & 1-Tap Call/WhatsApp launch cleanly at 360x800',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final launchedUris = <Uri>[];
      SupportActions.debugLaunchOverride = (uri) async {
        launchedUris.add(uri);
        return true;
      };
      addTearDown(() => SupportActions.debugLaunchOverride = null);

      final repo = MonitorRepository();
      await repo.enterDemoMode();
      await tester.pumpWidget(
        TotalSolutionMonitorApp(repository: repo, allowFontFetching: false),
      );
      await tester.pumpAndSettle();

      // Open Daily WhatsApp Digest from Dashboard
      await tester.scrollUntilVisible(
        find.text('Daily WhatsApp Digest'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Daily WhatsApp Digest'));
      await tester.pumpAndSettle();

      expect(find.text('Share on WhatsApp'), findsOneWidget);
      await tester.tap(find.text('Share on WhatsApp'));
      await tester.pumpAndSettle();

      expect(launchedUris.length, 1);
      expect(launchedUris.first.host, 'wa.me');
      expect(
        launchedUris.first.queryParameters['text'],
        contains('Total Solution ERP'),
      );

      // Verify 1-Tap Call & WhatsApp on ErrorDetailsScreen
      final snap = repo.snapshot!;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildTheme(allowFontFetching: false),
          home: ErrorDetailsScreen(
            error: snap.errors.first,
            distributorPhone: '9823044567',
            salesmanPhone: '9823011111',
            onToggleResolved: () async {},
            onRerunChecks: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Call'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();

      expect(launchedUris.any((u) => u.scheme == 'tel' && u.path == '9823044567'), isTrue);
      expect(launchedUris.any((u) => u.host == 'wa.me' && u.path == '/919823044567'), isTrue);
    });

    test('SnapshotSerializer balances cached products across distributors & refreshDistributorProducts updates live',
        () async {
      // 1. Balanced cache retains products for every distributor even past 1200 total items.
      final manyProducts = [
        for (var i = 0; i < 1300; i++)
          ProductStockRecord(
            id: 'p1_$i',
            distributorId: 'D1',
            distributorName: 'Dist 1',
            productName: 'Item $i',
            sku: 'SKU_${i}_10_8',
            mrp: 10,
            price: 8,
            stock: 10,
          ),
        const ProductStockRecord(
          id: 'p2_0',
          distributorId: 'D2',
          distributorName: 'Dist 2',
          productName: 'Dist 2 Item',
          sku: 'D2_10_8',
          mrp: 10,
          price: 8,
          stock: 25,
        ),
      ];
      final bigSnap = MonitorSnapshot(
        isDemoMode: false,
        backendHealthy: true,
        healthLatencyMs: 20,
        serverUrl: 'http://localhost:3000/api',
        fetchedAt: DateTime.now(),
        distributors: const [],
        salesmen: const [],
        orders: const [],
        products: manyProducts,
        activities: const [],
        syncSummaries: const [],
        errors: const [],
      );
      final roundtrip = SnapshotSerializer.fromJson(SnapshotSerializer.toJson(bigSnap))!;
      expect(roundtrip.products.any((p) => p.distributorId == 'D2'), isTrue);

      // 2. refreshDistributorProducts fetches and updates a distributor whose products failed earlier.
      var failD2Products = true;
      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/health') {
          return http.Response(json.encode({'status': 'OK', 'mongodb': true}), 200);
        }
        if (path == '/api/distributors') {
          return http.Response(
            json.encode([
              {'_id': 'd1', 'distributor_id': 'D1', 'name': 'Dist 1'},
              {'_id': 'd2', 'distributor_id': 'D2', 'name': 'Dist 2'},
            ]),
            200,
          );
        }
        if (path == '/api/products/D1') {
          return http.Response(
            json.encode([
              {'_id': 'p1', 'distributorId': 'D1', 'productName': 'Item A', 'sku': 'A_10_8', 'mrp': 10, 'price': 8, 'stock': 5},
            ]),
            200,
          );
        }
        if (path == '/api/products/D2') {
          if (failD2Products) {
            return http.Response('timeout', 504);
          }
          return http.Response(
            json.encode([
              {'_id': 'p2', 'distributorId': 'D2', 'productName': 'Chikki', 'sku': '20_10_7', 'mrp': 10, 'price': 7, 'stock': 1189},
            ]),
            200,
          );
        }
        if (path.startsWith('/api/dashboard/stats/')) {
          return http.Response(json.encode({'summary': {}, 'recent_orders': []}), 200);
        }
        return http.Response('[]', 200);
      });

      final repo = MonitorRepository(
        apiClient: MonitorApiClient(
          baseUrl: 'http://localhost:3000/api',
          httpClient: mockClient,
        ),
      );
      await repo.connectLiveMonitor();
      expect(repo.snapshot!.products.where((p) => p.distributorId == 'D2'), isEmpty);

      // Now D2 succeeds on demand without logout/login
      failD2Products = false;
      await repo.refreshDistributorProducts('D2');
      final d2Products = repo.snapshot!.products.where((p) => p.distributorId == 'D2').toList();
      expect(d2Products.length, 1);
      expect(d2Products.first.stock, 1189);
      final d2Record = repo.snapshot!.distributors.firstWhere((d) => d.distributorId == 'D2');
      expect(d2Record.productsCount, 1);
    });

    test('UploadDiagnosticsAnalyzer & runDistributorUploadAudit surface Product, Stock, and Party upload errors',
        () async {
      final report = UploadDiagnosticsAnalyzer.analyze(
        distributorId: 'D1',
        distributorName: 'Balaji Traders',
        usageTier: DistributorUsageTier.active,
        totalOrders: 20,
        todayOrders: 3,
        activeSalesmenCount: 2,
        lastActivityAt: DateTime.now(),
        rawProducts: [
          // Ghost decimal duplicate + stock vs stockQuantity mismatch
          {
            'sku': 'P101_10_8.5',
            'sysCompCode': 'C1',
            'mrp': 10,
            'price': 8.5,
            'stock': 1189,
            'stockQuantity': 1239,
          },
          {
            'sku': 'P101_10.00_8.50',
            'sysCompCode': 'C1',
            'mrp': 10,
            'price': 8.5,
            'stock': 0,
            'stockQuantity': 0,
          },
          // Missing sysCompCode
          {
            'sku': 'MANUAL1',
            'sysCompCode': '',
            'mrp': 20,
            'price': 18,
            'stock': 5,
            'stockQuantity': 5,
          },
        ],
        rawCustomers: [
          {
            'customer_id': 'C001',
            'name': 'Ramesh Store',
            'area': '',
            'route': '',
            'sysCompCode': '',
            'customerCompanyKey': 'C001_1',
            'customer_company_key': '',
          },
          {
            'customer_id': 'GK0001',
            'name': 'New Mobile Shop',
            'area': 'Market',
            'route': 'R1',
            'sysCompCode': 'C1',
            'created_by': 'salesman',
          },
        ],
      );

      expect(report.productIssueCount, greaterThanOrEqualTo(3));
      expect(report.stockIssueCount, greaterThanOrEqualTo(1));
      expect(report.partyIssueCount, greaterThanOrEqualTo(3));
      expect(report.findings.any((f) => f.code == 'ERR-PROD-COMP'), isTrue);
      expect(report.findings.any((f) => f.code == 'ERR-PROD-GHOST'), isTrue);
      expect(report.findings.any((f) => f.code == 'ERR-STK-SPLIT'), isTrue);
      expect(report.findings.any((f) => f.code == 'ERR-PARTY-AREA'), isTrue);
      expect(report.findings.any((f) => f.code == 'ERR-PARTY-KEY'), isTrue);
      expect(report.findings.any((f) => f.code == 'ERR-PARTY-MOBILE'), isTrue);

      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/health') {
          return http.Response(json.encode({'status': 'OK', 'mongodb': true}), 200);
        }
        if (path == '/api/distributors') {
          return http.Response(
            json.encode([
              {'_id': 'd1', 'distributor_id': 'D1', 'name': 'Balaji Traders'},
            ]),
            200,
          );
        }
        if (path == '/api/products/D1') {
          return http.Response(
            json.encode([
              {
                '_id': 'p1',
                'distributorId': 'D1',
                'productName': 'Chikki',
                'sku': '20_10.00_7.14',
                'sysCompCode': '1',
                'mrp': 10,
                'price': 7.14,
                'stock': 1189,
                'stockQuantity': 1239,
              },
            ]),
            200,
          );
        }
        if (path == '/api/customers/D1') {
          return http.Response(
            json.encode([
              {
                '_id': 'c1',
                'customer_id': 'CUST1',
                'name': 'Sai Medical',
                'area': '',
                'route': 'East',
                'sysCompCode': '1',
              },
            ]),
            200,
          );
        }
        if (path == '/api/import/sync-state') {
          return http.Response(json.encode({'success': true, 'records': []}), 200);
        }
        if (path.startsWith('/api/dashboard/stats/')) {
          return http.Response(json.encode({'summary': {}, 'recent_orders': []}), 200);
        }
        return http.Response('[]', 200);
      });

      final repo = MonitorRepository(
        apiClient: MonitorApiClient(
          baseUrl: 'http://localhost:3000/api',
          httpClient: mockClient,
        ),
      );
      await repo.connectLiveMonitor();
      final liveReport = await repo.runDistributorUploadAudit('D1');
      expect(liveReport, isNotNull);
      expect(liveReport!.stockIssueCount, 1);
      expect(liveReport.partyIssueCount, 1);
      expect(
        repo.snapshot!.errors.any((e) => e.code == 'ERR-STK-SPLIT'),
        isTrue,
      );
      expect(
        repo.snapshot!.errors.any((e) => e.code == 'ERR-PARTY-AREA'),
        isTrue,
      );
    });
  });
}
