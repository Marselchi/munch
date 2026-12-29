import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/animated_stat_text.dart';
import '../../../../sync/protocol/models.dart';
import 'gear_stepper.dart';
import 'trait_tooltip_chip.dart';

class PlayerPowerCard extends StatelessWidget {
  final Player player;
  final int maxLevel;
  final ValueChanged<int> onGearChanged;
  final VoidCallback onRequestLevel;
  final VoidCallback? onEditTraits;
  final bool isPendingRequest;

  const PlayerPowerCard({
    super.key,
    required this.player,
    required this.maxLevel,
    required this.onGearChanged,
    required this.onRequestLevel,
    this.onEditTraits,
    this.isPendingRequest = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: AppColors.primaryGold.withValues(alpha: 0.6),
          width: 1.2,
        ),
      ),
      color: AppColors.darkCard,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header with Name & Total Power
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'ВАШ ПЕРСОНАЖ',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryGold,
                          letterSpacing: 1,
                        ),
                      ),
                      Text(
                        player.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryGold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primaryGold.withValues(alpha: 0.55),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'СИЛА',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: AppColors.primaryGold,
                        ),
                      ),
                      AnimatedStatText(
                        value: player.totalPower,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primaryGold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Level and Gear Row
            Row(
              children: [
                // Level Card
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.darkSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.darkCardBorder),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'УРОВЕНЬ',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        AnimatedStatText(
                          value: player.level,
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Gear Stepper
            GearStepper(
              currentGear: player.gearPower,
              onGearChanged: onGearChanged,
            ),
            const SizedBox(height: 14),
            // Request Level Change Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isPendingRequest
                      ? AppColors.darkSurface
                      : AppColors.primaryGold,
                  foregroundColor: isPendingRequest
                      ? AppColors.secondaryAmber
                      : const Color(0xFF14161B),
                  disabledBackgroundColor: AppColors.darkSurface,
                  disabledForegroundColor: AppColors.secondaryAmber,
                  side: isPendingRequest
                      ? BorderSide(
                          color: AppColors.secondaryAmber.withValues(
                            alpha: 0.7,
                          ),
                        )
                      : null,
                ),
                onPressed: isPendingRequest ? null : onRequestLevel,
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: isPendingRequest
                      ? const SizedBox(
                          key: ValueKey('pending'),
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.secondaryAmber,
                          ),
                        )
                      : const Icon(
                          Icons.arrow_upward,
                          key: ValueKey('idle'),
                          size: 18,
                        ),
                ),
                label: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Text(
                    isPendingRequest
                        ? 'Ожидание ответа ведущего…'
                        : 'Запросить изменение уровня',
                    key: ValueKey(isPendingRequest),
                  ),
                ),
              ),
            ),
            // Traits chips
            if (player.traitIds.isNotEmpty || onEditTraits != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  ...player.traitIds.map(
                    (trait) => TraitTooltipChip(traitName: trait),
                  ),
                  if (onEditTraits != null)
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 14),
                      label: const Text(
                        'Класс/Раса',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: onEditTraits,
                      backgroundColor: AppColors.darkSurface,
                      side: const BorderSide(color: AppColors.primaryGold),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
