import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../backend/constants/enums.dart';

class AppTheme {
  AppTheme._();

  // Dark Blue brand anchors
  static const Color primaryIndigo = Color(0xFF0F2954);
  static const Color primaryBright = Color(0xFF1B4584);
  static const Color navyDeep = Color(0xFF071630);
  static const Color secondaryTeal = Color(0xFF1D5273);

  // Cream White canvas, elevated cards, and typography
  static const Color surfaceBg = Color(0xFFF6EFE3);
  static const Color creamSurface = Color(0xFFFDFBF7);
  static const Color creamSubtle = Color(0xFFEFE6D6);
  static const Color creamWhite = Color(0xFFFAF5EA);
  static const Color creamMuted = Color(0xFFD5E0EE);
  static const Color creamHighlight = Color(0xFFF2DCB1);
  static const Color borderLight = Color(0xFFE1D6C1);
  static const Color textPrimary = Color(0xFF0B1C38);
  static const Color textMuted = Color(0xFF53637C);

  // Room status & semantic callout colors (harmonized with Dark Blue & Cream)
  static const Color vacantGrey = Color(0xFF5D6C82);
  static const Color paidGreen = Color(0xFF157A4B);
  static const Color pendingYellow = Color(0xFFB4690E);
  static const Color overdueRed = Color(0xFFC62E2E);
  static const Color noticeBlue = Color(0xFF1B4584);
  static const Color expiryAmber = Color(0xFFD98A1B);

  static const Color successBg = Color(0xFFEBF5EE);
  static const Color successBorder = Color(0xFFB6D8C0);
  static const Color successInk = Color(0xFF115434);

  static const Color warningBg = Color(0xFFFAF0DA);
  static const Color warningBorder = Color(0xFFE5C078);
  static const Color warningInk = Color(0xFF7D4808);

  static const Color dangerBg = Color(0xFFFBEAE8);
  static const Color dangerBorder = Color(0xFFEBB6B2);
  static const Color dangerInk = Color(0xFF8C1D1D);

  static const Color infoBg = Color(0xFFE7EEF8);
  static const Color infoBorder = Color(0xFFB8C9E3);
  static const Color infoInk = Color(0xFF0F2954);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF071630),
      Color(0xFF0F2954),
      Color(0xFF1B4584),
    ],
  );

  static const LinearGradient emeraldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF0A223E),
      Color(0xFF143C64),
      Color(0xFF1D5273),
    ],
  );

  static List<BoxShadow> softShadow([Color color = const Color(0xFF071630)]) =>
      [
        BoxShadow(
          color: color.withValues(alpha: 0.08),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ];

  static ThemeData lightTheme() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryIndigo,
      brightness: Brightness.light,
      primary: primaryIndigo,
      onPrimary: creamWhite,
      primaryContainer: creamSubtle,
      onPrimaryContainer: navyDeep,
      secondary: secondaryTeal,
      onSecondary: creamWhite,
      secondaryContainer: infoBg,
      onSecondaryContainer: navyDeep,
      surface: creamSurface,
      onSurface: textPrimary,
      surfaceContainerHighest: creamSubtle,
      outline: borderLight,
      error: overdueRed,
      onError: creamWhite,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surfaceBg,
      appBarTheme: AppBarTheme(
        backgroundColor: primaryIndigo,
        foregroundColor: creamWhite,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: creamWhite),
        actionsIconTheme: const IconThemeData(color: creamWhite),
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: navyDeep,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        elevation: 0,
        scrolledUnderElevation: 2,
        shadowColor: navyDeep.withValues(alpha: 0.25),
        centerTitle: false,
        titleTextStyle: const TextStyle(
          color: creamWhite,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: creamSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderLight),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: creamSurface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: const TextStyle(
          color: textMuted,
          fontSize: 14,
          height: 1.4,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: borderLight),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: creamSurface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: borderLight,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: creamSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: borderLight),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: primaryIndigo,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        height: 70,
        indicatorColor: creamWhite.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? creamWhite : creamMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: isSelected ? creamWhite : creamMuted,
          );
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryIndigo,
        foregroundColor: creamWhite,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: creamHighlight.withValues(alpha: 0.35)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: navyDeep,
        contentTextStyle: const TextStyle(
          color: creamWhite,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
        actionTextColor: creamHighlight,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dividerTheme: const DividerThemeData(
        color: borderLight,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        iconColor: primaryIndigo,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primaryIndigo,
        linearTrackColor: creamSubtle,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? creamWhite : textMuted),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? primaryIndigo : creamSubtle),
        trackOutlineColor: const WidgetStatePropertyAll(borderLight),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? primaryIndigo
                : Colors.transparent),
        checkColor: const WidgetStatePropertyAll(creamWhite),
        side: const BorderSide(color: textMuted, width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? primaryIndigo : textMuted),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFFAF6EE),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        labelStyle: const TextStyle(color: textMuted, fontSize: 14),
        hintStyle: TextStyle(color: textMuted.withValues(alpha: 0.78)),
        prefixIconColor: primaryIndigo,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFD5C8B2)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryIndigo, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: overdueRed),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryIndigo,
          foregroundColor: creamWhite,
          elevation: 0,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryIndigo,
          foregroundColor: creamWhite,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryIndigo,
          backgroundColor: creamSurface,
          minimumSize: const Size.fromHeight(48),
          side: BorderSide(color: primaryIndigo.withValues(alpha: 0.45)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryIndigo,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: creamSubtle,
        selectedColor: primaryIndigo,
        secondarySelectedColor: primaryIndigo,
        labelStyle: const TextStyle(
          color: textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
        secondaryLabelStyle: const TextStyle(
          color: creamWhite,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        side: const BorderSide(color: borderLight),
      ),
    );
  }

  static Color colorForRoomStatus(RoomStatus status) {
    switch (status) {
      case RoomStatus.vacant:
        return vacantGrey;
      case RoomStatus.due:
        return secondaryTeal;
      case RoomStatus.paid:
        return paidGreen;
      case RoomStatus.pendingApproval:
        return pendingYellow;
      case RoomStatus.overdue:
        return overdueRed;
      case RoomStatus.noticeGiven:
        return noticeBlue;
    }
  }

  static Color bgForRoomStatus(RoomStatus status) {
    return colorForRoomStatus(status).withValues(alpha: 0.11);
  }
}
