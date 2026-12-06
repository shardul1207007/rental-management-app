import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/models/models.dart';
import '../../widgets/loading_overlay.dart';

class BroadcastAlertScreen extends StatefulWidget {
  const BroadcastAlertScreen({super.key, required this.property});

  final Property property;

  @override
  State<BroadcastAlertScreen> createState() => _BroadcastAlertScreenState();
}

class _BroadcastAlertScreenState extends State<BroadcastAlertScreen> {
  final _titleCtrl = TextEditingController();
  final _msgCtrl = TextEditingController();
  bool _isSending = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendBroadcast() async {
    if (_titleCtrl.text.trim().isEmpty || _msgCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter both title and message.')),
      );
      return;
    }
    setState(() => _isSending = true);
    try {
      await context.read<FirestoreService>().sendBroadcastAlert(
            property: widget.property,
            title: _titleCtrl.text.trim(),
            message: _msgCtrl.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Broadcast alert pinned & push notification queued!'),
          ),
        );
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LoadingOverlay(
      isLoading: _isSending,
      message: 'Broadcasting to all active renters...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Broadcast Alert to All Renters')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Sends a push notification and pins an alert banner at the top of every active tenant dashboard.',
                style: TextStyle(color: AppTheme.textMuted),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Notice Title',
                  hintText: 'e.g. Water Supply Maintenance Tomorrow',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _msgCtrl,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Alert Message',
                  hintText:
                      'e.g. Overhead tank cleaning from 10 AM to 2 PM. Please store water.',
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                icon: const Icon(Icons.campaign_rounded),
                label: const Text('Send Broadcast Alert'),
                onPressed: _isSending ? null : _sendBroadcast,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
