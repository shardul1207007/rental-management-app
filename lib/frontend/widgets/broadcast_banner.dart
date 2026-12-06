import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../backend/utils/date_utils.dart';

class BroadcastAlertBanner extends StatelessWidget {
  const BroadcastAlertBanner({
    super.key,
    required this.title,
    required this.message,
    this.sentAt,
    this.onClear,
  });

  final String title;
  final String message;
  final DateTime? sentAt;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.warningBg, Color(0xFFF6E7C3)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.warningBorder),
        boxShadow: [
          BoxShadow(
            color: AppTheme.navyDeep.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppTheme.expiryAmber.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.campaign_rounded,
              color: AppTheme.warningInk,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppTheme.warningInk,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
                if (sentAt != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 12,
                        color: AppTheme.pendingYellow,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        AppDateUtils.formatDateTime(sentAt),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.pendingYellow,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (onClear != null)
            IconButton(
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: AppTheme.warningInk,
              ),
              onPressed: onClear,
              tooltip: 'Clear Notice',
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }
}
