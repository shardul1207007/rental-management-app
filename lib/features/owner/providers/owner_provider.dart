import 'package:flutter/foundation.dart';

import '../../../core/services/billing_service.dart';
import '../../../core/services/firestore_service.dart';
import '../../../models/models.dart';

class OwnerStateProvider extends ChangeNotifier {
  OwnerStateProvider({
    FirestoreService? firestoreService,
    BillingService? billingService,
  })  : _firestoreService = firestoreService ?? FirestoreService(),
        _billingService = billingService ?? BillingService();

  final FirestoreService _firestoreService;
  final BillingService _billingService;

  final Set<String> _syncedBillingKeys = {};

  Future<void> ensureCurrentMonthBilling({
    required Property property,
    required List<Room> rooms,
    required String billingMonth,
  }) async {
    final key = '${property.id}_$billingMonth';
    if (_syncedBillingKeys.contains(key) || rooms.isEmpty) return;
    _syncedBillingKeys.add(key);
    try {
      await _billingService.ensureCurrentMonthBillsForProperty(
        property: property,
        rooms: rooms,
      );
    } catch (e) {
      _syncedBillingKeys.remove(key);
      debugPrint('Billing auto-sync error: $e');
    }
  }

  FirestoreService get firestore => _firestoreService;
}
