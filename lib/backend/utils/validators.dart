class AppValidators {
  AppValidators._();

  static final RegExp _gstinRegex = RegExp(
    r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$',
  );

  /// Normalizes phone input into E.164 format.
  /// Defaults to +91 for 10-digit Indian numbers when no country code is typed.
  static String normalizePhone(String input, {String defaultCountryCode = '+91'}) {
    final cleaned = input.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (cleaned.isEmpty) return '';
    if (cleaned.startsWith('+')) return cleaned;
    if (cleaned.startsWith('0') && cleaned.length == 11) {
      return '$defaultCountryCode${cleaned.substring(1)}';
    }
    if (cleaned.length == 10) {
      return '$defaultCountryCode$cleaned';
    }
    return '+$cleaned';
  }

  static String? validatePhone(String? value) {
    final normalized = normalizePhone(value ?? '');
    if (normalized.isEmpty) return 'Mobile number is required';
    if (!RegExp(r'^\+[1-9]\d{9,14}$').hasMatch(normalized)) {
      return 'Enter a valid 10-digit mobile number or +country code';
    }
    return null;
  }

  static String? validateOtp(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.length != 6 || !RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      return 'Enter valid 6-digit OTP';
    }
    return null;
  }

  static String? validateRequired(String? value, [String field = 'This field']) {
    if (value == null || value.trim().isEmpty) {
      return '$field is required';
    }
    return null;
  }

  static String? validatePositiveNumber(
    String? value, {
    String field = 'Amount',
    bool allowZero = false,
  }) {
    if (value == null || value.trim().isEmpty) {
      return '$field is required';
    }
    final parsed = double.tryParse(value.trim());
    if (parsed == null) {
      return 'Enter a valid number';
    }
    if (!allowZero && parsed <= 0) {
      return '$field must be greater than 0';
    }
    if (allowZero && parsed < 0) {
      return '$field cannot be negative';
    }
    return null;
  }

  static String? validateGstin(String? value) {
    final trimmed = (value ?? '').trim().toUpperCase();
    if (trimmed.isEmpty) {
      return '15-character GSTIN is required for Commercial Shops';
    }
    if (trimmed.length != 15 || !_gstinRegex.hasMatch(trimmed)) {
      return 'Enter a valid 15-character GSTIN (e.g. 27ABCDE1234F1Z5)';
    }
    return null;
  }
}
