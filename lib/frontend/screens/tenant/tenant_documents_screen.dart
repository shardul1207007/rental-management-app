import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../../backend/services/storage_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/loading_overlay.dart';
import '../../widgets/network_image_viewer.dart';
import '../../widgets/status_badge.dart';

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
    return Scaffold(
      appBar: AppBar(title: const Text('Upload & View Documents')),
      body: TenantDocumentsView(tenancy: tenancy, bills: bills),
    );
  }
}

class TenantDocumentsView extends StatefulWidget {
  const TenantDocumentsView({
    super.key,
    required this.tenancy,
    required this.bills,
    this.preloadedIssues,
  });

  final Tenancy tenancy;
  final List<MonthlyBill> bills;
  final List<IssueNotice>? preloadedIssues;

  @override
  State<TenantDocumentsView> createState() => _TenantDocumentsViewState();
}

class _TenantDocumentsViewState extends State<TenantDocumentsView> {
  final _picker = ImagePicker();
  bool _isUploading = false;
  String _uploadStatusText = 'Uploading document...';

  Future<void> _pickAndUploadDocument(TenantDocumentType docType) async {
    String? customLabel;
    if (docType == TenantDocumentType.other) {
      customLabel = await _askDocumentLabel();
      if (!mounted || customLabel == null) return;
    }

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_rounded),
                title: const Text('Choose from Gallery'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded),
                title: const Text('Take Photo with Camera'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;

    final picked = await _picker.pickImage(source: source, imageQuality: 85);
    if (picked == null || !mounted) return;

    final displayLabel =
        (customLabel != null && customLabel.isNotEmpty)
            ? customLabel
            : docType.label;

    setState(() {
      _isUploading = true;
      _uploadStatusText = 'Uploading $displayLabel...';
    });

    final messenger = ScaffoldMessenger.of(context);
    try {
      final storage = context.read<StorageService>();
      final firestore = context.read<FirestoreService>();
      final url = await storage.uploadXFile(
        file: picked,
        storagePath:
            'tenancies/${widget.tenancy.propertyId}/kyc_${docType.value}_${widget.tenancy.id}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await firestore.uploadTenantDocument(
        tenancy: widget.tenancy,
        docType: docType,
        fileUrl: url,
        customLabel: customLabel,
      );
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('$displayLabel uploaded and shared with owner!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Upload failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<String?> _askDocumentLabel() async {
    var entered = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Document Name'),
        content: TextField(
          autofocus: true,
          onChanged: (v) => entered = v,
          decoration: const InputDecoration(
            labelText: 'e.g. Driving License / Passport / Voter ID',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(
              entered.trim().isEmpty ? 'Other KYC Document' : entered.trim(),
            ),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  String? _latestUrlForType(
    TenantDocumentType type,
    List<IssueNotice> kycRecords,
    String? directUrl,
  ) {
    for (final rec in kycRecords) {
      if (rec.photoUrl != null && rec.description == type.value) {
        return rec.photoUrl;
      }
    }
    return directUrl;
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final paidBills =
        widget.bills.where((b) => b.status == BillStatus.paid).toList();

    return LoadingOverlay(
      isLoading: _isUploading,
      message: _uploadStatusText,
      child: widget.preloadedIssues != null
          ? _buildBody(context, firestore, widget.preloadedIssues!, paidBills)
          : StreamBuilder<List<IssueNotice>>(
              stream: firestore.watchTenantIssues(
                widget.tenancy.id,
                tenantUid: widget.tenancy.tenantUid,
              ),
              builder: (context, docsSnap) => _buildBody(
                context,
                firestore,
                docsSnap.data ?? const [],
                paidBills,
              ),
            ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    FirestoreService firestore,
    List<IssueNotice> issues,
    List<MonthlyBill> paidBills,
  ) {
    final kycRecords = issues
        .where((i) => i.type == IssueNoticeType.kycDocument)
        .toList();

          final aadhaarUrl = _latestUrlForType(
            TenantDocumentType.aadhaar,
            kycRecords,
            widget.tenancy.aadhaarCardUrl ?? widget.tenancy.idProofUrl,
          );
          final panUrl = _latestUrlForType(
            TenantDocumentType.pan,
            kycRecords,
            widget.tenancy.panCardUrl,
          );
          final otherDocs = kycRecords
              .where(
                (i) =>
                    i.photoUrl != null &&
                    i.description == TenantDocumentType.other.value,
              )
              .toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppTheme.heroGradient,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: AppTheme.softShadow(AppTheme.primaryIndigo),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: AppTheme.creamWhite.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.badge_rounded,
                        color: AppTheme.creamWhite,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'KYC & Tenant Documents',
                            style: TextStyle(
                              color: AppTheme.creamWhite,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Upload your Aadhaar Card, PAN Card, or other ID proof directly to share with the owner.',
                            style: TextStyle(
                              color: AppTheme.creamHighlight.withValues(
                                alpha: 0.9,
                              ),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _DocumentUploadCard(
                icon: Icons.credit_card_rounded,
                title: 'Aadhaar Card',
                subtitle: 'Government identity & address proof',
                imageUrl: aadhaarUrl,
                buttonLabel: aadhaarUrl != null
                    ? 'Re-upload Aadhaar Card'
                    : 'Upload Aadhaar Card',
                onUploadPressed: _isUploading
                    ? null
                    : () => _pickAndUploadDocument(TenantDocumentType.aadhaar),
              ),
              const SizedBox(height: 12),
              _DocumentUploadCard(
                icon: Icons.badge_outlined,
                title: 'PAN Card',
                subtitle: 'Permanent Account Number KYC proof',
                imageUrl: panUrl,
                buttonLabel:
                    panUrl != null ? 'Re-upload PAN Card' : 'Upload PAN Card',
                onUploadPressed: _isUploading
                    ? null
                    : () => _pickAndUploadDocument(TenantDocumentType.pan),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.upload_file_rounded,
                            color: AppTheme.secondaryTeal,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Other KYC / Additional Documents',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Upload Voter ID, Driving License, Company ID, or address proof.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      if (otherDocs.isNotEmpty ||
                          widget.tenancy.otherDocUrl != null) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (otherDocs.isEmpty &&
                                widget.tenancy.otherDocUrl != null)
                              NetworkImageThumbnail(
                                imageUrl: widget.tenancy.otherDocUrl!,
                                caption: 'Additional ID',
                              ),
                            for (final d in otherDocs)
                              NetworkImageThumbnail(
                                imageUrl: d.photoUrl!,
                                caption: d.title,
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('Upload Other Document'),
                        onPressed: _isUploading
                            ? null
                            : () => _pickAndUploadDocument(
                                  TenantDocumentType.other,
                                ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Agreement & Move-In Records',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Agreement: ${AppDateUtils.formatDate(widget.tenancy.agreementStartDate)} → ${AppDateUtils.formatDate(widget.tenancy.agreementExpiryDate)}',
                      ),
                      Text(
                        'Rules Accepted: ${AppDateUtils.formatDateTime(widget.tenancy.rulesAcceptedAt)}',
                      ),
                      const SizedBox(height: 10),
                      if (widget.tenancy.agreementDocUrl == null &&
                          widget.tenancy.shopActLicenseUrl == null &&
                          widget.tenancy.moveInPhotoUrls.isEmpty)
                        const Text(
                          'No agreement or move-in photos attached yet.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textMuted,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (widget.tenancy.agreementDocUrl != null)
                              NetworkImageThumbnail(
                                imageUrl: widget.tenancy.agreementDocUrl!,
                                caption: 'Rental Agreement',
                              ),
                            if (widget.tenancy.shopActLicenseUrl != null)
                              NetworkImageThumbnail(
                                imageUrl: widget.tenancy.shopActLicenseUrl!,
                                caption: 'Shop Act License',
                              ),
                            for (var i = 0;
                                i < widget.tenancy.moveInPhotoUrls.length;
                                i++)
                              NetworkImageThumbnail(
                                imageUrl: widget.tenancy.moveInPhotoUrls[i],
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
                stream: firestore.watchPropertyRules(widget.tenancy.propertyId),
                builder: (context, snapshot) {
                  final rules = (snapshot.data ?? const [])
                      .where(
                        (r) => r.appliesToCategory(widget.tenancy.roomCategory),
                      )
                      .toList();
                  if (rules.isEmpty) {
                    return const Text(
                      'No custom property rules.',
                      style: TextStyle(color: AppTheme.textMuted),
                    );
                  }
                  return Card(
                    child: Column(
                      children: [
                        for (final r in rules)
                          ListTile(
                            title: Text(
                              r.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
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
                const Text(
                  'No approved payments recorded yet.',
                  style: TextStyle(color: AppTheme.textMuted),
                )
              else
                for (final b in paidBills)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(
                        Icons.receipt_long,
                        color: AppTheme.paidGreen,
                      ),
                      title: Text(
                        AppDateUtils.formatBillingMonth(b.billingMonth),
                      ),
                      subtitle: Text(
                        'Paid ${CurrencyFormatter.format(b.amountPaid)} via ${b.paymentMode?.label ?? '-'} on ${AppDateUtils.formatDate(b.verifiedAt ?? b.paidAt)}',
                      ),
                    ),
                  ),
            ],
          );
  }
}

class _DocumentUploadCard extends StatelessWidget {
  const _DocumentUploadCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.buttonLabel,
    required this.onUploadPressed,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? imageUrl;
  final String buttonLabel;
  final VoidCallback? onUploadPressed;

  @override
  Widget build(BuildContext context) {
    final isUploaded = imageUrl != null && imageUrl!.isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryIndigo.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: AppTheme.primaryIndigo, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge(
                  label: isUploaded ? 'UPLOADED ✓' : 'NOT UPLOADED',
                  color:
                      isUploaded ? AppTheme.paidGreen : AppTheme.pendingYellow,
                ),
              ],
            ),
            if (isUploaded) ...[
              const SizedBox(height: 10),
              NetworkImageThumbnail(
                imageUrl: imageUrl!,
                caption: title,
              ),
            ],
            const SizedBox(height: 12),
            ElevatedButton.icon(
              icon: Icon(
                isUploaded ? Icons.refresh_rounded : Icons.cloud_upload_outlined,
              ),
              label: Text(buttonLabel),
              onPressed: onUploadPressed,
            ),
          ],
        ),
      ),
    );
  }
}
