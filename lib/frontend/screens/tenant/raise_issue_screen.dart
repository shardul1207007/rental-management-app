import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../../backend/services/storage_service.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/utils/validators.dart';
import '../../../backend/models/models.dart';
import '../../widgets/loading_overlay.dart';

class RaiseIssueScreen extends StatefulWidget {
  const RaiseIssueScreen({super.key, required this.tenancy});

  final Tenancy tenancy;

  @override
  State<RaiseIssueScreen> createState() => _RaiseIssueScreenState();
}

class _RaiseIssueScreenState extends State<RaiseIssueScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _picker = ImagePicker();

  IssueCategory _category = IssueCategory.water;
  XFile? _photo;
  bool _isBusy = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitIssue() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isBusy = true);
    try {
      final storage = context.read<StorageService>();
      final firestore = context.read<FirestoreService>();
      String? photoUrl;
      if (_photo != null) {
        photoUrl = await storage.uploadXFile(
          file: _photo!,
          storagePath:
              'issues/${widget.tenancy.propertyId}/${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
      }

      await firestore.submitIssueComplaint(
            tenancy: widget.tenancy,
            category: _category,
            title: _titleCtrl.text.trim(),
            description: _descCtrl.text.trim(),
            photoUrl: photoUrl,
          );

      _titleCtrl.clear();
      _descCtrl.clear();
      if (mounted) {
        setState(() {
          _photo = null;
          _isBusy = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Issue submitted to owner!')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isBusy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return LoadingOverlay(
      isLoading: _isBusy,
      message: 'Submitting maintenance ticket...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Raise Issue / Complaint')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Form(
              key: _formKey,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<IssueCategory>(
                        value: _category,
                        decoration:
                            const InputDecoration(labelText: 'Issue Category'),
                        items: IssueCategory.values
                            .map((c) => DropdownMenuItem(
                                value: c, child: Text(c.label)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _category = v);
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _titleCtrl,
                        validator: (v) =>
                            AppValidators.validateRequired(v, 'Subject'),
                        decoration: const InputDecoration(
                          labelText: 'Issue Title',
                          hintText: 'e.g. Bathroom tap leaking',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _descCtrl,
                        maxLines: 3,
                        validator: (v) =>
                            AppValidators.validateRequired(v, 'Description'),
                        decoration: const InputDecoration(
                          labelText: 'Describe the Issue',
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: Text(
                          _photo == null
                              ? 'Attach Photo (Optional)'
                              : 'Photo Attached',
                        ),
                        onPressed: () async {
                          final picked = await _picker.pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 75,
                          );
                          if (picked != null) setState(() => _photo = picked);
                        },
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _isBusy ? null : _submitIssue,
                        child: const Text('Submit Ticket'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'My Submitted Tickets',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            StreamBuilder<List<IssueNotice>>(
              stream: firestore.watchTenantIssues(
                widget.tenancy.id,
                tenantUid: widget.tenancy.tenantUid,
              ),
              builder: (context, snapshot) {
                final tickets = (snapshot.data ?? const [])
                    .where((i) => i.type == IssueNoticeType.issue)
                    .toList();
                if (tickets.isEmpty) {
                  return const Text('No complaints raised yet.');
                }
                return Column(
                  children: [
                    for (final t in tickets)
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(
                            t.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${t.issueCategory?.label ?? ''} • ${AppDateUtils.formatDate(t.createdAt)}\n${t.description}',
                          ),
                          trailing: Chip(
                            label: Text(t.status.label),
                            visualDensity: VisualDensity.compact,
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
