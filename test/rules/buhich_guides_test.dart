import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munchkin_companion/features/rules/application/glossary_data.dart';
import 'package:munchkin_companion/features/rules/application/glossary_service.dart';
import 'package:munchkin_companion/features/rules/application/rules_controller.dart';
import 'package:munchkin_companion/features/rules/application/search_index.dart';
import 'package:munchkin_companion/features/rules/application/search_service.dart';
import 'package:munchkin_companion/features/rules/domain/rules_entities.dart';
import 'package:munchkin_companion/features/rules/domain/rules_overrides.dart';
import 'package:munchkin_companion/features/rules/presentation/rule_article_screen.dart';
import 'package:munchkin_companion/features/rules/presentation/rules_search_screen.dart';
import 'package:munchkin_companion/features/rules/presentation/widgets/interactive_rule_text.dart';

class _SeededRulesNotifier extends RulesNotifier {
  final List<RulesBundle> _bundles;

  _SeededRulesNotifier(this._bundles);

  @override
  RulesState build() {
    final index = SearchIndex.build(_bundles);
    return RulesState(
      baseBundles: _bundles,
      bundles: _bundles,
      overrides: RulesOverrides.empty,
      rulesHash: RulesOverrides.computeBundlesHash(_bundles),
      index: index,
      service: SearchService(index: index),
      isLoading: false,
    );
  }

  @override
  Future<void> loadRules() async {}
}

List<RulesBundle> _loadAllBundledPacks() {
  const paths = [
    'assets/rules/v1/munchkin_core.json',
    'assets/rules/v1/munchkin_expansions.json',
    'assets/rules/v1/munchkin_spinoffs.json',
    'assets/rules/v1/munchkin_2_0.json',
  ];
  return paths.map((p) {
    final raw = File(p).readAsStringSync();
    return RulesBundle.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }).toList();
}

void main() {
  group('Buhich guides content and link integrity', () {
    test('parses explicit block links and strips markup cleanly', () {
      final service = GlossaryService(initialTerms: GlossaryData.allTerms);
      const raw =
          'Читай [[бухич expanded|block:guide.buhich.expanded]] или [[тут|block:spinoff.apocalypse.seventh_seal]].';
      final spans = service.parseText(raw);

      expect(
        spans.any(
          (s) =>
              s.isRuleBlock &&
              s.linkedRuleBlockId == 'guide.buhich.expanded' &&
              s.text == 'бухич expanded',
        ),
        isTrue,
      );
      expect(
        spans.any(
          (s) =>
              s.isRuleBlock &&
              s.linkedRuleBlockId == 'spinoff.apocalypse.seventh_seal' &&
              s.text == 'тут',
        ),
        isTrue,
      );
      expect(
        GlossaryService.stripMarkup(raw),
        'Читай бухич expanded или тут.',
      );
    });

    test('every explicit link in guides resolves', () {
      final bundles = _loadAllBundledPacks();
      final termIds = GlossaryData.allTerms.map((t) => t.id).toSet();
      final entityIds = bundles
          .expand((b) => b.entities)
          .map((e) => e.id)
          .toSet();
      final blockById = {
        for (final block in bundles.expand((b) => b.ruleBlocks))
          block.id: block,
      };

      final main = blockById['guide.buhich.main'];
      final expanded = blockById['guide.buhich.expanded'];
      final mustRead = blockById['guide.must_read.all_expansions'];

      expect(main, isNotNull);
      expect(expanded, isNotNull);
      expect(mustRead, isNotNull);
      final mainBlock = main!;
      final expandedBlock = expanded!;
      final mustReadBlock = mustRead!;
      expect(mainBlock.title, 'Я бухич');
      expect(expandedBlock.title, 'Бухич Expanded');
      expect(mustReadBlock.title, 'Желательно прочитать');

      final linkRegex = RegExp(r'\[\[([^\]|]+)\|([^\]]+)\]\]');
      for (final article in [mainBlock, expandedBlock, mustReadBlock]) {
        final matches = linkRegex.allMatches(article.text).toList();
        expect(matches, isNotEmpty, reason: '${article.id} should have links');
        for (final m in matches) {
          final target = m.group(2)!.trim();
          if (target.startsWith('entity:')) {
            final entityId = target.substring('entity:'.length);
            expect(
              entityIds.contains(entityId),
              isTrue,
              reason: 'Missing entity "$entityId" in ${article.id}',
            );
          } else if (target.startsWith('block:')) {
            final blockId = target.substring('block:'.length);
            expect(
              blockById.containsKey(blockId),
              isTrue,
              reason: 'Missing ruleBlock "$blockId" in ${article.id}',
            );
          } else {
            expect(
              termIds.contains(target),
              isTrue,
              reason: 'Missing glossary term "$target" in ${article.id}',
            );
          }
        }
      }

      final service = GlossaryService(initialTerms: GlossaryData.allTerms);
      final mainSpans = service.parseText(mainBlock.text);
      expect(
        mainSpans.any(
          (s) =>
              s.isRuleBlock &&
              s.linkedRuleBlockId == 'guide.buhich.expanded' &&
              s.text == 'бухич expanded',
        ),
        isTrue,
      );
      expect(
        mainSpans.any(
          (s) =>
              s.isRuleBlock &&
              s.linkedRuleBlockId == 'spinoff.apocalypse.seventh_seal' &&
              s.text == 'тут',
        ),
        isTrue,
      );
    });
  });

  group('RulesSearchScreen pinning and article navigation', () {
    testWidgets(
      'pins Я бухич above Желательно прочитать and opens Бухич Expanded via link',
      (tester) async {
        final bundles = _loadAllBundledPacks();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              rulesProvider.overrideWith(() => _SeededRulesNotifier(bundles)),
            ],
            child: const MaterialApp(home: RulesSearchScreen()),
          ),
        );
        await tester.pumpAndSettle();

        final buhichTitle = find.text('Я бухич');
        final mustReadTitle = find.text('Желательно прочитать');
        expect(buhichTitle, findsOneWidget);
        expect(mustReadTitle, findsOneWidget);
        expect(
          tester.getTopLeft(buhichTitle).dy,
          lessThan(tester.getTopLeft(mustReadTitle).dy),
        );

        // Open «Я бухич»
        await tester.tap(buhichTitle);
        await tester.pumpAndSettle();
        expect(find.byType(RuleArticleScreen), findsOneWidget);
        expect(find.byType(InteractiveRuleText), findsOneWidget);

        // Raw markup must never be rendered visibly
        final selectable = tester.widget<SelectableText>(
          find.byType(SelectableText),
        );
        final rootSpan = selectable.textSpan!;
        expect(rootSpan.toPlainText(), isNot(contains('[[')));
        expect(rootSpan.toPlainText(), isNot(contains('block:')));

        // Tap the single combined link «бухич expanded»
        final targetSpan = rootSpan.children!
            .whereType<TextSpan>()
            .firstWhere((s) => s.text == 'бухич expanded');
        expect(targetSpan.recognizer, isA<TapGestureRecognizer>());
        (targetSpan.recognizer! as TapGestureRecognizer).onTap!();
        await tester.pumpAndSettle();

        expect(find.text('Бухич Expanded'), findsWidgets);
        expect(find.text('Расширенный гайд'), findsOneWidget);
      },
    );
  });
}
