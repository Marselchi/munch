import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/animated_stat_text.dart';
import '../../../../core/widgets/reason_chip.dart';
import '../../../../sync/protocol/models.dart';

class LevelChangeSheet extends StatefulWidget {
  final Player player;
  final int maxLevel;
  final void Function({int? delta, int? setValue, required LevelReason reason})
  onConfirm;

  const LevelChangeSheet({
    super.key,
    required this.player,
    required this.maxLevel,
    required this.onConfirm,
  });

  static Future<void> show({
    required BuildContext context,
    required Player player,
    required int maxLevel,
    required void Function({
      int? delta,
      int? setValue,
      required LevelReason reason,
    })
    onConfirm,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: AppTheme.sheetAnimationStyle,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: LevelChangeSheet(
          player: player,
          maxLevel: maxLevel,
          onConfirm: onConfirm,
        ),
      ),
    );
  }

  @override
  State<LevelChangeSheet> createState() => _LevelChangeSheetState();
}

class _LevelChangeSheetState extends State<LevelChangeSheet> {
  int _selectedDelta = 1;
  int? _customValue;
  bool _isSetMode = false;
  LevelReason _reason = const LevelReason.monsterKill();

  @override
  Widget build(BuildContext context) {
    final currentLevel = widget.player.level;
    final targetLevel = _isSetMode
        ? (_customValue ?? currentLevel)
        : (currentLevel + _selectedDelta);

    final isValidBounds =
        targetLevel >= AppConstants.minLevel && targetLevel <= widget.maxLevel;
    final isLevelChanged = targetLevel != currentLevel;
    final isReasonValid =
        _reason.kind != ReasonKind.other ||
        (_reason.customText != null && _reason.customText!.trim().isNotEmpty);

    final canConfirm = isValidBounds && isLevelChanged && isReasonValid;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.darkCardBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Уровень: ${widget.player.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Target level preview
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.darkCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.primaryGold.withValues(alpha: 0.55),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$currentLevel',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Icon(
                        Icons.arrow_forward,
                        color: AppColors.primaryGold,
                        size: 28,
                      ),
                    ),
                    AnimatedStatText(
                      value: targetLevel,
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: targetLevel > currentLevel
                            ? AppColors.accentGreen
                            : (targetLevel < currentLevel
                                  ? AppColors.accentCrimson
                                  : AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            // Quick mode buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      backgroundColor: !_isSetMode && _selectedDelta == -1
                          ? AppColors.accentCrimson.withValues(alpha: 0.18)
                          : null,
                      side: BorderSide(
                        color: !_isSetMode && _selectedDelta == -1
                            ? AppColors.accentCrimson
                            : AppColors.darkCardBorder,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _isSetMode = false;
                        _selectedDelta = -1;
                      });
                    },
                    child: const Text(
                      '−1 Уровень',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      backgroundColor: !_isSetMode && _selectedDelta == 1
                          ? AppColors.accentGreen.withValues(alpha: 0.18)
                          : null,
                      side: BorderSide(
                        color: !_isSetMode && _selectedDelta == 1
                            ? AppColors.accentGreen
                            : AppColors.darkCardBorder,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _isSetMode = false;
                        _selectedDelta = 1;
                      });
                    },
                    child: const Text(
                      '+1 Уровень',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      backgroundColor: _isSetMode
                          ? AppColors.primaryGold.withValues(alpha: 0.18)
                          : null,
                      side: BorderSide(
                        color: _isSetMode
                            ? AppColors.primaryGold
                            : AppColors.darkCardBorder,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _isSetMode = true;
                        _customValue ??= currentLevel;
                      });
                    },
                    child: const Text(
                      'Задать',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _isSetMode
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Slider(
                        value: (_customValue ?? currentLevel).toDouble(),
                        min: AppConstants.minLevel.toDouble(),
                        max: widget.maxLevel.toDouble(),
                        divisions: widget.maxLevel - AppConstants.minLevel,
                        label: '${_customValue ?? currentLevel}',
                        activeColor: AppColors.primaryGold,
                        onChanged: (val) {
                          setState(() {
                            _customValue = val.round();
                          });
                        },
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            const SizedBox(height: 16),
            ReasonSelector(
              initialReason: _reason,
              onChanged: (reason) {
                setState(() {
                  _reason = reason;
                });
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: canConfirm
                  ? () {
                      if (_isSetMode) {
                        widget.onConfirm(
                          setValue: _customValue,
                          reason: _reason,
                        );
                      } else {
                        widget.onConfirm(
                          delta: _selectedDelta,
                          reason: _reason,
                        );
                      }
                      Navigator.of(context).pop();
                    }
                  : null,
              child: const Text('Применить'),
            ),
          ],
        ),
      ),
    );
  }
}
