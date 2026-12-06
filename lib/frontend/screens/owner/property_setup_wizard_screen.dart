import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/app_constants.dart';
import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/validators.dart';
import '../../../backend/models/models.dart';
import '../../widgets/loading_overlay.dart';

class PropertySetupWizardScreen extends StatefulWidget {
  const PropertySetupWizardScreen({
    super.key,
    required this.owner,
    this.isAdditionalProperty = false,
  });

  final User owner;
  final bool isAdditionalProperty;

  @override
  State<PropertySetupWizardScreen> createState() =>
      _PropertySetupWizardScreenState();
}

class _PropertySetupWizardScreenState extends State<PropertySetupWizardScreen> {
  final _step1FormKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _localityCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final _resRateCtrl = TextEditingController(
    text: AppConstants.defaultResidentialElectricityRate.toStringAsFixed(0),
  );
  final _comRateCtrl = TextEditingController(
    text: AppConstants.defaultCommercialElectricityRate.toStringAsFixed(0),
  );

  int _currentStep = 0;
  bool _isSaving = false;
  bool _isPublicListed = true;
  bool _showPhonePublicly = false;

  final Map<RoomCategory, int> _categoryCounts = {
    for (final cat in RoomCategory.values) cat: 0,
  };

  List<_EditableUnitDraft> _unitDrafts = [];

  @override
  void initState() {
    super.initState();
    _ownerNameCtrl.text = widget.owner.fullName ?? '';
    _categoryCounts[RoomCategory.oneBhk] = 2;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _cityCtrl.dispose();
    _localityCtrl.dispose();
    _addressCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _resRateCtrl.dispose();
    _comRateCtrl.dispose();
    for (final unit in _unitDrafts) {
      unit.dispose();
    }
    super.dispose();
  }

  void _rebuildUnitDrafts() {
    for (final u in _unitDrafts) {
      u.dispose();
    }
    final next = <_EditableUnitDraft>[];
    for (final cat in RoomCategory.values) {
      final count = _categoryCounts[cat] ?? 0;
      for (var i = 1; i <= count; i++) {
        final prefix = switch (cat) {
          RoomCategory.single => 'R',
          RoomCategory.oneRk => 'RK',
          RoomCategory.oneBhk => '1BHK-',
          RoomCategory.twoBhk => '2BHK-',
          RoomCategory.shop => 'Shop-',
        };
        final defaultRent = switch (cat) {
          RoomCategory.single => 4500.0,
          RoomCategory.oneRk => 6500.0,
          RoomCategory.oneBhk => 10000.0,
          RoomCategory.twoBhk => 15000.0,
          RoomCategory.shop => 18000.0,
        };
        next.add(
          _EditableUnitDraft(
            category: cat,
            roomNumber: '$prefix${cat == RoomCategory.single || cat == RoomCategory.oneRk ? (100 + i) : i}',
            monthlyRent: defaultRent,
            securityDeposit: defaultRent * 2,
          ),
        );
      }
    }
    setState(() => _unitDrafts = next);
  }

  Future<void> _submitSetup() async {
    if (_unitDrafts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please configure at least 1 unit.')),
      );
      return;
    }

    final drafts = <RoomSetupDraft>[];
    final seenNumbers = <String>{};

    for (final u in _unitDrafts) {
      final numLabel = u.numberCtrl.text.trim();
      final rent = double.tryParse(u.rentCtrl.text.trim());
      final deposit = double.tryParse(u.depositCtrl.text.trim());
      if (numLabel.isEmpty || rent == null || rent <= 0 || deposit == null || deposit < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Please enter valid room number, rent, and deposit for all ${u.category.value} units.',
            ),
          ),
        );
        return;
      }
      if (!seenNumbers.add(numLabel.toLowerCase())) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Duplicate room label: $numLabel')),
        );
        return;
      }

      double? area;
      double? rateSqFt;
      if (u.category == RoomCategory.shop) {
        area = double.tryParse(u.areaCtrl.text.trim());
        rateSqFt = double.tryParse(u.ratePerSqFtCtrl.text.trim());
        if (area == null || area <= 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Enter Carpet Area (sq. ft.) for $numLabel')),
          );
          return;
        }
      }

      drafts.add(
        RoomSetupDraft(
          roomNumber: numLabel,
          category: u.category,
          monthlyRent: rent,
          securityDeposit: deposit,
          carpetAreaSqFt: area,
          ratePerSqFt: rateSqFt,
          shopFrontage:
              u.category == RoomCategory.shop ? u.frontage : null,
        ),
      );
    }

    setState(() => _isSaving = true);
    try {
      final firestore = context.read<FirestoreService>();
      final selectedCategories = _categoryCounts.entries
          .where((e) => e.value > 0)
          .map((e) => e.key)
          .toList();

      await firestore.createPropertyWithRooms(
        ownerId: widget.owner.id,
        ownerName: _ownerNameCtrl.text.trim(),
        ownerPhone: widget.owner.phoneNumber,
        name: _nameCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        locality: _localityCtrl.text.trim(),
        fullAddress: _addressCtrl.text.trim(),
        latitude: double.tryParse(_latCtrl.text.trim()),
        longitude: double.tryParse(_lngCtrl.text.trim()),
        residentialElectricityRate: double.parse(_resRateCtrl.text.trim()),
        commercialElectricityRate: double.parse(_comRateCtrl.text.trim()),
        activeCategories: selectedCategories,
        rooms: drafts,
        isPublicListed: _isPublicListed,
        showOwnerPhonePublicly: _showPhonePublicly,
      );

      if (mounted && widget.isAdditionalProperty) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Setup failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LoadingOverlay(
      isLoading: _isSaving,
      message: 'Creating property & room inventory...',
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Property & Room Setup Wizard'),
        ),
        body: Stepper(
          type: StepperType.horizontal,
          currentStep: _currentStep,
          onStepContinue: () {
            if (_currentStep == 0) {
              if (!(_step1FormKey.currentState?.validate() ?? false)) return;
              setState(() => _currentStep = 1);
            } else if (_currentStep == 1) {
              final total = _categoryCounts.values.fold<int>(0, (a, b) => a + b);
              if (total <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Select at least 1 unit in any category.'),
                  ),
                );
                return;
              }
              _rebuildUnitDrafts();
              setState(() => _currentStep = 2);
            } else {
              _submitSetup();
            }
          },
          onStepCancel: () {
            if (_currentStep > 0) {
              setState(() => _currentStep--);
            }
          },
          controlsBuilder: (context, details) {
            return Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Row(
                children: [
                  if (_currentStep > 0)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: details.onStepCancel,
                        child: const Text('Back'),
                      ),
                    ),
                  if (_currentStep > 0) const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: details.onStepContinue,
                      child: Text(
                        _currentStep == 2 ? 'Launch Dashboard' : 'Next Step',
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
          steps: [
            Step(
              title: const Text('Property'),
              isActive: _currentStep >= 0,
              content: _buildStep1(),
            ),
            Step(
              title: const Text('Categories'),
              isActive: _currentStep >= 1,
              content: _buildStep2(),
            ),
            Step(
              title: const Text('Units'),
              isActive: _currentStep >= 2,
              content: _buildStep3(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep1() {
    return Form(
      key: _step1FormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Building Identity',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _ownerNameCtrl,
                    validator: (v) =>
                        AppValidators.validateRequired(v, 'Owner Name'),
                    decoration: const InputDecoration(
                      labelText: 'Owner / Business Name',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nameCtrl,
                    validator: (v) => AppValidators.validateRequired(
                      v,
                      'Property / Building Name',
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Property / Building Name',
                      hintText: 'e.g. Sai Residency & Plaza',
                      prefixIcon: Icon(Icons.apartment_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Location & Address',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _cityCtrl,
                          validator: (v) =>
                              AppValidators.validateRequired(v, 'City'),
                          decoration: const InputDecoration(labelText: 'City'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _localityCtrl,
                          validator: (v) => AppValidators.validateRequired(
                            v,
                            'Area / Locality',
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Area / Locality',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _addressCtrl,
                    maxLines: 2,
                    validator: (v) =>
                        AppValidators.validateRequired(v, 'Full Address'),
                    decoration: const InputDecoration(
                      labelText: 'Full Street Address',
                      prefixIcon: Icon(Icons.location_on_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _latCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Map Pin Lat (Optional)',
                            hintText: '18.5204',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _lngCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Map Pin Lng (Optional)',
                            hintText: '73.8567',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Electricity Unit Rates (₹ / kWh)',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _resRateCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          validator: (v) =>
                              AppValidators.validatePositiveNumber(
                            v,
                            field: 'Residential Rate',
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Residential (₹/unit)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _comRateCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          validator: (v) =>
                              AppValidators.validatePositiveNumber(
                            v,
                            field: 'Commercial Shop Rate',
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Shop / Commercial (₹/unit)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'List vacant rooms on Public Discovery',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    value: _isPublicListed,
                    onChanged: (val) => setState(() => _isPublicListed = val),
                  ),
                  if (_isPublicListed)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Show Owner Phone publicly',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'When off, prospective tenants submit in-app visit inquiries only',
                      ),
                      value: _showPhonePublicly,
                      onChanged: (val) =>
                          setState(() => _showPhonePublicly = val),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Select unit categories and how many units exist in your building:',
          style: TextStyle(
            color: AppTheme.textMuted,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        for (final cat in RoomCategory.values) ...[
          Builder(
            builder: (context) {
              final count = _categoryCounts[cat] ?? 0;
              final active = count > 0;
              final accent = cat.isCommercial
                  ? AppTheme.secondaryTeal
                  : AppTheme.primaryIndigo;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: active ? accent : AppTheme.borderLight,
                    width: active ? 1.6 : 1,
                  ),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          cat.isCommercial
                              ? Icons.storefront_rounded
                              : Icons.bed_rounded,
                          color: accent,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cat.value,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              cat.isCommercial
                                  ? 'Commercial shop with sq. ft. & frontage'
                                  : 'Residential rental unit',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                        color: active ? accent : AppTheme.textMuted,
                        onPressed: count > 0
                            ? () => setState(() {
                                  _categoryCounts[cat] = count - 1;
                                })
                            : null,
                      ),
                      Container(
                        width: 34,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        decoration: BoxDecoration(
                          color: active
                              ? accent.withValues(alpha: 0.12)
                              : AppTheme.creamSubtle,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$count',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: active ? accent : AppTheme.textMuted,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_rounded),
                        color: accent,
                        onPressed: () => setState(() {
                          _categoryCounts[cat] = count + 1;
                        }),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildStep3() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Customize room numbers, monthly rent, and security deposit (${_unitDrafts.length} units):',
          style: const TextStyle(color: AppTheme.textMuted),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < _unitDrafts.length; i++) ...[
          _UnitDraftCard(
            draft: _unitDrafts[i],
            index: i,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _EditableUnitDraft {
  _EditableUnitDraft({
    required this.category,
    required String roomNumber,
    required double monthlyRent,
    required double securityDeposit,
  })  : numberCtrl = TextEditingController(text: roomNumber),
        rentCtrl = TextEditingController(text: monthlyRent.toStringAsFixed(0)),
        depositCtrl =
            TextEditingController(text: securityDeposit.toStringAsFixed(0)),
        areaCtrl = TextEditingController(text: '300'),
        ratePerSqFtCtrl = TextEditingController(text: '60');

  final RoomCategory category;
  final TextEditingController numberCtrl;
  final TextEditingController rentCtrl;
  final TextEditingController depositCtrl;
  final TextEditingController areaCtrl;
  final TextEditingController ratePerSqFtCtrl;
  bool autoCalculateFromSqFt = false;
  ShopFrontage frontage = ShopFrontage.mainRoadFacing;

  void recalculateShopRent() {
    if (!autoCalculateFromSqFt) return;
    final area = double.tryParse(areaCtrl.text.trim()) ?? 0;
    final rate = double.tryParse(ratePerSqFtCtrl.text.trim()) ?? 0;
    if (area > 0 && rate > 0) {
      rentCtrl.text = (area * rate).toStringAsFixed(0);
    }
  }

  void dispose() {
    numberCtrl.dispose();
    rentCtrl.dispose();
    depositCtrl.dispose();
    areaCtrl.dispose();
    ratePerSqFtCtrl.dispose();
  }
}

class _UnitDraftCard extends StatelessWidget {
  const _UnitDraftCard({
    required this.draft,
    required this.index,
    required this.onChanged,
  });

  final _EditableUnitDraft draft;
  final int index;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final isShop = draft.category == RoomCategory.shop;
    final currentRent = double.tryParse(draft.rentCtrl.text) ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: (isShop
                            ? AppTheme.secondaryTeal
                            : AppTheme.primaryIndigo)
                        .withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    draft.category.value,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isShop
                          ? AppTheme.secondaryTeal
                          : AppTheme.primaryIndigo,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Unit #${index + 1}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  '${CurrencyFormatter.format(currentRent)}/mo',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: isShop
                        ? AppTheme.secondaryTeal
                        : AppTheme.primaryIndigo,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: draft.numberCtrl,
              decoration: const InputDecoration(
                labelText: 'Room / Shop Number or Label',
                hintText: 'e.g. 101 or Shop-1',
              ),
              onChanged: (_) => onChanged(),
            ),
            const SizedBox(height: 10),
            if (isShop) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: draft.areaCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Carpet Area (sq. ft.)',
                      ),
                      onChanged: (_) {
                        draft.recalculateShopRent();
                        onChanged();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: draft.ratePerSqFtCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Rate / sq. ft. (₹)',
                      ),
                      onChanged: (_) {
                        draft.recalculateShopRent();
                        onChanged();
                      },
                    ),
                  ),
                ],
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Auto-calculate Rent (Area × Rate)'),
                value: draft.autoCalculateFromSqFt,
                onChanged: (v) {
                  draft.autoCalculateFromSqFt = v ?? false;
                  draft.recalculateShopRent();
                  onChanged();
                },
              ),
              DropdownButtonFormField<ShopFrontage>(
                value: draft.frontage,
                decoration: const InputDecoration(labelText: 'Frontage Type'),
                items: ShopFrontage.values
                    .map(
                      (f) => DropdownMenuItem(value: f, child: Text(f.label)),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    draft.frontage = val;
                    onChanged();
                  }
                },
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: draft.rentCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Monthly Rent (₹)',
                    ),
                    onChanged: (_) => onChanged(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: draft.depositCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Security Deposit (₹)',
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
