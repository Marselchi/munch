import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

enum ConnectionStateStatus { connected, reconnecting, disconnected }

class StatusChip extends StatelessWidget {
  final ConnectionStateStatus status;
  final String? customLabel;
  final VoidCallback? onTap;

  const StatusChip({
    super.key,
    required this.status,
    this.customLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (color, defaultText) = switch (status) {
      ConnectionStateStatus.connected => (AppColors.statusConnected, 'В сети'),
      ConnectionStateStatus.reconnecting => (
        AppColors.statusReconnecting,
        'Подключение…',
      ),
      ConnectionStateStatus.disconnected => (
        AppColors.statusDisconnected,
        'Офлайн',
      ),
    };

    final text = customLabel ?? defaultText;

    final chipContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );

    return Material(
      color: color.withValues(alpha: 0.14),
      clipBehavior: Clip.antiAlias,
      animationDuration: const Duration(milliseconds: 220),
      shape: StadiumBorder(
        side: BorderSide(color: color.withValues(alpha: 0.38)),
      ),
      child: onTap != null
          ? InkWell(onTap: onTap, child: chipContent)
          : chipContent,
    );
  }
}
