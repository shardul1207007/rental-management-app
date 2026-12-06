import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../backend/services/excel_generator.dart';
import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_overlay.dart';

class ReportsArchiveScreen extends StatefulWidget {
  const ReportsArchiveScreen({
    super.key,
    required this.property,
    required this.rooms,
  });

  final Property property;
  final List<Room> rooms;

  @override
  State<ReportsArchiveScreen> createState() => _ReportsArchiveScreenState();
}

class _ReportsArchiveScreenState extends State<ReportsArchiveScreen> {
  late String _selectedMonth;
  String _searchRoom = '';
  int? _filterYear;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _selectedMonth = AppDateUtils.billingMonthKey(DateTime.now());
  }

  List<String> get _recentMonths {
    final now = DateTime.now();
    return List.generate(12, (i) {
      final d = DateTime(now.year, now.month - i, 1);
      return AppDateUtils.billingMonthKey(d);
    });
  }

  Future<void> _exportExcel() async {
    setState(() => _isExporting = true);
    try {
      final firestore = context.read<FirestoreService>();
      final bills = await firestore
          .watchPropertyBillsForMonth(
            propertyId: widget.property.id,
            billingMonth: _selectedMonth,
            ownerId: widget.property.ownerId,
          )
          .first;
      final partials = await firestore.fetchPartialRequestsForMonth(
        propertyId: widget.property.id,
        billingMonth: _selectedMonth,
        ownerId: widget.property.ownerId,
      );
      final issues = await firestore.fetchIssuesForMonth(
        propertyId: widget.property.id,
        billingMonth: _selectedMonth,
        ownerId: widget.property.ownerId,
      );

      await ExcelGenerator.generateAndShareMonthlyLedger(
        property: widget.property,
        billingMonth: _selectedMonth,
        rooms: widget.rooms,
        bills: bills,
        partialRequests: partials,
        issuesNotices: issues,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Excel export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return LoadingOverlay(
      isLoading: _isExporting,
      message: 'Building multi-sheet .xlsx ledger...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Reports & Archived Tenants')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Month-End Excel (.xlsx) Ledger Export',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Exports Monthly Summary, Room-by-Room Payment Ledger (=SUM totals), and Extensions & Issues Log.',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _selectedMonth,
                      decoration:
                          const InputDecoration(labelText: 'Select Month (YYYY-MM)'),
                      items: _recentMonths
                          .map(
                            (m) => DropdownMenuItem(
                              value: m,
                              child: Text(
                                '${AppDateUtils.formatBillingMonth(m)} ($m)',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedMonth = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Generate & Share .xlsx Workbook'),
                      onPressed: _isExporting ? null : _exportExcel,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'App Storage → Archived Tenants (Move-Out PDFs)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'Search Room No.',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(() => _searchRoom = v.trim()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    value: _filterYear,
                    decoration: const InputDecoration(labelText: 'Year'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('All'),
                      ),
                      for (var y = DateTime.now().year; y >= 2022; y--)
                        DropdownMenuItem<int?>(
                          value: y,
                          child: Text('$y'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _filterYear = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<ArchivedSettlement>>(
              stream: firestore.watchArchivedSettlements(
                widget.property.id,
                ownerId: widget.property.ownerId,
              ),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final all = snapshot.data ?? const [];
                final filtered = all.where((item) {
                  final matchRoom = _searchRoom.isEmpty ||
                      item.roomNumber
                          .toLowerCase()
                          .contains(_searchRoom.toLowerCase());
                  final matchYear =
                      _filterYear == null || item.moveOutYear == _filterYear;
                  return matchRoom && matchYear;
                }).toList();

                if (filtered.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: EmptyStateWidget(
                      icon: Icons.folder_copy_outlined,
                      title: 'No Archived Tenancies',
                      subtitle:
                          'Completed move-out settlement PDFs are archived here.',
                    ),
                  );
                }

                return Column(
                  children: [
                    for (final archive in filtered)
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const Icon(
                            Icons.picture_as_pdf,
                            color: AppTheme.overdueRed,
                          ),
                          title: Text(
                            '${archive.roomNumber} • ${archive.tenantName}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            'Moved out ${AppDateUtils.formatDate(archive.moveOutDate)} • Refund: ${CurrencyFormatter.format(archive.refundableDeposit)}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.open_in_new),
                            onPressed: () async {
                              final uri = Uri.tryParse(archive.pdfUrl);
                              if (uri != null) {
                                await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                );
                              }
                            },
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
