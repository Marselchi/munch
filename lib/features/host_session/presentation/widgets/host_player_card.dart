import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/anchored_menu.dart';
import '../../../../core/widgets/animated_stat_text.dart';
import '../../../../sync/protocol/models.dart';

import 'package:munchkin_companion/features/player_session/presentation/widgets/trait_tooltip_chip.dart';

import 'level_change_sheet.dart';

class HostPlayerCard extends StatelessWidget {
  final Player player;
  final bool isHostPlayer;
  final bool isDisconnected;
  final int maxLevel;
  final void Function({int? delta, int? setValue, required LevelReason reason})
  onApplyLevelChange;
  final void Function(int newGear) onUpdateGear;
  final VoidCallback? onEditTraits;
  final VoidCallback? onKickPlayer;
  final VoidCallback? onTransferHost;
  final VoidCallback? onNominateDeputy;

  const HostPlayerCard({
    super.key,
    required this.player,
    required this.isHostPlayer,
    this.isDisconnected = false,
    required this.maxLevel,
    required this.onApplyLevelChange,
    required this.onUpdateGear,
    this.onEditTraits,
    this.onKickPlayer,
    this.onTransferHost,
    this.onNominateDeputy,
  });

  Color _getAvatarColor(String id) {
    final hash = id.hashCode.abs();
    final colors = [
      Colors.indigo,
      Colors.teal,
      Colors.deepOrange,
      Colors.purple,
      Colors.blueGrey,
      Colors.brown,
      Colors.pink,
      Colors.amber.shade900,
    ];
    return colors[hash % colors.length];
  }

  @override
  Widget build(BuildContext context) {
    final avatarColor = _getAvatarColor(player.id);
    final showReconnecting = isDisconnected && !player.isOffline;
    final canEditGear = isHostPlayer || player.isOffline;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 220),
      opacity: showReconnecting ? 0.65 : 1.0,
      child: Card(
        color: AppColors.darkCard,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Avatar, Name, Host badge, Kick
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: avatarColor,
                    radius: 18,
                    child: Text(
                      player.name.isNotEmpty
                          ? player.name[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                player.name,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isHostPlayer) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryGold.withValues(
                                    alpha: 0.16,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Ведущий',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryGold,
                                  ),
                                ),
                              ),
                            ] else if (player.isOffline) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.textSecondary.withValues(
                                    alpha: 0.16,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Офлайн',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (showReconnecting) ...[
                          const SizedBox(height: 2),
                          const Row(
                            children: [
                              SizedBox(
                                width: 10,
                                height: 10,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  color: AppColors.statusReconnecting,
                                ),
                              ),
                              SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Переподключение…',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.statusReconnecting,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  // Power Badge: Level + Gear
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryGold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.primaryGold.withValues(alpha: 0.36),
                      ),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'СИЛА',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: AppColors.primaryGold,
                          ),
                        ),
                        AnimatedStatText(
                          value: player.totalPower,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryGold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isHostPlayer &&
                      (onKickPlayer != null ||
                          onTransferHost != null ||
                          onNominateDeputy != null)) ...[
                    IconButton(
                      icon: const Icon(
                        Icons.more_vert,
                        color: AppColors.textMuted,
                      ),
                      onPressed: () {
                        _showPlayerOptions(context);
                      },
                    ),
                  ],
                ],
              ),
              const Divider(color: AppColors.darkCardBorder, height: 20),
              // Middle Row: Level Controls & Gear Info
              Row(
                children: [
                  // Level Control with -/+ buttons
                  Expanded(
                    flex: 3,
                    child: Material(
                      color: AppColors.darkSurface,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: const BorderSide(color: AppColors.darkCardBorder),
                      ),
                      child: InkWell(
                        onTap: () {
                          LevelChangeSheet.show(
                            context: context,
                            player: player,
                            maxLevel: maxLevel,
                            onConfirm: onApplyLevelChange,
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove, size: 20),
                                style: IconButton.styleFrom(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  minimumSize: const Size(40, 40),
                                  maximumSize: const Size(40, 40),
                                  padding: EdgeInsets.zero,
                                ),
                                color: player.level > 1
                                    ? AppColors.accentCrimson
                                    : AppColors.textMuted,
                                onPressed: player.level > 1
                                    ? () => onApplyLevelChange(
                                        delta: -1,
                                        reason: const LevelReason.other(
                                          'Понижение уровня',
                                        ),
                                      )
                                    : null,
                              ),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Column(
                                    children: [
                                      const Text(
                                        'УРОВЕНЬ',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.5,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      AnimatedStatText(
                                        value: player.level,
                                        style: const TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              AnchoredMenuButton<LevelReason>(
                                tooltip: 'Повысить уровень (выберите причину)',
                                enabled: player.level < maxLevel,
                                preferAbove: false,
                                preferAlignEnd: true,
                                customBorder: const CircleBorder(),
                                childBuilder: (context, isOpen) =>
                                    AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 160,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isOpen
                                            ? AppColors.accentGreen.withValues(
                                                alpha: 0.16,
                                              )
                                            : Colors.transparent,
                                      ),
                                      child: Center(
                                        child: AnimatedScale(
                                          scale: isOpen ? 1.12 : 1.0,
                                          duration: const Duration(
                                            milliseconds: 160,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          child: Icon(
                                            Icons.add,
                                            size: 20,
                                            color: player.level < maxLevel
                                                ? AppColors.accentGreen
                                                : AppColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                onSelected: (reason) {
                                  if (reason.customText == '__CUSTOM__') {
                                    _showCustomReasonDialog(
                                      context,
                                      isIncrease: true,
                                    );
                                  } else {
                                    onApplyLevelChange(
                                      delta: 1,
                                      reason: reason,
                                    );
                                  }
                                },
                                itemBuilder: (ctx) => const [
                                  AnchoredMenuItem(
                                    value: LevelReason.monsterKill(),
                                    icon: Icons.sports_martial_arts,
                                    color: AppColors.accentGreen,
                                    label: 'Убийство монстра',
                                  ),
                                  AnchoredMenuItem(
                                    value: LevelReason.sell(),
                                    icon: Icons.monetization_on,
                                    color: AppColors.primaryGold,
                                    label: 'Продажа шмоток (1000 GP)',
                                  ),
                                  AnchoredMenuItem(
                                    value: LevelReason.other(
                                      'Карта «Получи Уровень»',
                                    ),
                                    icon: Icons.auto_awesome,
                                    color: AppColors.accentBlue,
                                    label: 'Карта «Получи Уровень»',
                                  ),
                                  AnchoredMenuItem(
                                    value: LevelReason.other('Помощь эльфа'),
                                    icon: Icons.handshake,
                                    color: AppColors.secondaryAmber,
                                    label: 'Помощь эльфа',
                                  ),
                                  AnchoredMenuDivider(),
                                  AnchoredMenuItem(
                                    value: LevelReason.other('__CUSTOM__'),
                                    icon: Icons.edit,
                                    color: AppColors.textSecondary,
                                    label: 'Другая причина…',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Gear Display
                  Expanded(
                    flex: 2,
                    child: Material(
                      color: AppColors.darkSurface,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: const BorderSide(color: AppColors.darkCardBorder),
                      ),
                      child: InkWell(
                        onTap: canEditGear
                            ? () => _showGearDialog(context)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Text(
                                    'ШМОТКИ',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  if (canEditGear) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.edit,
                                      size: 12,
                                      color: AppColors.primaryGold,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              AnimatedStatText(
                                value: player.gearPower,
                                formatter: (v) => '+$v',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.secondaryAmber,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              // Traits chips (Classes/Races)
              if (player.traitIds.isNotEmpty || onEditTraits != null) ...[
                const SizedBox(height: 8),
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
                          style: TextStyle(fontSize: 11),
                        ),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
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
      ),
    );
  }

  void _showPlayerOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      sheetAnimationStyle: AppTheme.sheetAnimationStyle,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                decoration: BoxDecoration(
                  color: AppColors.darkCardBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            if (onNominateDeputy != null)
              ListTile(
                leading: const Icon(
                  Icons.star_outline,
                  color: AppColors.primaryGold,
                ),
                title: Text('Назначить "${player.name}" заместителем'),
                subtitle: const Text('Кандидат на сервер при отключении хоста'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onNominateDeputy?.call();
                },
              ),
            if (onTransferHost != null)
              ListTile(
                leading: const Icon(
                  Icons.swap_horiz,
                  color: AppColors.secondaryAmber,
                ),
                title: Text('Сделать "${player.name}" ведущим стола'),
                subtitle: const Text('Передать роль хоста и управление игрой'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onTransferHost?.call();
                },
              ),
            if (onKickPlayer != null)
              ListTile(
                leading: const Icon(
                  Icons.person_remove,
                  color: AppColors.accentCrimson,
                ),
                title: Text('Исключить игрока "${player.name}"'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onKickPlayer?.call();
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showGearDialog(BuildContext context) {
    int currentGear = player.gearPower;
    final controller = TextEditingController(text: '$currentGear');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.darkSurface,
        title: const Text('Бонус шмоток (0-999)'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Суммарный бонус шмота'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () {
              final parsed =
                  int.tryParse(controller.text.trim()) ?? currentGear;
              onUpdateGear(parsed);
              Navigator.of(ctx).pop();
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  void _showCustomReasonDialog(
    BuildContext context, {
    required bool isIncrease,
  }) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isIncrease ? 'Причина повышения уровня' : 'Причина понижения уровня',
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Причина',
            hintText: 'Например: Способность класса, ловушка',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () {
              final text = ctrl.text.trim();
              Navigator.of(ctx).pop();
              onApplyLevelChange(
                delta: isIncrease ? 1 : -1,
                reason: LevelReason.other(
                  text.isEmpty
                      ? (isIncrease ? 'Повышение уровня' : 'Понижение уровня')
                      : text,
                ),
              );
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
  }
}
