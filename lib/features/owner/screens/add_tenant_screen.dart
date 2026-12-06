import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/validators.dart';
import '../../../models/models.dart';
import '../../../widgets/loading_overlay.dart';

class AddTenantScreen extends StatefulWidget {
  const AddTenantScreen({
    super.key,
    required this.property,
    required this.room,
    this.fromInquiry,
  });

  final Property property;
  final Room room;
  final Inquiry? fromInquiry;

  @override
  State<AddTenantScreen> createState() => _AddTenantScreenState();
}

class _AddTenantScreenState extends State<AddTenantScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _nativeAddressCtrl = TextEditingController();
  final _emergencyNameCtrl = TextEditingController();
  final _emergencyPhoneCtrl = TextEditingController();
  final _rentCtrl = TextEditingController();
  final _depositCtrl = TextEditingController();
  final _dueDayCtrl = TextEditingController(
    text: '${AppConstants.defaultRentDueDay}',
  );
  final _openingMeterCtrl = TextEditingController();
  final _businessNameCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  DateTime _startDate = DateTime.now();
  late DateTime _expiryDate = AppDateUtils.defaultElevenMonthExpiry(_startDate);

  XFile? _idProofFile;
  XFile? _agreementFile;
  XFile? _shopActFile;
  final List<XFile> _moveInPhotos = [];

  bool _preApproveInsteadOfOtp = false;
  bool _isDepositAlreadyPaid = false;
  String? _otpVerificationId;
  String? _verifiedTenantUid;
  String? _otpErrorMessage;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _rentCtrl.text = widget.room.monthlyRent.toStringAsFixed(0);
    _depositCtrl.text = widget.room.securityDeposit.toStringAsFixed(0);
    _openingMeterCtrl.text = widget.room.lastMeterReading.toStringAsFixed(0);

    final inq = widget.fromInquiry;
    if (inq != null) {
      _nameCtrl.text = inq.seekerName;
      _phoneCtrl.text = inq.seekerPhone;
      if (inq.shopName != null) _businessNameCtrl.text = inq.shopName!;
      if (inq.gstNumber != null) _gstinCtrl.text = inq.gstNumber!;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _nativeAddressCtrl.dispose();
    _emergencyNameCtrl.dispose();
    _emergencyPhoneCtrl.dispose();
    _rentCtrl.dispose();
    _depositCtrl.dispose();
    _dueDayCtrl.dispose();
    _openingMeterCtrl.dispose();
    _businessNameCtrl.dispose();
    _gstinCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendTenantOtp() async {
    final phoneErr = AppValidators.validatePhone(_phoneCtrl.text);
    if (phoneErr != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(phoneErr)));
      return;
    }

    setState(() {
      _isBusy = true;
      _otpErrorMessage = null;
    });
    try {
      await context.read<AuthService>().requestTenantOnboardingOtp(
            tenantPhoneInput: _phoneCtrl.text.trim(),
            callbacks: OtpRequestCallbacks(
              onCodeSent: (verificationId, _) {
                if (!mounted) return;
                setState(() {
                  _otpVerificationId = verificationId;
                  _otpErrorMessage = null;
                  _isBusy = false;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('OTP sent to tenant mobile.')),
                );
              },
              onAutoVerified: (cred) {
                if (!mounted) return;
                setState(() {
                  _verifiedTenantUid = cred.user?.uid;
                  _otpErrorMessage = null;
                  _isBusy = false;
                });
              },
              onError: (msg) {
                if (!mounted) return;
                setState(() {
                  _otpErrorMessage = msg;
                  _isBusy = false;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(msg)),
                );
              },
            ),
          );
    } catch (e) {
      if (mounted) {
        setState(() {
          _otpErrorMessage = e.toString();
          _isBusy = false;
        });
      }
    }
  }

  Future<void> _verifyTenantOtp() async {
    if (_otpVerificationId == null) return;
    final otpErr = AppValidators.validateOtp(_otpCtrl.text);
    if (otpErr != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(otpErr)));
      return;
    }

    setState(() => _isBusy = true);
    try {
      final uid = await context.read<AuthService>().verifyTenantOnboardingOtp(
            verificationId: _otpVerificationId!,
            smsCode: _otpCtrl.text.trim(),
          );
      if (mounted) {
        setState(() {
          _verifiedTenantUid = uid;
          _isBusy = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tenant mobile verified & bound!')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isBusy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('OTP verification failed: $e')),
        );
      }
    }
  }

  Future<void> _pickSingleDoc(ValueChanged<XFile> onPicked) async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (picked != null) {
      setState(() => onPicked(picked));
    }
  }

  Future<void> _pickMoveInPhotos() async {
    final picked = await _picker.pickMultiImage(imageQuality: 78);
    if (picked.isNotEmpty) {
      setState(() {
        _moveInPhotos.addAll(picked);
        if (_moveInPhotos.length > AppConstants.maxMoveInPhotos) {
          _moveInPhotos.removeRange(
            AppConstants.maxMoveInPhotos,
            _moveInPhotos.length,
          );
        }
      });
    }
  }

  Future<void> _captureMoveInPhoto() async {
    if (_moveInPhotos.length >= AppConstants.maxMoveInPhotos) return;
    final photo = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 78,
    );
    if (photo != null) {
      setState(() => _moveInPhotos.add(photo));
    }
  }

  Future<void> _submitOnboarding() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (!_preApproveInsteadOfOtp && _verifiedTenantUid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Verify tenant OTP or toggle "Pre-Approve Phone Number" to continue.',
          ),
        ),
      );
      return;
    }

    if (_moveInPhotos.length < AppConstants.minMoveInPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please upload 4–5 move-in condition & meter photos.',
          ),
        ),
      );
      return;
    }

    setState(() => _isBusy = true);
    try {
      final storage = context.read<StorageService>();
      final firestore = context.read<FirestoreService>();
      final basePath =
          'tenancies/${widget.property.id}/${widget.room.id}_${DateTime.now().millisecondsSinceEpoch}';

      String? idUrl;
      if (_idProofFile != null) {
        idUrl = await storage.uploadXFile(
          file: _idProofFile!,
          storagePath: '$basePath/id_proof.jpg',
        );
      }

      String? agreementUrl;
      if (_agreementFile != null) {
        agreementUrl = await storage.uploadXFile(
          file: _agreementFile!,
          storagePath: '$basePath/agreement.jpg',
        );
      }

      String? shopActUrl;
      if (_shopActFile != null) {
        shopActUrl = await storage.uploadXFile(
          file: _shopActFile!,
          storagePath: '$basePath/shop_act.jpg',
        );
      }

      final moveInUrls = await storage.uploadMultipleXFiles(
        files: _moveInPhotos,
        directoryPath: '$basePath/move_in_photos',
      );

      await firestore.onboardTenant(
        property: widget.property,
        room: widget.room,
        tenantName: _nameCtrl.text.trim(),
        tenantPhone: _phoneCtrl.text.trim(),
        verifiedTenantUid: _verifiedTenantUid,
        isPreApproved: _preApproveInsteadOfOtp,
        nativeAddress: _nativeAddressCtrl.text.trim(),
        emergencyContactName: _emergencyNameCtrl.text.trim(),
        emergencyContactPhone: _emergencyPhoneCtrl.text.trim(),
        agreementStartDate: _startDate,
        agreementExpiryDate: _expiryDate,
        rentDueDay: int.tryParse(_dueDayCtrl.text.trim())?.clamp(1, 28) ?? 5,
        agreedMonthlyRent: double.parse(_rentCtrl.text.trim()),
        agreedSecurityDeposit: double.parse(_depositCtrl.text.trim()),
        openingMeterReading:
            double.tryParse(_openingMeterCtrl.text.trim()) ?? 0,
        idProofUrl: idUrl,
        agreementDocUrl: agreementUrl,
        moveInPhotoUrls: moveInUrls,
        businessName:
            widget.room.isShop ? _businessNameCtrl.text.trim() : null,
        gstNumber: widget.room.isShop ? _gstinCtrl.text.trim() : null,
        shopActLicenseUrl: shopActUrl,
        sourceInquiryId: widget.fromInquiry?.id,
        isDepositAlreadyPaid: _isDepositAlreadyPaid,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Tenant onboarded to ${widget.room.roomNumber}!',
            ),
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Onboarding failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isShop = widget.room.isShop;

    return LoadingOverlay(
      isLoading: _isBusy,
      message: 'Processing tenant onboarding...',
      child: Scaffold(
        appBar: AppBar(
          title: Text('Onboard Tenant — ${widget.room.roomNumber}'),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                controller: _nameCtrl,
                validator: (v) =>
                    AppValidators.validateRequired(v, 'Tenant Full Name'),
                decoration: const InputDecoration(labelText: 'Tenant Full Name'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                validator: AppValidators.validatePhone,
                decoration: const InputDecoration(
                  labelText: 'Tenant Mobile Number',
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Pre-Approve Phone Number'),
                        subtitle: const Text(
                          'No SMS needed now — auto-binds when tenant signs in on their phone',
                        ),
                        value: _preApproveInsteadOfOtp,
                        onChanged: (v) => setState(() {
                          _preApproveInsteadOfOtp = v;
                          if (v) _otpErrorMessage = null;
                        }),
                      ),
                      if (!_preApproveInsteadOfOtp) ...[
                        const Divider(),
                        if (_verifiedTenantUid != null)
                          const ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.verified, color: Colors.green),
                            title: Text('Tenant Mobile OTP Verified'),
                          )
                        else ...[
                          if (_otpErrorMessage != null) ...[
                            Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.warningBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTheme.warningBorder,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _otpErrorMessage!,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.warningInk,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  FilledButton.tonalIcon(
                                    icon: const Icon(Icons.verified_outlined),
                                    label: const Text(
                                      'Use Pre-Approve Phone Instead',
                                    ),
                                    onPressed: () => setState(() {
                                      _preApproveInsteadOfOtp = true;
                                      _otpErrorMessage = null;
                                    }),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _sendTenantOtp,
                                  child: Text(
                                    _otpVerificationId == null
                                        ? 'Send 6-Digit OTP'
                                        : 'Resend OTP',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_otpVerificationId != null) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _otpCtrl,
                                    keyboardType: TextInputType.number,
                                    maxLength: 6,
                                    decoration: const InputDecoration(
                                      labelText: 'Enter Tenant OTP',
                                      counterText: '',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                FilledButton(
                                  onPressed: _verifyTenantOtp,
                                  child: const Text('Verify'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (isShop) ...[
                TextFormField(
                  controller: _businessNameCtrl,
                  validator: (v) =>
                      AppValidators.validateRequired(v, 'Business / Shop Name'),
                  decoration: const InputDecoration(
                    labelText: 'Business / Shop Name *',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _gstinCtrl,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 15,
                  validator: AppValidators.validateGstin,
                  decoration: const InputDecoration(
                    labelText: '15-Character GSTIN *',
                    hintText: '27ABCDE1234F1Z5',
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _nativeAddressCtrl,
                maxLines: 2,
                validator: (v) =>
                    AppValidators.validateRequired(v, 'Native / Permanent Address'),
                decoration: const InputDecoration(
                  labelText: 'Native / Permanent Address',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _emergencyNameCtrl,
                      validator: (v) => AppValidators.validateRequired(
                        v,
                        'Emergency Contact Name',
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Emergency Contact Name',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _emergencyPhoneCtrl,
                      keyboardType: TextInputType.phone,
                      validator: AppValidators.validatePhone,
                      decoration: const InputDecoration(
                        labelText: 'Emergency Phone',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _isDepositAlreadyPaid
                      ? AppTheme.successBg
                      : AppTheme.creamSubtle.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _isDepositAlreadyPaid
                        ? AppTheme.successBorder
                        : AppTheme.borderLight,
                  ),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Tenant Paid Security Deposit at Starting?',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    _isDepositAlreadyPaid
                        ? 'Marked as PAID ✓ — Owner records & tenant dashboard will show Deposit Paid'
                        : 'OFF — Tenant app will show Deposit payment first, then Rent + Light Bill after 1 month',
                    style: TextStyle(
                      fontSize: 12,
                      color: _isDepositAlreadyPaid
                          ? AppTheme.successInk
                          : AppTheme.textMuted,
                    ),
                  ),
                  value: _isDepositAlreadyPaid,
                  onChanged: (v) => setState(() => _isDepositAlreadyPaid = v),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _rentCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) =>
                          AppValidators.validatePositiveNumber(v, field: 'Rent'),
                      decoration: const InputDecoration(
                        labelText: 'Locked Monthly Rent (₹)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _depositCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) => AppValidators.validatePositiveNumber(
                        v,
                        field: 'Deposit',
                        allowZero: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Security Deposit (₹)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _isDepositAlreadyPaid
                      ? AppTheme.successBg
                      : AppTheme.creamSubtle.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _isDepositAlreadyPaid
                        ? AppTheme.successBorder
                        : AppTheme.borderLight,
                  ),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Tenant Paid Security Deposit at Starting?',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    _isDepositAlreadyPaid
                        ? 'Marked as PAID ✓ — Owner records & tenant dashboard will show Deposit Paid'
                        : 'OFF — Tenant app will show Deposit payment first, then Rent + Light Bill after 1 month',
                    style: TextStyle(
                      fontSize: 12,
                      color: _isDepositAlreadyPaid
                          ? AppTheme.successInk
                          : AppTheme.textMuted,
                    ),
                  ),
                  value: _isDepositAlreadyPaid,
                  onChanged: (v) => setState(() => _isDepositAlreadyPaid = v),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _dueDayCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Rent Due Day (1–28)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _openingMeterCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Opening Meter Reading',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _isDepositAlreadyPaid
                      ? AppTheme.successBg
                      : AppTheme.creamSubtle.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _isDepositAlreadyPaid
                        ? AppTheme.successBorder
                        : AppTheme.borderLight,
                  ),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Tenant Paid Security Deposit at Starting?',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    _isDepositAlreadyPaid
                        ? 'Marked as PAID ✓ — Owner records & tenant dashboard will show Deposit Paid'
                        : 'OFF — Tenant app will show Deposit payment first, then Rent + Light Bill after 1 month',
                    style: TextStyle(
                      fontSize: 12,
                      color: _isDepositAlreadyPaid
                          ? AppTheme.successInk
                          : AppTheme.textMuted,
                    ),
                  ),
                  value: _isDepositAlreadyPaid,
                  onChanged: (v) => setState(() => _isDepositAlreadyPaid = v),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.date_range),
                      label: Text('Start: ${AppDateUtils.formatDate(_startDate)}'),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _startDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() {
                            _startDate = picked;
                            _expiryDate =
                                AppDateUtils.defaultElevenMonthExpiry(picked);
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.event_available),
                      label: Text('Expiry: ${AppDateUtils.formatDate(_expiryDate)}'),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _expiryDate,
                          firstDate: _startDate,
                          lastDate: DateTime(2040),
                        );
                        if (picked != null) {
                          setState(() => _expiryDate = picked);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'KYC & Documents',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: Icon(
                      _idProofFile == null ? Icons.upload_file : Icons.check,
                    ),
                    label: Text(
                      _idProofFile == null
                          ? 'Upload ID (Aadhaar)'
                          : 'ID Selected',
                    ),
                    onPressed: () =>
                        _pickSingleDoc((f) => _idProofFile = f),
                  ),
                  OutlinedButton.icon(
                    icon: Icon(
                      _agreementFile == null ? Icons.description : Icons.check,
                    ),
                    label: Text(
                      _agreementFile == null
                          ? 'Upload Agreement'
                          : 'Agreement Selected',
                    ),
                    onPressed: () =>
                        _pickSingleDoc((f) => _agreementFile = f),
                  ),
                  if (isShop)
                    OutlinedButton.icon(
                      icon: Icon(
                        _shopActFile == null ? Icons.store : Icons.check,
                      ),
                      label: Text(
                        _shopActFile == null
                            ? 'Shop Act / Gumasta (Opt.)'
                            : 'Shop Act Selected',
                      ),
                      onPressed: () =>
                          _pickSingleDoc((f) => _shopActFile = f),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Move-In Condition & Opening Meter Photos (${_moveInPhotos.length}/${AppConstants.maxMoveInPhotos})',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Capture Photo'),
                      onPressed: _moveInPhotos.length >= AppConstants.maxMoveInPhotos
                          ? null
                          : _captureMoveInPhoto,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Pick 4–5 Gallery'),
                      onPressed: _pickMoveInPhotos,
                    ),
                  ),
                ],
              ),
              if (_moveInPhotos.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 86,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _moveInPhotos.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) => Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(_moveInPhotos[idx].path),
                            width: 86,
                            height: 86,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: InkWell(
                            onTap: () =>
                                setState(() => _moveInPhotos.removeAt(idx)),
                            child: const CircleAvatar(
                              radius: 11,
                              backgroundColor: Colors.black54,
                              child: Icon(
                                Icons.close,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              ElevatedButton(
                onPressed: _isBusy ? null : _submitOnboarding,
                child: const Text('Complete Tenant Onboarding'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
