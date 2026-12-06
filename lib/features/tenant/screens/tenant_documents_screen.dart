import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_utils.dart';
import '../../../models/models.dart';
import '../../../widgets/network_image_viewer.dart';

class TenantDocumentsScreen extends StatelessWidget {
  const TenantDocumentsScreen({
    super.key,
    required this.tenancy,
    required this.bills,
  });

  final Tenancy tenancy;
  final List<MonthlyBill> bills;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final paidBills = bills.where((b) => b.status == BillStatus.paid).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('My Documents & Payment History')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Agreement & House Rules Sign-Off',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Agreement: ${AppDateUtils.formatDate(tenancy.agreementStartDate)} → ${AppDateUtils.formatDate(tenancy.agreementExpiryDate)}',
                  ),
                  Text(
                    'Rules Accepted: ${AppDateUtils.formatDateTime(tenancy.rulesAcceptedAt)}',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      if (tenancy.agreementDocUrl != null)
                        NetworkImageThumbnail(
                          imageUrl: tenancy.agreementDocUrl!,
                          caption: 'Rental Agreement',
                        ),
                      if (tenancy.idProofUrl != null)
                        NetworkImageThumbnail(
                          imageUrl: tenancy.idProofUrl!,
                          caption: 'ID Proof',
                        ),
                      for (var i = 0; i < tenancy.moveInPhotoUrls.length; i++)
                        NetworkImageThumbnail(
                          imageUrl: tenancy.moveInPhotoUrls[i],
                          caption: 'Move-In Photo ${i + 1}',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'House Rules',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          StreamBuilder<List<PropertyRule>>(
            stream: firestore.watchPropertyRules(tenancy.propertyId),
            builder: (context, snapshot) {
              final rules = (snapshot.data ?? const [])
                  .where((r) => r.appliesToCategory(tenancy.roomCategory))
                  .toList();
              if (rules.isEmpty) {
                return const Text('No custom property rules.');
              }
              return Card(
                child: Column(
                  children: [
                    for (final r in rules)
                      ListTile(
                        title: Text(
                          r.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(r.description),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          const Text(
            'Approved Payment Receipts',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          if (paidBills.isEmpty)
            const Text('No approved payments recorded yet.')
          else
            for (final b in paidBills)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(
                    Icons.receipt_long,
                    color: AppTheme.paidGreen,
                  ),
                  title: Text(AppDateUtils.formatBillingMonth(b.billingMonth)),
                  subtitle: Text(
                    'Paid ${CurrencyFormatter.format(b.amountPaid)} via ${b.paymentMode?.label ?? '-'} on ${AppDateUtils.formatDate(b.verifiedAt ?? b.paidAt)}',
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
