import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:munchkin_companion/core/theme/app_colors.dart';
import 'package:munchkin_companion/core/theme/app_theme.dart';

import '../application/rules_controller.dart';
import '../domain/rules_category.dart';
import '../domain/rules_entities.dart';
import 'card_editor_screen.dart';
import 'widgets/interactive_rule_text.dart';

class EntityDetailScreen extends ConsumerWidget {
  final RuleEntity entity;

  const EntityDetailScreen({super.key, required this.entity});

  String _formatKind(String kind) {
    return RuleCategoryType.fromKind(kind).title;
  }

  String _formatSet(String setId) {
    return switch (setId.toLowerCase()) {
      'core' => 'Базовый Манчкин',
      'exp2' => 'Манчкин 2: Дикий топор',
      'exp3' => 'Манчкин 3: Клирические ошибки',
      'exp4' => 'Манчкин 4: Тяга к коняге',
      'exp5' => 'Манчкин 5: Следопуты',
      'exp6' => 'Манчкин 6: Безбашенные подземелья & 6.5',
      'exp7' => 'Манчкин 7: Двуручный чит',
      'exp8' => 'Манчкин 8: В хвост и в гриву',
      'exp9' => 'Манчкин 9: Пранк юрского периода',
      'exp10' => 'Манчкин 10: Искривляние времени',
      'm2e' => 'Манчкин 2.0',
      'pathfinder' => 'Манчкин Pathfinder',
      'apocalypse' => 'Манчкин Апокалипсис',
      'cthulhu' => 'Манчкин Ктулху',
      'zombies' => 'Манчкин Зомби',
      'booty' => 'Пиратский Манчкин',
      'super' => 'Супер Манчкин 1 & 2',
      'star' => 'Звёздный Манчкин',
      'good_bad' => 'Хороший, плохой, Манчкин',
      'bites' => 'Вампирский Манчкин',
      'fu' => 'Манчкин Фу',
      _ => setId,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liveEntity = ref.watch(ruleEntityByIdProvider(entity.id)) ?? entity;
    final isEdited = ref.watch(
      rulesOverridesProvider.select(
        (ov) => ov.hasEntityOverride(liveEntity.id),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(liveEntity.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 20),
            tooltip: 'Редактировать / сканировать карту',
            onPressed: () {
              Navigator.of(context).push(
                AppTheme.fastRoute(CardEditorScreen(initialEntity: liveEntity)),
              );
            },
          ),
          IconButton(
            icon: const Icon(
              Icons.table_restaurant,
              color: AppColors.secondaryAmber,
            ),
            tooltip: 'Вернуться к столу',
            onPressed: () {
              Navigator.of(context).popUntil(
                (route) => route.settings.name == '/table' || route.isFirst,
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(
            color: AppColors.darkSurface,
            border: Border(top: BorderSide(color: AppColors.darkCardBorder)),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.arrow_back, size: 16),
                label: const Text('Назад'),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.secondaryAmber,
                  foregroundColor: Colors.black,
                ),
                icon: const Icon(Icons.table_restaurant, size: 16),
                label: const Text(
                  'К столу',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: () => Navigator.of(context)
                    .popUntil((r) => r.settings.name == '/table' || r.isFirst),
              ),
            ],
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryGold.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.primaryGold.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          child: Text(
                            _formatKind(liveEntity.kind),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryGold,
                            ),
                          ),
                        ),
                        if (isEdited)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accentGreen.withValues(
                                alpha: 0.14,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppColors.accentGreen.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: const Text(
                              'ИЗМЕНЕНО',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentGreen,
                              ),
                            ),
                          ),
                        Text(
                          'Набор: ${_formatSet(liveEntity.setId)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      liveEntity.title,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (liveEntity.aliases.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Также известен как: ${liveEntity.aliases.join(", ")}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Rule sections
            const Text(
              'Способности и правила',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            ...liveEntity.ruleSections.map((section) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (section.heading != null &&
                          section.heading!.trim().isNotEmpty) ...[
                        Text(
                          section.heading!,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.secondaryAmber,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      InteractiveRuleText(
                        text: section.text,
                        fillWidth: true,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textPrimary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),

            // Epic section (Accent Card)
            if (liveEntity.epic != null &&
                liveEntity.epic!.ruleSections.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    color: AppColors.epicPurple,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Эпические правила (Ур. 10–22)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.epicPurple,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Card(
                color: AppColors.epicCardBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(
                    color: AppColors.epicPurple,
                    width: 1.5,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...liveEntity.epic!.ruleSections.map((epicSec) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (epicSec.heading != null) ...[
                                Text(
                                  epicSec.heading!,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.epicPurple,
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],
                              InteractiveRuleText(
                                text: epicSec.text,
                                fillWidth: true,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppColors.textPrimary,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
