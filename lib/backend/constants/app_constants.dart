class AppConstants {
  AppConstants._();

  static const String appName = 'RentFlow';

  // Firestore Collections
  static const String usersCollection = 'users';
  static const String propertiesCollection = 'properties';
  static const String roomsCollection = 'rooms';
  static const String tenanciesCollection = 'tenancies';
  static const String monthlyBillsCollection = 'monthly_bills';
  static const String partialRequestsCollection = 'partial_requests';
  static const String propertyRulesCollection = 'property_rules';
  static const String issuesNoticesCollection = 'issues_notices';
  static const String inquiriesCollection = 'inquiries';
  static const String archivedSettlementsCollection = 'archived_settlements';
  static const String notificationsQueueCollection = 'notifications_queue';

  // Business Policy Defaults
  static const double defaultResidentialElectricityRate = 9.0;
  static const double defaultCommercialElectricityRate = 12.0;
  static const int defaultRentDueDay = 5;
  static const int defaultFirstRentDaysAfterDeposit = 5;
  static const int defaultRentReminderDaysBeforeDue = 5;
  static const int minDaysBeforeDueForPartialRequest = 5;
  static const int vacateNoticeDurationDays = 30;
  static const int agreementExpiryWarningDays = 30;
  static const int defaultAgreementMonths = 11;
  static const int minMoveInPhotos = 4;
  static const int maxMoveInPhotos = 5;

  // Supported Localization Codes
  static const String langEnglish = 'en';
  static const String langMarathi = 'mr';
  static const String langHindi = 'hi';

  static const String fcmChannelId = 'rental_alerts_channel';
  static const String fcmChannelName = 'Rental Alerts & Bills';
}
