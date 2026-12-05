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
import 'package:total_solution_monitor/main.dart';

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
      await tester.tap(find.text('Sync & Activity Tracker'));
      await tester.pumpAndSettle();
      expect(find.text('Desktop ERP Sync Status per Distributor'), findsOneWidget);
      await tester.tap(find.textContaining('Activity Timeline'));
      await tester.pumpAndSettle();
      await tester.pageBack();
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
  });
}
