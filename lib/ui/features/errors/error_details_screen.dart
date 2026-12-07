import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/models/monitor_models.dart';
import '../../../data/services/support_actions.dart';
import '../../core/app_theme.dart';
import '../../core/shared_widgets.dart';

class ErrorDetailsScreen extends StatelessWidget {
  const ErrorDetailsScreen({
    super.key,
    required this.error,
    required this.onToggleResolved,
    required this.onRerunChecks,
    this.distributorPhone,
    this.salesmanPhone,
  });

  final MonitorErrorRecord error;
  final Future<void> Function() onToggleResolved;
  final Future<void> Function() onRerunChecks;
  final String? distributorPhone;
  final String? salesmanPhone;

  @override
  Widget build(BuildContext context) {
    final isCritical = error.severity == ErrorSeverity.critical;
    final headerColor = error.isResolved
        ? AppColors.green
        : (isCritical ? AppColors.red : AppColors.amber);
    final headerTint = error.isResolved
        ? AppColors.greenTint
        : (isCritical ? AppColors.redTint : AppColors.amberTint);

    final diagnosticsText = const JsonEncoder.withIndent('  ').convert({
      'code': error.code,
      'distributorId': error.distributorId,
      'distributorName': error.distributorName,
      'salesmanCode': error.salesmanCode,
      'orderNumber': error.orderNumber,
      'sku': error.sku,
      'endpoint': error.endpoint,
      'httpStatus': error.httpStatus,
      'detectedAt': error.detectedAt.toIso8601String(),
      'context': error.technicalContext,
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          SubScreenHeaderBar(
            title: 'Error Details',
            trailing: IconButton(
              tooltip: 'Copy Diagnostics JSON',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: diagnosticsText));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Copied technical diagnostics to clipboard'),
                  ),
                );
              },
              icon: const Icon(Icons.copy_all_rounded),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
              children: [
          // Header Summary
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: headerTint,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: headerColor.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusPill(
                      label: error.isResolved ? 'RESOLVED' : error.code,
                      color: Colors.white,
                      backgroundColor: headerColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        Formatters.dateTime(error.detectedAt),
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: headerColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  error.title,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  error.summary,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Account & Salesman Activity Context
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Distributor & Salesman Impact',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    StatusPill(
                      label:
                          error.isActiveAccount ? 'Actively Using' : 'Dormant',
                      color: error.isActiveAccount
                          ? AppColors.green
                          : AppColors.textMuted,
                      backgroundColor: error.isActiveAccount
                          ? AppColors.greenTint
                          : AppColors.background,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  error.distributorName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Orders: ${error.distributorTotalOrders} (${error.distributorTodayOrders} today) • Active Salesmen: ${error.distributorActiveSalesmen} • Last Active: ${Formatters.dateTime(error.distributorLastActiveAt)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (error.salesmanName != null || error.salesmanCode != null) ...[
                  const Divider(height: 16),
                  Text(
                    'Salesman: ${error.salesmanName ?? "Unknown"} (${error.salesmanCode ?? "No SSMcode"})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Orders: ${error.salesmanOrdersCount ?? 0} • Last Active: ${Formatters.dateTime(error.salesmanLastActiveAt)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    CopyableCodeChip(
                      code: error.distributorId,
                      prefix: 'DIST:',
                      backgroundColor: AppColors.blueTint,
                      foregroundColor: AppColors.primaryDark,
                    ),
                    if (error.salesmanCode != null)
                      CopyableCodeChip(
                        code: error.salesmanCode!,
                        prefix: 'SSMcode:',
                      ),
                    if (error.orderNumber != null)
                      CopyableCodeChip(
                        code: error.orderNumber!,
                        prefix: 'Order:',
                        backgroundColor: AppColors.purpleTint,
                        foregroundColor: AppColors.purple,
                      ),
                    if (error.sku != null)
                      CopyableCodeChip(
                        code: error.sku!,
                        prefix: 'SKU:',
                        backgroundColor: AppColors.amberTint,
                        foregroundColor: AppColors.amber,
                      ),
                  ],
                ),
                if (error.endpoint != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Endpoint: ${error.endpoint}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SupportContactButtons(
                  phone: distributorPhone ?? '',
                  whatsappMessage:
                      DailyDigestBuilder.buildErrorFollowUpMessage(error),
                  contactName: error.distributorName,
                  expand: true,
                ),
                if (salesmanPhone != null &&
                    salesmanPhone!.trim().isNotEmpty &&
                    salesmanPhone != distributorPhone) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => SupportActions.dialPhone(
                        context,
                        salesmanPhone!,
                        contactName: error.salesmanName,
                      ),
                      icon: const Icon(Icons.phone_forwarded_outlined, size: 16),
                      label: Text(
                        'Call Salesman (${error.salesmanName ?? error.salesmanCode})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Root Cause
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.troubleshoot_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Root Cause Analysis',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  error.rootCause,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Resolution Checklist
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.checklist_rounded,
                      size: 18,
                      color: AppColors.green,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'How to Fix',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...error.resolutionSteps.asMap().entries.map((entry) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 11,
                          backgroundColor: AppColors.blueTint,
                          child: Text(
                            '${entry.key + 1}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.value,
                            style: const TextStyle(fontSize: 13, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Raw Diagnostics
          SectionCard(
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text(
                'Raw Technical Diagnostics',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
              ),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SelectableText(
                    diagnosticsText,
                    style: const TextStyle(
                      color: Color(0xFFD6E4FF),
                      fontSize: 11.5,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await onRerunChecks();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Re-ran backend diagnostics'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Re-run Check'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    await onToggleResolved();
                    if (context.mounted) Navigator.pop(context);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        error.isResolved ? AppColors.amber : AppColors.green,
                  ),
                  icon: Icon(
                    error.isResolved
                        ? Icons.restart_alt_rounded
                        : Icons.check_circle_rounded,
                  ),
                  label: Text(
                    error.isResolved ? 'Reopen Issue' : 'Mark Resolved',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }
}
