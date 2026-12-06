import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/services/firestore_service.dart';
import '../../../backend/models/models.dart';
import '../../widgets/loading_overlay.dart';

class PropertySettingsScreen extends StatefulWidget {
  const PropertySettingsScreen({
    super.key,
    required this.owner,
    required this.property,
  });

  final User owner;
  final Property property;

  @override
  State<PropertySettingsScreen> createState() => _PropertySettingsScreenState();
}

class _PropertySettingsScreenState extends State<PropertySettingsScreen> {
  late bool _isPublicListed;
  late bool _showPhonePublicly;
  late TextEditingController _resRateCtrl;
  late TextEditingController _comRateCtrl;
  late TextEditingController _graceDaysCtrl;
  late TextEditingController _reminderDaysCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _isPublicListed = widget.property.isPublicListed;
    _showPhonePublicly = widget.property.showOwnerPhonePublicly;
    _resRateCtrl = TextEditingController(
      text: widget.property.residentialElectricityRate.toStringAsFixed(2),
    );
    _comRateCtrl = TextEditingController(
      text: widget.property.commercialElectricityRate.toStringAsFixed(2),
    );
    _graceDaysCtrl = TextEditingController(
      text: '${widget.property.defaultRentGraceDaysAfterDeposit}',
    );
    _reminderDaysCtrl = TextEditingController(
      text: '${widget.property.rentReminderDaysBeforeDue}',
    );
  }

  @override
  void dispose() {
    _resRateCtrl.dispose();
    _comRateCtrl.dispose();
    _graceDaysCtrl.dispose();
    _reminderDaysCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    final res = double.tryParse(_resRateCtrl.text.trim());
    final com = double.tryParse(_comRateCtrl.text.trim());
    final graceDays = int.tryParse(_graceDaysCtrl.text.trim());
    final reminderDays = int.tryParse(_reminderDaysCtrl.text.trim());
    if (res == null ||
        res <= 0 ||
        com == null ||
        com <= 0 ||
        graceDays == null ||
        graceDays < 0 ||
        graceDays > 30 ||
        reminderDays == null ||
        reminderDays < 0 ||
        reminderDays > 30) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter valid electricity rates and 0–30 day limits'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await context.read<FirestoreService>().updatePropertyPrivacyAndRates(
            property: widget.property,
            isPublicListed: _isPublicListed,
            showOwnerPhonePublicly: _showPhonePublicly,
            residentialRate: res,
            commercialRate: com,
            defaultRentGraceDaysAfterDeposit: graceDays,
            rentReminderDaysBeforeDue: reminderDays,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Property settings updated!')),
        );
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LoadingOverlay(
      isLoading: _isSaving,
      message: 'Updating property & listing privacy...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Listing Privacy & Rates')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Public Marketplace Listing'),
                    subtitle: const Text(
                      'When ON, vacant & notice-given rooms automatically sync to the Vacancy Finder.',
                    ),
                    value: _isPublicListed,
                    onChanged: (v) => setState(() => _isPublicListed = v),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('Show Owner Phone Publicly'),
                    subtitle: const Text(
                      'When OFF, prospective seekers submit in-app visit inquiries only.',
                    ),
                    value: _showPhonePublicly,
                    onChanged: _isPublicListed
                        ? (v) => setState(() => _showPhonePublicly = v)
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _resRateCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Residential Electricity Rate (₹ / unit)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _comRateCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Commercial Shop Electricity Rate (₹ / unit)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _graceDaysCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Rent Due Window After Deposit (Days)',
                helperText:
                    'Number of days a tenant gets to pay 1st month rent after paying security deposit (default: 5 days).',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reminderDaysCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Notify Tenants Before Due Date (Days)',
                helperText:
                    'Highlights and queues rent payment reminders X days before due date (default: 5 days).',
              ),
            ),
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: _isSaving ? null : _saveSettings,
              child: const Text('Save Settings'),
            ),
          ],
        ),
      ),
    );
  }
}
