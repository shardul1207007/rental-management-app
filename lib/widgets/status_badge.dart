import 'package:flutter/material.dart';
import '../core/constants/enums.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/date_utils.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  factory StatusBadge.fromRoomStatus(RoomStatus status, {int overdueDays = 0}) {
    final color = AppTheme.colorForRoomStatus(status);
    switch (status) {
      case RoomStatus.vacant:
        return StatusBadge(
          label: 'Vacant',
          color: color,
          icon: Icons.door_front_door_outlined,
        );
      case RoomStatus.paid:
        return StatusBadge(
          label: 'Paid',
          color: color,
          icon: Icons.check_circle_outline,
        );
      case RoomStatus.pendingApproval:
        return StatusBadge(
          label: 'Pending Approval',
          color: color,
          icon: Icons.hourglass_top_rounded,
        );
      case RoomStatus.overdue:
        return StatusBadge(
          label: overdueDays > 0 ? 'Overdue by $overdueDays Days' : 'Overdue',
          color: color,
          icon: Icons.warning_amber_rounded,
        );
      case RoomStatus.noticeGiven:
        return StatusBadge(
          label: 'Notice Given',
          color: color,
          icon: Icons.event_busy_outlined,
        );
      case RoomStatus.due:
        return StatusBadge(
          label: 'Bill Due',
          color: color,
          icon: Icons.receipt_long_outlined,
        );
    }
  }

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AgreementExpiryBadge extends StatelessWidget {
  const AgreementExpiryBadge({super.key, required this.expiryDate});

  final DateTime expiryDate;

  @override
  Widget build(BuildContext context) {
    final daysLeft = AppDateUtils.daysUntilDue(expiryDate);
    final label = daysLeft <= 0
        ? 'Agreement Expired'
        : 'Agreement expires in ${daysLeft}d';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.expiryAmber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.expiryAmber.withValues(alpha: 0.65)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.schedule_rounded,
            size: 13.5,
            color: Color(0xFFB45309),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF92400E),
            ),
          ),
        ],
      ),
    );
  }
}
