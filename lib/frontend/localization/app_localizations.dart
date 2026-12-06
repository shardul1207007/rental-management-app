import 'package:flutter/material.dart';
import '../../backend/constants/app_constants.dart';

class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale(AppConstants.langEnglish));
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<Locale> supportedLocales = [
    Locale(AppConstants.langEnglish),
    Locale(AppConstants.langMarathi),
    Locale(AppConstants.langHindi),
  ];

  String get languageCode =>
      _localizedValues.containsKey(locale.languageCode)
          ? locale.languageCode
          : AppConstants.langEnglish;

  String tr(String key) {
    return _localizedValues[languageCode]?[key] ??
        _localizedValues[AppConstants.langEnglish]?[key] ??
        key;
  }

  // Convenience getters for frequently accessed labels
  String get appTitle => tr('app_title');
  String get loginTitle => tr('login_title');
  String get loginSubtitle => tr('login_subtitle');
  String get enterPhone => tr('enter_phone');
  String get sendOtp => tr('send_otp');
  String get verifyOtp => tr('verify_otp');
  String get selectRoleTitle => tr('select_role_title');
  String get ownerRoleTitle => tr('owner_role_title');
  String get ownerRoleDesc => tr('owner_role_desc');
  String get tenantRoleTitle => tr('tenant_role_title');
  String get tenantRoleDesc => tr('tenant_role_desc');
  String get ownerDashboard => tr('owner_dashboard');
  String get totalCollected => tr('total_collected');
  String get totalPending => tr('total_pending');
  String get occupiedUnits => tr('occupied_units');
  String get vacantUnits => tr('vacant_units');
  String get vacant => tr('vacant');
  String get paid => tr('paid');
  String get pendingApproval => tr('pending_approval');
  String get overdue => tr('overdue');
  String get noticeGiven => tr('notice_given');
  String get due => tr('due');
  String get broadcastAlert => tr('broadcast_alert');
  String get houseRules => tr('house_rules');
  String get publicFinder => tr('public_finder');
  String get iAgreeUnderstand => tr('i_agree_understand');
  String get iHavePaid => tr('i_have_paid');
  String get requestPartialPayment => tr('request_partial_payment');
  String get submitVacateNotice => tr('submit_vacate_notice');
  String get raiseIssue => tr('raise_issue');
  String get myDocuments => tr('my_documents');
  String get requestVisit => tr('request_visit');
  String get vacateRoom => tr('vacate_room');
  String get addTenant => tr('add_tenant');
  String get save => tr('save');
  String get cancel => tr('cancel');
  String get logout => tr('logout');

  static const Map<String, Map<String, String>> _localizedValues = {
    'en': {
      'app_title': 'RentFlow',
      'login_title': 'Sign in with Mobile Number',
      'login_subtitle': 'Secure OTP login for Owners, Tenants & Seekers',
      'enter_phone': 'Mobile Number (10 digits or +country code)',
      'send_otp': 'Send 6-Digit OTP',
      'verify_otp': 'Verify & Continue',
      'enter_otp': 'Enter 6-Digit OTP',
      'resend_otp': 'Resend OTP',
      'select_role_title': 'Choose Your Account Role',
      'owner_role_title': 'Property / Building Owner',
      'owner_role_desc': 'Manage rooms, shops, billing, tenants & reports',
      'tenant_role_title': 'Tenant / Room Seeker',
      'tenant_role_desc': 'Pay monthly rent, view bills or browse vacant rooms',
      'owner_dashboard': 'Owner Dashboard',
      'total_collected': 'Collected This Month',
      'total_pending': 'Pending / Overdue',
      'occupied_units': 'Occupied Units',
      'vacant_units': 'Vacant Units',
      'vacant': 'Vacant',
      'paid': 'Paid',
      'pending_approval': 'Pending Approval',
      'overdue': 'Overdue',
      'notice_given': 'Notice Given',
      'due': 'Bill Due',
      'broadcast_alert': 'Broadcast Alert',
      'house_rules': 'House Rules & Regulations',
      'public_finder': 'Vacancy Finder',
      'i_agree_understand': 'I Agree & Understand',
      'i_have_paid': 'I Have Paid',
      'request_partial_payment': 'Request Advance Partial Payment',
      'submit_vacate_notice': 'Give 1-Month Vacate Notice',
      'raise_issue': 'Raise Issue / Complaint',
      'my_documents': 'My Documents & History',
      'request_visit': 'Request Visit / Express Interest',
      'vacate_room': 'Vacate Room & Settle',
      'add_tenant': '+ Add Tenant',
      'save': 'Save',
      'cancel': 'Cancel',
      'logout': 'Sign Out',
      'language': 'Language',
      'all': 'All',
      'tenant_dashboard': 'My Rental Home',
      'current_month_bill': 'Current Month Bill',
      'base_rent': 'Base Rent',
      'light_bill': 'Light Bill',
      'total_payable': 'Total Payable',
      'due_date': 'Due Date',
      'inquiries_inbox': 'Inquiries Inbox',
      'reports_archive': 'Reports & Archives',
      'issues_complaints': 'Issues & Maintenance',
      'partial_requests': 'Partial Requests',
      'property_settings': 'Listing & Settings',
      'meter_reading': 'Enter Meter Reading',
      'verify_payment': 'Verify Payment',
    },
    'mr': {
      'app_title': 'रेंटफ्लो (RentFlow)',
      'login_title': 'मोबाईल नंबरद्वारे लॉगिन करा',
      'login_subtitle': 'मालक, भाडेकरू आणि रूम शोधणाऱ्यांसाठी सुरक्षित OTP लॉगिन',
      'enter_phone': 'मोबाईल नंबर (१० अंक किंवा +देश कोड)',
      'send_otp': '६-अंकी OTP पाठवा',
      'verify_otp': 'पडताळणी करा व पुढे जा',
      'enter_otp': '६-अंकी OTP टाका',
      'resend_otp': 'OTP पुन्हा पाठवा',
      'select_role_title': 'तुमची भूमिका निवडा',
      'owner_role_title': 'मालमत्ता / इमारत मालक',
      'owner_role_desc': 'रूम, दुकाने, बिलिंग, भाडेकरू व अहवाल व्यवस्थापित करा',
      'tenant_role_title': 'भाडेकरू / रूम शोधणारे',
      'tenant_role_desc': 'भाडे भरा, बिले पहा किंवा रिकाम्या रूम शोधा',
      'owner_dashboard': 'मालक डॅशबोर्ड',
      'total_collected': 'या महिन्यात जमा',
      'total_pending': 'बाकी / थकीत',
      'occupied_units': 'भरलेले युनिट्स',
      'vacant_units': 'रिकामे युनिट्स',
      'vacant': 'रिकामे',
      'paid': 'भरलेले',
      'pending_approval': 'मंजुरी प्रलंबित',
      'overdue': 'थकीत',
      'notice_given': 'नोटीस दिली आहे',
      'due': 'बिल देय',
      'broadcast_alert': 'सर्व भाडेकरूंना सूचना पाठवा',
      'house_rules': 'घराचे नियम व अटी',
      'public_finder': 'रिकाम्या रूम व दुकाने शोधा',
      'i_agree_understand': 'मला मान्य व समजले आहे',
      'i_have_paid': 'मी पैसे भरले आहेत',
      'request_partial_payment': 'आगाऊ आंशिक पेमेंट विनंती',
      'submit_vacate_notice': '१ महिन्याची रूम सोडण्याची नोटीस द्या',
      'raise_issue': 'तक्रार / समस्या नोंदवा',
      'my_documents': 'माझी कागदपत्रे व इतिहास',
      'request_visit': 'भेटीची विनंती / स्वारस्य नोंदवा',
      'vacate_room': 'रूम रिकामी करा व हिशोब पूर्ण करा',
      'add_tenant': '+ नवीन भाडेकरू जोडा',
      'save': 'जतन करा',
      'cancel': 'रद्द करा',
      'logout': 'लॉग आऊट',
      'language': 'भाषा',
      'all': 'सर्व',
      'tenant_dashboard': 'माझे भाड्याचे घर',
      'current_month_bill': 'चालू महिन्याचे बिल',
      'base_rent': 'मूळ भाडे',
      'light_bill': 'वीज बिल',
      'total_payable': 'एकूण देय रक्कम',
      'due_date': 'अंतिम तारीख',
      'inquiries_inbox': 'चौकशी इनबॉक्स',
      'reports_archive': 'अहवाल व जुना रेकॉर्ड',
      'issues_complaints': 'तक्रारी व दुरुस्ती',
      'partial_requests': 'आंशिक पेमेंट विनंत्या',
      'property_settings': 'लिस्टिंग व सेटिंग्ज',
      'meter_reading': 'मीटर रीडिंग नोंदवा',
      'verify_payment': 'पेमेंट तपासा',
    },
    'hi': {
      'app_title': 'रेंटफ्लो (RentFlow)',
      'login_title': 'मोबाइल नंबर से साइन इन करें',
      'login_subtitle': 'मकान मालिक, किरायेदार और रूम खोजने वालों के लिए सुरक्षित OTP लॉगिन',
      'enter_phone': 'मोबाइल नंबर (10 अंक या +देश कोड)',
      'send_otp': '6-अंकीय OTP भेजें',
      'verify_otp': 'सत्यापित करें और आगे बढ़ें',
      'enter_otp': '6-अंकीय OTP दर्ज करें',
      'resend_otp': 'OTP पुनः भेजें',
      'select_role_title': 'अपनी भूमिका चुनें',
      'owner_role_title': 'प्रॉपर्टी / बिल्डिंग मालिक',
      'owner_role_desc': 'रूम, दुकान, बिलिंग, किरायेदार और रिपोर्ट प्रबंधित करें',
      'tenant_role_title': 'किरायेदार / रूम खोजकर्ता',
      'tenant_role_desc': 'किराया भरें, बिल देखें या खाली रूम खोजें',
      'owner_dashboard': 'मालिक डैशबोर्ड',
      'total_collected': 'इस महीने की वसूली',
      'total_pending': 'बकाया / अतिदेय',
      'occupied_units': 'भरे हुए यूनिट',
      'vacant_units': 'खाली यूनिट',
      'vacant': 'खाली',
      'paid': 'भुगतान पूर्ण',
      'pending_approval': 'स्वीकृति लंबित',
      'overdue': 'अतिदेय',
      'notice_given': 'नोटिस दिया गया',
      'due': 'बिल देय',
      'broadcast_alert': 'सभी किरायेदारों को सूचना भेजें',
      'house_rules': 'मकान के नियम और शर्तें',
      'public_finder': 'खाली रूम और दुकान खोजें',
      'i_agree_understand': 'मैं सहमत हूँ और समझता हूँ',
      'i_have_paid': 'मैंने भुगतान कर दिया है',
      'request_partial_payment': 'अग्रिम आंशिक भुगतान अनुरोध',
      'submit_vacate_notice': '1 महीने का खाली करने का नोटिस दें',
      'raise_issue': 'समस्या / शिकायत दर्ज करें',
      'my_documents': 'मेरे दस्तावेज़ और इतिहास',
      'request_visit': 'विजिट का अनुरोध / रुचि दिखाएं',
      'vacate_room': 'रूम खाली करें और हिसाब सेटल करें',
      'add_tenant': '+ किरायेदार जोड़ें',
      'save': 'सहेजें',
      'cancel': 'रद्द करें',
      'logout': 'साइन आउट',
      'language': 'भाषा',
      'all': 'सभी',
      'tenant_dashboard': 'मेरा किराये का घर',
      'current_month_bill': 'वर्तमान माह का बिल',
      'base_rent': 'मूल किराया',
      'light_bill': 'बिजली बिल',
      'total_payable': 'कुल देय राशि',
      'due_date': 'अंतिम तिथि',
      'inquiries_inbox': 'पूछताछ इनबॉक्स',
      'reports_archive': 'रिपोर्ट और आर्काइव',
      'issues_complaints': 'शिकायतें और मरम्मत',
      'partial_requests': 'आंशिक भुगतान अनुरोध',
      'property_settings': 'लिस्टिंग और सेटिंग्स',
      'meter_reading': 'मीटर रीडिंग दर्ज करें',
      'verify_payment': 'भुगतान सत्यापित करें',
    },
  };
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      ['en', 'mr', 'hi'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
