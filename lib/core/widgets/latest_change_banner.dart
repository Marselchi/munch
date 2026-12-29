import 'package:flutter/material.dart';

import '../../sync/protocol/models.dart';
import '../theme/app_colors.dart';

class LatestChangeBanner extends StatelessWidget {
  final LevelApplied? latestChange;
  final String? targetPlayerName;
  final VoidCallback? onTap;

  const LatestChangeBanner({
    super.key,
    required this.latestChange,
    this.targetPlayerName,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: latestChange == null
          ? const SizedBox.shrink()
          : _buildBanner(latestChange!),
    );
  }

  Widget _buildBanner(LevelApplied change) {
    final name = targetPlayerName ?? 'Игрок';
    final isPositive = change.delta != null && change.delta! > 0;
    final deltaStr = change.delta != null
        ? (change.delta! > 0 ? '+${change.delta}' : '${change.delta}')
        : 'Ур. ${change.newLevel}';

    final initiatorText = switch (change.initiator) {
      HostInitiated() => 'Ведущий',
      PlayerRequested() => 'По запросу игрока',
    };

    final accentColor = isPositive
        ? AppColors.accentGreen
        : AppColors.accentCrimson;

    return RepaintBoundary(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.12),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: Padding(
          key: ValueKey(
            '${change.targetPlayerId}-${change.ts.microsecondsSinceEpoch}',
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Material(
            color: AppColors.darkCard,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: AppColors.primaryGold.withValues(alpha: 0.42),
                width: 1,
              ),
            ),
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGold.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.trending_up,
                        size: 18,
                        color: AppColors.primaryGold,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '$deltaStr → Ур. ${change.newLevel}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: accentColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${change.reason.localizedTitle} • $initiatorText',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
