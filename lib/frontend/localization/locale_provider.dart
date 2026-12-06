import 'package:flutter/material.dart';
import '../../backend/constants/app_constants.dart';

class LocaleProvider extends ChangeNotifier {
  Locale _locale = const Locale(AppConstants.langEnglish);

  Locale get locale => _locale;

  void setLocale(String languageCode) {
    if (![
      AppConstants.langEnglish,
      AppConstants.langMarathi,
      AppConstants.langHindi,
    ].contains(languageCode)) {
      return;
    }
    _locale = Locale(languageCode);
    notifyListeners();
  }

  String get currentDisplayName {
    switch (_locale.languageCode) {
      case AppConstants.langMarathi:
        return 'मराठी';
      case AppConstants.langHindi:
        return 'हिन्दी';
      default:
        return 'English';
    }
  }
}
