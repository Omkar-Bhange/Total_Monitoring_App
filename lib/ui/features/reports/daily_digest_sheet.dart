import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/models/monitor_models.dart';
import '../../../data/services/support_actions.dart';
import '../../core/app_theme.dart';

Future<void> showDailyDigestSheet(
  BuildContext context,
  MonitorSnapshot snapshot, {
  String? initialDistributorId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _DailyDigestSheet(
      snapshot: snapshot,
      initialDistributorId: initialDistributorId,
    ),
  );
}

class _DailyDigestSheet extends StatefulWidget {
  const _DailyDigestSheet({
    required this.snapshot,
    this.initialDistributorId,
  });

  final MonitorSnapshot snapshot;
  final String? initialDistributorId;

  @override
  State<_DailyDigestSheet> createState() => _DailyDigestSheetState();
}

class _DailyDigestSheetState extends State<_DailyDigestSheet> {
  late String _scopeDistId;
  bool _includeDistributors = true;
  bool _includeLoads = true;
  bool _includeUnlinkedCodes = true;
  bool _includeAlerts = true;
  late final TextEditingController _previewCtrl;

  @override
  void initState() {
    super.initState();
    _scopeDistId = widget.initialDistributorId ?? 'ALL';
    _previewCtrl = TextEditingController(text: _generateReport());
  }

  @override
  void dispose() {
    _previewCtrl.dispose();
    super.dispose();
  }

  DistributorRecord? get _selectedDistributor {
    if (_scopeDistId == 'ALL') return null;
    return widget.snapshot.distributors
        .where((d) => d.distributorId == _scopeDistId)
        .firstOrNull;
  }

  String _generateReport() {
    final dist = _selectedDistributor;
    if (dist != null) {
      return DailyDigestBuilder.buildDistributorDigest(widget.snapshot, dist);
    }
    return DailyDigestBuilder.buildNetworkDigest(
      widget.snapshot,
      includeDistributors: _includeDistributors,
      includeLoads: _includeLoads,
      includeUnlinkedCodes: _includeUnlinkedCodes,
      includeAlerts: _includeAlerts,
    );
  }

  void _rebuildPreview() {
    _previewCtrl.text = _generateReport();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.snapshot;
    final selectedDist = _selectedDistributor;
    final hasPhone = selectedDist != null &&
        SupportActions.normalizeWhatsAppPhone(selectedDist.phone).isNotEmpty;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        14,
        18,
        18 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.greenTint,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.summarize_rounded,
                    color: AppColors.green,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Daily WhatsApp Digest',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Customize, copy, or send directly on WhatsApp',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _scopeDistId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Report Scope',
                prefixIcon: Icon(Icons.storefront_outlined, size: 18),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem(
                  value: 'ALL',
                  child: Text('All Distributors (Network Summary)'),
                ),
                ...snap.distributors.map(
                  (d) => DropdownMenuItem(
                    value: d.distributorId,
                    child: Text(
                      d.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (v) {
                _scopeDistId = v ?? 'ALL';
                _rebuildPreview();
              },
            ),
            if (_scopeDistId == 'ALL') ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilterChip(
                    label: const Text('Top Distributors'),
                    selected: _includeDistributors,
                    onSelected: (v) {
                      _includeDistributors = v;
                      _rebuildPreview();
                    },
                  ),
                  FilterChip(
                    label: const Text('Load Delivery'),
                    selected: _includeLoads,
                    onSelected: (v) {
                      _includeLoads = v;
                      _rebuildPreview();
                    },
                  ),
                  FilterChip(
                    label: const Text('New SSMcodes'),
                    selected: _includeUnlinkedCodes,
                    onSelected: (v) {
                      _includeUnlinkedCodes = v;
                      _rebuildPreview();
                    },
                  ),
                  FilterChip(
                    label: const Text('Open Alerts'),
                    selected: _includeAlerts,
                    onSelected: (v) {
                      _includeAlerts = v;
                      _rebuildPreview();
                    },
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Flexible(
              child: TextField(
                controller: _previewCtrl,
                maxLines: 12,
                minLines: 7,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: _previewCtrl.text),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Daily digest copied to clipboard'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text('Copy Report'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: () async {
                      await SupportActions.openWhatsApp(
                        context,
                        phone: hasPhone ? selectedDist.phone : null,
                        message: _previewCtrl.text,
                        contactName: selectedDist?.name,
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                    ),
                    icon: const Icon(Icons.chat_rounded, size: 17),
                    label: Text(
                      hasPhone
                          ? 'WhatsApp ${selectedDist.name.split(" ").first}'
                          : 'Share on WhatsApp',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
