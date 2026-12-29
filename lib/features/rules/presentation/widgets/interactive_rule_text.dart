import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../application/glossary_service.dart';
import '../../application/rules_controller.dart';
import '../../domain/rules_entities.dart';
import '../../domain/rules_glossary.dart';
import '../entity_detail_screen.dart';
import '../rule_article_screen.dart';
import 'term_detail_modal.dart';

class InteractiveRuleText extends ConsumerStatefulWidget {
  final String text;
  final TextStyle? style;
  final bool fillWidth;

  const InteractiveRuleText({
    super.key,
    required this.text,
    this.style,
    this.fillWidth = true,
  });

  @override
  ConsumerState<InteractiveRuleText> createState() =>
      _InteractiveRuleTextState();
}

class _InteractiveRuleTextState extends ConsumerState<InteractiveRuleText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  void _onTermTapped(BuildContext context, RuleTerm term) {
    final bundles = ref.read(rulesProvider).bundles;
    TermDetailModal.show(context: context, term: term, bundles: bundles);
  }

  void _onEntityTapped(BuildContext context, String entityId) {
    final allEntities = ref.read(allRuleEntitiesProvider);
    RuleEntity? target;
    for (final e in allEntities) {
      if (e.id == entityId) {
        target = e;
        break;
      }
    }
    if (target != null) {
      Navigator.of(context)
          .push(AppTheme.fastRoute(EntityDetailScreen(entity: target)));
    }
  }

  String _resolveBlockBadge(List<RulesBundle> bundles, RuleBlock block) {
    switch (block.id) {
      case 'guide.buhich.main':
        return 'Краткий гайд';
      case 'guide.buhich.expanded':
        return 'Расширенный гайд';
      case 'guide.must_read.all_expansions':
        return 'Ключевое руководство';
    }
    for (final bundle in bundles) {
      for (final s in bundle.sets) {
        if (s.id == block.setId && s.title.trim().isNotEmpty) {
          return s.title;
        }
      }
    }
    return 'Правила';
  }

  void _onRuleBlockTapped(BuildContext context, String ruleBlockId) {
    final bundles = ref.read(rulesProvider).bundles;
    RuleBlock? target;
    for (final bundle in bundles) {
      for (final block in bundle.ruleBlocks) {
        if (block.id == ruleBlockId) {
          target = block;
          break;
        }
      }
      if (target != null) break;
    }
    if (target != null) {
      Navigator.of(context).push(
        AppTheme.fastRoute(
          RuleArticleScreen(
            title: target.title,
            content: target.text,
            badge: _resolveBlockBadge(bundles, target),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final glossaryService = ref.watch(glossaryServiceProvider);
    final spans = glossaryService.parseText(widget.text);

    final defaultStyle =
        widget.style ??
        const TextStyle(
          fontSize: 14,
          height: 1.5,
          color: AppColors.textPrimary,
        );

    final textSpans = <InlineSpan>[];

    for (final item in spans) {
      if (item.isTerm && item.matchedTerm != null) {
        final term = item.matchedTerm!;
        final recognizer = TapGestureRecognizer()
          ..onTap = () => _onTermTapped(context, term);
        _recognizers.add(recognizer);

        textSpans.add(
          TextSpan(
            text: item.text,
            style: defaultStyle.copyWith(
              color: AppColors.primaryGold,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primaryGold.withValues(alpha: 0.5),
              decorationThickness: 1.2,
            ),
            recognizer: recognizer,
          ),
        );
      } else if (item.isEntity && item.linkedEntityId != null) {
        final entityId = item.linkedEntityId!;
        final recognizer = TapGestureRecognizer()
          ..onTap = () => _onEntityTapped(context, entityId);
        _recognizers.add(recognizer);

        textSpans.add(
          TextSpan(
            text: item.text,
            style: defaultStyle.copyWith(
              color: AppColors.accentBlue,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.accentBlue.withValues(alpha: 0.55),
              decorationThickness: 1.2,
            ),
            recognizer: recognizer,
          ),
        );
      } else if (item.isRuleBlock && item.linkedRuleBlockId != null) {
        final ruleBlockId = item.linkedRuleBlockId!;
        final recognizer = TapGestureRecognizer()
          ..onTap = () => _onRuleBlockTapped(context, ruleBlockId);
        _recognizers.add(recognizer);

        textSpans.add(
          TextSpan(
            text: item.text,
            style: defaultStyle.copyWith(
              color: AppColors.accentBlue,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.accentBlue.withValues(alpha: 0.55),
              decorationThickness: 1.2,
            ),
            recognizer: recognizer,
          ),
        );
      } else {
        textSpans.add(TextSpan(text: item.text, style: defaultStyle));
      }
    }

    final richText = SelectableText.rich(TextSpan(children: textSpans));

    if (widget.fillWidth) {
      return SizedBox(width: double.infinity, child: richText);
    }

    return richText;
  }
}
