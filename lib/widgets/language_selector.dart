import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_constants.dart';
import '../core/localization/locale_provider.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/providers/auth_provider.dart';

class LanguageSelectorButton extends StatelessWidget {
  const LanguageSelectorButton({super.key});

  @override
  Widget build(BuildContext context) {
    final localeProvider = context.watch<LocaleProvider>();
    final code = localeProvider.locale.languageCode;
    final shortCode = switch (code) {
      AppConstants.langMarathi => 'मर',
      AppConstants.langHindi => 'हि',
      _ => 'EN',
    };

    return PopupMenuButton<String>(
      tooltip: 'Language',
      onSelected: (selectedCode) {
        localeProvider.setLocale(selectedCode);
        context.read<AuthStateProvider>().updateLanguagePreference(selectedCode);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppTheme.creamWhite.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: AppTheme.creamHighlight.withValues(alpha: 0.34),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.translate_rounded,
              size: 16,
              color: AppTheme.creamWhite,
            ),
            const SizedBox(width: 4),
            Text(
              shortCode,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.creamWhite,
              ),
            ),
          ],
        ),
      ),
      itemBuilder: (_) => [
        _item(
          AppConstants.langEnglish,
          'English',
          code == AppConstants.langEnglish,
        ),
        _item(
          AppConstants.langMarathi,
          'मराठी (Marathi)',
          code == AppConstants.langMarathi,
        ),
        _item(
          AppConstants.langHindi,
          'हिन्दी (Hindi)',
          code == AppConstants.langHindi,
        ),
      ],
    );
  }

  PopupMenuItem<String> _item(String value, String label, bool selected) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
            size: 18,
            color: selected ? AppTheme.primaryIndigo : AppTheme.textMuted,
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class LanguagePillBar extends StatelessWidget {
  const LanguagePillBar({super.key, this.onDark = false});

  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final localeProvider = context.watch<LocaleProvider>();
    final activeCode = localeProvider.locale.languageCode;
    final options = [
      (AppConstants.langEnglish, 'English'),
      (AppConstants.langMarathi, 'मराठी'),
      (AppConstants.langHindi, 'हिन्दी'),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: options.map((entry) {
        final (code, label) = entry;
        final isSelected = activeCode == code;
        final bg = isSelected
            ? (onDark ? AppTheme.creamWhite : AppTheme.primaryIndigo)
            : (onDark
                ? AppTheme.creamWhite.withValues(alpha: 0.13)
                : AppTheme.creamSubtle);
        final fg = isSelected
            ? (onDark ? AppTheme.primaryIndigo : AppTheme.creamWhite)
            : (onDark ? AppTheme.creamWhite : AppTheme.textPrimary);

        return InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            localeProvider.setLocale(code);
            context.read<AuthStateProvider>().updateLanguagePreference(code);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: isSelected
                    ? Colors.transparent
                    : (onDark
                        ? AppTheme.creamHighlight.withValues(alpha: 0.28)
                        : AppTheme.borderLight),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
