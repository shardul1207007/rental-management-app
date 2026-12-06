import 'package:intl/intl.dart';
import '../constants/app_constants.dart';
import '../constants/enums.dart';

class AppDateUtils {
  AppDateUtils._();

  static final DateFormat _shortDate = DateFormat('dd MMM yyyy');
  static final DateFormat _dateTime = DateFormat('dd MMM yyyy, hh:mm a');
  static final DateFormat _monthLabel = DateFormat('MMM yyyy');

  static String formatDate(DateTime? date) {
    if (date == null) return '-';
    return _shortDate.format(date);
  }

  static String formatDateTime(DateTime? date) {
    if (date == null) return '-';
    return _dateTime.format(date);
  }

  static String billingMonthKey(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    return '${date.year}-$month';
  }

  static String nextBillingMonthKey(String currentBillingMonth) {
    final parts = currentBillingMonth.split('-');
    if (parts.length != 2) return billingMonthKey(DateTime.now());
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final next = DateTime(year, month + 1, 1);
    return billingMonthKey(next);
  }

  static String formatBillingMonth(String billingMonth) {
    final parts = billingMonth.split('-');
    if (parts.length != 2) return billingMonth;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    if (year == null || month == null) return billingMonth;
    return _monthLabel.format(DateTime(year, month, 1));
  }

  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static DateTime clampedDueDateForMonth({
    required int year,
    required int month,
    required int dueDay,
  }) {
    final lastDayOfMonth = DateTime(year, month + 1, 0).day;
    final clamped = dueDay.clamp(1, lastDayOfMonth);
    return DateTime(year, month, clamped, 23, 59, 59);
  }

  static DateTime? computeExtendedDueDate({
    required DateTime originalDueDate,
    required ExtensionOption option,
  }) {
    switch (option) {
      case ExtensionOption.plus5Days:
        return originalDueDate.add(const Duration(days: 5));
      case ExtensionOption.plus10Days:
        return originalDueDate.add(const Duration(days: 10));
      case ExtensionOption.carryForward:
        return null;
    }
  }

  static int daysOverdue(DateTime effectiveDueDate, [DateTime? now]) {
    final current = dateOnly(now ?? DateTime.now());
    final due = dateOnly(effectiveDueDate);
    if (!current.isAfter(due)) return 0;
    return current.difference(due).inDays;
  }

  static int daysUntilDue(DateTime dueDate, [DateTime? now]) {
    final current = dateOnly(now ?? DateTime.now());
    final due = dateOnly(dueDate);
    return due.difference(current).inDays;
  }

  static bool isAgreementExpiringSoon(
    DateTime? expiryDate, [
    DateTime? now,
  ]) {
    if (expiryDate == null) return false;
    final current = dateOnly(now ?? DateTime.now());
    final expiry = dateOnly(expiryDate);
    final diff = expiry.difference(current).inDays;
    return diff >= 0 && diff <= AppConstants.agreementExpiryWarningDays;
  }

  static bool isAgreementExpired(DateTime? expiryDate, [DateTime? now]) {
    if (expiryDate == null) return false;
    final current = dateOnly(now ?? DateTime.now());
    final expiry = dateOnly(expiryDate);
    return current.isAfter(expiry);
  }

  static DateTime defaultElevenMonthExpiry(DateTime startDate) {
    return DateTime(startDate.year, startDate.month + 11, startDate.day);
  }

  static DateTime addOneMonthClamped(DateTime start) {
    final targetMonth = start.month == 12 ? 1 : start.month + 1;
    final targetYear = start.month == 12 ? start.year + 1 : start.year;
    final lastDay = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay = start.day.clamp(1, lastDay);
    return DateTime(targetYear, targetMonth, clampedDay);
  }

  static DateTime addThirtyDays(DateTime start) {
    return dateOnly(start).add(const Duration(days: 30));
  }

  static DateTime billingDueDateForTenancyMonth({
    required DateTime anchorDate,
    required int rentDueDay,
    required int year,
    required int month,
  }) {
    final firstEligible = addThirtyDays(anchorDate);
    if (firstEligible.year == year && firstEligible.month == month) {
      return DateTime(
        firstEligible.year,
        firstEligible.month,
        firstEligible.day,
        23,
        59,
        59,
      );
    }
    final effectiveDay = firstEligible.day > rentDueDay
        ? firstEligible.day
        : rentDueDay;
    return clampedDueDateForMonth(
      year: year,
      month: month,
      dueDay: effectiveDay,
    );
  }
}
