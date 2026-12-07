import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../ui/core/app_theme.dart';
import '../models/monitor_models.dart';

/// Production Call (`tel:`), WhatsApp (`wa.me`), and EOD Report formatting service.
class SupportActions {
  /// Test hook allowing unit/widget tests to intercept outgoing URIs cleanly.
  static Future<bool> Function(Uri uri)? debugLaunchOverride;

  static String normalizeDialPhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7) return '';
    return hasPlus ? '+$digits' : digits;
  }

  static String normalizeWhatsAppPhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7) return '';
    if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    if (digits.length == 10) {
      return '91$digits';
    }
    return digits;
  }

  static Uri? buildTelUri(String phone) {
    final normalized = normalizeDialPhone(phone);
    if (normalized.isEmpty) return null;
    return Uri(scheme: 'tel', path: normalized);
  }

  static Uri buildWhatsAppUri({String? phone, required String message}) {
    final waDigits =
        phone == null ? '' : normalizeWhatsAppPhone(phone);
    final query = <String, String>{'text': message};
    if (waDigits.isEmpty) {
      return Uri.https('wa.me', '/', query);
    }
    return Uri.https('wa.me', '/$waDigits', query);
  }

  static Future<bool> _launch(Uri uri) async {
    if (debugLaunchOverride != null) {
      return debugLaunchOverride!(uri);
    }
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<void> dialPhone(
    BuildContext context,
    String phone, {
    String? contactName,
  }) async {
    final uri = buildTelUri(phone);
    if (uri == null) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            contactName != null
                ? 'No valid phone number saved for $contactName'
                : 'No valid phone number available',
          ),
        ),
      );
      return;
    }

    final launched = await _launch(uri);
    if (!launched && context.mounted) {
      await Clipboard.setData(ClipboardData(text: uri.path));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Dialer unavailable — copied ${uri.path} to clipboard',
          ),
        ),
      );
    }
  }

  static Future<void> openWhatsApp(
    BuildContext context, {
    String? phone,
    required String message,
    String? contactName,
  }) async {
    final uri = buildWhatsAppUri(phone: phone, message: message);
    final launched = await _launch(uri);
    if (!launched && context.mounted) {
      await Clipboard.setData(ClipboardData(text: message));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            contactName != null
                ? 'WhatsApp unavailable — copied message for $contactName'
                : 'WhatsApp unavailable — copied report to clipboard',
          ),
        ),
      );
    }
  }
}

class DailyDigestBuilder {
  static String buildNetworkDigest(
    MonitorSnapshot snap, {
    bool includeDistributors = true,
    bool includeAlerts = true,
    bool includeLoads = true,
    bool includeUnlinkedCodes = true,
  }) {
    final nowLabel = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    final todayOrders =
        snap.distributors.fold<int>(0, (sum, d) => sum + d.todayOrders);
    final pendingDownloads = snap.pendingOrders;

    final buf = StringBuffer()
      ..writeln('*Total Solution ERP — Daily Digest*')
      ..writeln('_${snap.isDemoMode ? "Demo Snapshot" : "Live"} • ${nowLabel}_')
      ..writeln()
      ..writeln('*Network Overview*')
      ..writeln(
        '• Active Distributors: *${snap.activeDistributors}* / ${snap.totalDistributors}',
      )
      ..writeln('• Active Salesmen: *${snap.activeRegularSalesmen}* / ${snap.totalSalesmen}')
      ..writeln('• Today Orders: *$todayOrders*')
      ..writeln(
        '• Total Orders: *${snap.totalOrders}* (${Formatters.currency(snap.totalOrderValue)})',
      )
      ..writeln('• Pending Desktop Downloads: *$pendingDownloads*')
      ..writeln('• Stock Synced Today: *${snap.stockUpdatedTodayCount}* distributor(s)');

    if (includeLoads && snap.loadAdoptionSummaries.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('*Load Delivery Dispatch*')
        ..writeln(
          '• Distributors Using: *${snap.loadDeliveryUsersCount}* / ${snap.totalDistributors}',
        );
      if (snap.totalLoadsCount > 0) {
        final delivered = snap.loadDeliveries
            .fold<int>(0, (s, l) => s + l.deliveredBills);
        final totalBills =
            snap.loadDeliveries.fold<int>(0, (s, l) => s + l.totalBills);
        buf.writeln(
          '• Loads: *${snap.totalLoadsCount}* (${snap.unassignedLoadsCount} unassigned) • $delivered/$totalBills bills delivered',
        );
      }
    }

    if (includeDistributors) {
      final activeDists = snap.distributors
          .where((d) => d.isActivelyUsing || d.todayOrders > 0)
          .take(6)
          .toList();
      if (activeDists.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('*Top Active Distributors*');
        for (final d in activeDists) {
          final stockSync = Formatters.relative(d.lastStockUpdate);
          buf.writeln(
            '• ${d.name}: ${d.todayOrders} today (${d.pendingOrders} pending) • Stock $stockSync',
          );
        }
      }
    }

    if (includeUnlinkedCodes) {
      final newIdle = snap.salesmen
          .where((s) => s.isActive && s.ordersCount == 0)
          .take(5)
          .toList();
      if (newIdle.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('*New Salesman Codes (Check Desktop ERP)*');
        for (final s in newIdle) {
          buf.writeln('• ${s.salesmanCode} — ${s.name} (${s.distributorName})');
        }
      }
    }

    if (includeAlerts) {
      final openAlerts = snap.errors
          .where((e) => !e.isResolved && e.isActiveAccount)
          .take(5)
          .toList();
      buf
        ..writeln()
        ..writeln('*Active Alerts (${snap.openErrorCount})*');
      if (openAlerts.isEmpty) {
        buf.writeln('• All active distributors synced cleanly.');
      } else {
        for (final err in openAlerts) {
          buf.writeln('• [${err.code}] ${err.distributorName}: ${err.summary}');
        }
      }
    }

    return buf.toString().trimRight();
  }

  static String buildDistributorDigest(
    MonitorSnapshot snap,
    DistributorRecord d,
  ) {
    final nowLabel = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    final distSalesmen =
        snap.salesmen.where((s) => s.distributorId == d.distributorId).toList();
    final activeSm = distSalesmen.where((s) => s.ordersCount > 0).length;
    final openErrs = snap.errors
        .where((e) => !e.isResolved && e.distributorId == d.distributorId)
        .toList();

    final buf = StringBuffer()
      ..writeln('*${d.name} — ERP Status Update*')
      ..writeln('_$nowLabel • ID: ${d.distributorId}_')
      ..writeln()
      ..writeln('• Today Orders: *${d.todayOrders}*')
      ..writeln(
        '• Total Orders: *${d.totalOrders}* (${Formatters.currency(d.totalOrderValue)})',
      )
      ..writeln(
        '• Desktop Downloads: *${d.downloadedOrders}* done / *${d.pendingOrders}* pending',
      )
      ..writeln(
        '• Collections: *${Formatters.currency(d.totalCollected)}*',
      )
      ..writeln(
        '• Last Stock Sync: *${Formatters.relative(d.lastStockUpdate)}* (${d.productsCount} SKUs)',
      )
      ..writeln('• Active Salesmen: *$activeSm* / ${distSalesmen.length}');

    if (openErrs.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('*Attention Needed (${openErrs.length}):*');
      for (final err in openErrs.take(3)) {
        buf.writeln('• ${err.title}: ${err.summary}');
      }
    }

    return buf.toString().trimRight();
  }

  static String buildErrorFollowUpMessage(MonitorErrorRecord error) {
    switch (error.category) {
      case ErrorCategory.desktopSync:
      case ErrorCategory.stockIntegrity:
        return 'Hello ${error.distributorName},\n'
            'We noticed a Desktop ERP sync alert in Total Solution:\n'
            '• Alert: ${error.title} (${error.code})\n'
            '• Detail: ${error.summary}\n'
            '${error.sku != null && error.sku!.isNotEmpty ? "• Affected SKU: ${error.sku}\n" : ""}'
            'Please check and re-run Desktop Stock Sync so mobile orders stay up to date.';
      case ErrorCategory.orderDownload:
        return 'Hello ${error.distributorName},\n'
            'We detected an order export issue (${error.code}):\n'
            '${error.summary}\n'
            '${error.orderNumber != null && error.orderNumber!.isNotEmpty ? "Order #: ${error.orderNumber}\n" : ""}'
            'Please verify the salesman SSMcode and product SKUs in Desktop ERP before downloading orders.';
      case ErrorCategory.salesmanLinking:
        return 'Hello ${error.distributorName},\n'
            'Reminder: Salesman ${error.salesmanName ?? ""} (${error.salesmanCode ?? ""}) needs to be added/verified in your Desktop ERP Salesman Master so their orders link properly.';
      case ErrorCategory.apiNetwork:
        return 'Hello ${error.distributorName},\n'
            'Checking in regarding alert ${error.code}: ${error.summary}. Please let us know if you need support.';
    }
  }

  static String buildSalesmanFollowUpMessage(SalesmanRecord s) {
    if (s.ordersCount == 0) {
      return 'Hello ${s.name},\n'
          'Your Total Solution app account under ${s.distributorName} is ready.\n'
          'Your Linking Code (SSMcode): *${s.salesmanCode}*\n'
          'Please confirm with office once ${s.salesmanCode} is linked in Desktop ERP so you can begin taking orders.';
    }
    return 'Hello ${s.name} (${s.salesmanCode}),\n'
        'Checking in from ${s.distributorName} Monitor:\n'
        '• Orders Placed: ${s.ordersCount} (${s.todayOrdersCount} today)\n'
        '• Order Value: ${Formatters.currency(s.totalOrderValue)}\n'
        'Let us know if you face any app or stock sync issue.';
  }
}
