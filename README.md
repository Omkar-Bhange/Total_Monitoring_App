# Total Solution Monitor

Standalone Flutter monitoring frontend for the **Total Solution** distributor–salesman ERP system (`TotalMobileApp`), built as a separate repository-ready project without modifying the existing backend.

## Screens Included
1. **Login** (`lib/ui/features/auth/login_screen.dart`) — Connect to Production (`https://totalmobileapp.onrender.com/api`), Localhost (`http://localhost:3000/api`), Emulator (`http://10.0.2.2:3000/api`), or Demo Mode, with live `/api/health` testing.
2. **Dashboard** (`lib/ui/features/dashboard/dashboard_screen.dart`) — 6 KPI cards, 7-day Orders Trend bar chart, Order Status donut chart, quick shortcuts, distributor pulse, and recent activity timeline.
3. **Distributors** (`lib/ui/features/distributors/distributors_screen.dart`) — Searchable list of distributors with copyable `distributor_id`, salesmen count, order metrics, stock freshness, and sync health alerts.
4. **Distributor Details** (`lib/ui/features/distributors/distributor_details_screen.dart`) — 4 tabs (`Overview`, `Salesmen`, `Orders`, `Stock & Sync`) + Operational Traceability (`Last Stock Update`, `Last Order Download`, `Desktop Master Sync State`, `Last Error`).
5. **Salesmen** (`lib/ui/features/salesmen/salesmen_screen.dart`) — Highlights every salesman's copyable **`salesman_id` (`SSMcode`)** for Desktop ERP linking, plus usage purpose and regularity (`Regular`, `Occasional`, `New / Idle`, `Inactive`).
6. **Salesman Details** (`lib/ui/features/salesmen/salesman_details_screen.dart`) — Prominent Desktop ERP Linking card (`SSMcode`), order/collection analytics, permissions matrix, and recent orders.
7. **Orders** (`lib/ui/features/orders/orders_screen.dart`) — Order monitoring with `SSMcode` badge, Desktop Excel export readiness checks, order line-item modal, and live `GET /api/orders/download/:distributorId` probe.
8. **Distributor Stock Monitor** (`lib/ui/features/stock/stock_screen.dart`) — Per-distributor SKU stock levels, out-of-stock/low-stock alerts, company filters, and last desktop stock sync timestamps.
9. **Sync & Activity Tracker** (`lib/ui/features/sync_activity/sync_activity_screen.dart`) — Tracks desktop stock pushes (`updatedBy: desktop-stock-sync`), customer sync state, order downloads, and chronological activity feed.
10. **Error Center & Error Details** (`lib/ui/features/errors/error_center_screen.dart`, `error_details_screen.dart`) — Surfaces real `/api/import/sync-state` `409` conflicts, missing `SSMcode` / SKU order export warnings, stale stock alerts, and captured API failures with root cause & step-by-step fix checklists.

## Running
```bash
cd TotalSolutionMonitor
flutter pub get
flutter run
```

## Testing & Static Analysis
```bash
flutter analyze
flutter test
```
