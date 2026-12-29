import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munchkin_companion/core/utils/sha256.dart';
import 'package:munchkin_companion/features/rules/application/card_ocr_service.dart';
import 'package:munchkin_companion/features/rules/application/glossary_data.dart';
import 'package:munchkin_companion/features/rules/application/glossary_service.dart';
import 'package:munchkin_companion/features/rules/application/rules_controller.dart';
import 'package:munchkin_companion/features/rules/application/search_index.dart';
import 'package:munchkin_companion/features/rules/application/search_service.dart';
import 'package:munchkin_companion/features/rules/domain/rules_entities.dart';
import 'package:munchkin_companion/features/rules/domain/rules_overrides.dart';
import 'package:munchkin_companion/features/rules/presentation/card_editor_screen.dart';
import 'package:munchkin_companion/features/rules/presentation/widgets/interactive_rule_text.dart';
import 'package:munchkin_companion/sync/client/client_session_engine.dart';
import 'package:munchkin_companion/sync/server/host_session_engine.dart';
import 'package:munchkin_companion/sync/server/ws_server.dart';

class _FakeRulesNotifier extends RulesNotifier {
  final List<RulesBundle> _seedBundles;
  RuleEntity? lastSaved;

  _FakeRulesNotifier(this._seedBundles);

  @override
  RulesState build() {
    final index = SearchIndex.build(_seedBundles);
    return RulesState(
      baseBundles: _seedBundles,
      bundles: _seedBundles,
      overrides: RulesOverrides.empty,
      rulesHash: RulesOverrides.computeBundlesHash(_seedBundles),
      index: index,
      service: SearchService(index: index),
      isLoading: false,
    );
  }

  @override
  Future<void> loadRules() async {}

  @override
  Future<RulesState> saveEntity(RuleEntity entity) async {
    lastSaved = entity;
    final nextOverrides = state.overrides.upsertEntity(entity);
    final merged = RulesOverrides.applyToBundles(_seedBundles, nextOverrides);
    final idx = SearchIndex.build(merged);
    state = RulesState(
      baseBundles: _seedBundles,
      bundles: merged,
      overrides: nextOverrides,
      rulesHash: RulesOverrides.computeBundlesHash(merged),
      index: idx,
      service: SearchService(index: idx),
      isLoading: false,
    );
    return state;
  }
}

void main() {
  group('Sha256', () {
    test('matches standard FIPS 180-4 test vectors', () {
      expect(
        Sha256.hashString(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        Sha256.hashString('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      // UTF-8 Cyrillic stability
      expect(
        Sha256.hashString('Манчкин 2.0'),
        Sha256.hashString('Манчкин 2.0'),
      );
      expect(
        Sha256.hashString('Манчкин 2.0'),
        isNot(Sha256.hashString('Манчкин 1.0')),
      );
    });
  });

  group('RulesOverrides and canonical hashing', () {
    const baseBundle = RulesBundle(
      schemaVersion: 1,
      contentId: 'munchkin_2_0',
      contentVersion: '2.1.0',
      sets: [RuleSet(id: 'm2e', title: 'Манчкин 2.0')],
      entities: [
        RuleEntity(
          id: 'm2e.class.thief',
          kind: 'class',
          title: 'Вор 2.0',
          setId: 'm2e',
          ruleSections: [RuleSection(heading: 'Кража', text: 'Старый текст')],
        ),
      ],
    );

    test('applies edits, adds new cards, resets, and updates hash', () {
      final baseHash = RulesOverrides.computeBundlesHash([baseBundle]);

      final editedThief = RuleEntity(
        id: 'm2e.class.thief',
        kind: 'class',
        title: 'Вор 2.0',
        setId: 'm2e',
        ruleSections: const [
          RuleSection(heading: 'Кража', text: 'При провале сбрось карту.'),
        ],
      );
      final newCard = const RuleEntity(
        id: 'm2e.item.test',
        kind: 'item',
        title: 'Тестовая шмотка 2.0',
        setId: 'm2e',
        ruleSections: [RuleSection(text: '+2 бонус')],
      );

      final ov = RulesOverrides.empty
          .upsertEntity(editedThief)
          .upsertEntity(newCard);
      final roundTrip = RulesOverrides.fromJson(
        jsonDecode(jsonEncode(ov.toJson())) as Map<String, dynamic>,
      );

      final merged = RulesOverrides.applyToBundles([baseBundle], roundTrip);
      expect(merged.single.entities.length, 2);
      expect(
        merged.single.entities.first.ruleSections.single.text,
        'При провале сбрось карту.',
      );

      final editedHash = RulesOverrides.computeBundlesHash(merged);
      expect(editedHash, isNot(baseHash));

      final resetMerged = RulesOverrides.applyToBundles(
        [baseBundle],
        roundTrip.removeEntity('m2e.class.thief').removeEntity('m2e.item.test'),
      );
      expect(RulesOverrides.computeBundlesHash(resetMerged), baseHash);
    });
  });

  group('Smart links and cleaned glossary', () {
    test('parses explicit term and entity links and strips markup for search', () {
      final service = GlossaryService(initialTerms: GlossaryData.allTerms);
      const raw =
          'Сбрось [[карту|term_curse]] и смотри [[Воина|entity:core.class.warrior]] против шмотки.';
      final spans = service.parseText(raw);

      expect(
        spans.any(
          (s) =>
              s.isTerm &&
              s.matchedTerm?.id == 'term_curse' &&
              s.text == 'карту',
        ),
        isTrue,
      );
      expect(
        spans.any(
          (s) =>
              s.isEntity &&
              s.linkedEntityId == 'core.class.warrior' &&
              s.text == 'Воина',
        ),
        isTrue,
      );
      expect(
        spans.any((s) => s.isTerm && s.matchedTerm?.id == 'term_item'),
        isTrue,
      );
      expect(
        GlossaryService.stripMarkup(raw),
        'Сбрось карту и смотри Воина против шмотки.',
      );
    });

    test('avoids false links on ambiguous Russian words', () {
      final service = GlossaryService(initialTerms: GlossaryData.allTerms);
      final spans = service.parseText(
        'В классической версии сила равна печатному числу Древних.',
      );
      expect(spans.where((s) => s.isTerm), isEmpty);
    });

    test('munchkin_2_0.json includes Upgrade Guide, Wizard 2.0, Human 2.0, and coin rule', () {
      final raw = File('assets/rules/v1/munchkin_2_0.json').readAsStringSync();
      final bundle = RulesBundle.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      final ids = bundle.entities.map((e) => e.id).toSet();
      expect(
        ids,
        containsAll([
          'm2e.class.warrior',
          'm2e.class.cleric',
          'm2e.class.thief',
          'm2e.class.wizard',
          'm2e.race.halfling',
          'm2e.race.dwarf',
          'm2e.race.elf',
          'm2e.race.human',
        ]),
      );
      final upgrade = bundle.ruleBlocks.firstWhere(
        (b) => b.id == 'm2e_upgrade_guide',
      );
      expect(upgrade.text, contains('равное числу Сокровищ на его карте'));
    });
  });

  group('CardOcrResult and CardOcrSuggestions', () {
    test('fromRawText preserves OCR line breaks faithfully', () {
      final res = CardOcrResult.fromRawText(
        '  Вор (Thief)  \r\n\r\n  Кража:   сбрось   карту  \n  и брось кубик. ',
      );
      expect(res.suggestedTitle, 'Вор (Thief)');
      expect(res.suggestedBody, 'Кража: сбрось карту\nи брось кубик.');
    });

    test('suggest reflows wrapped Exotic OCR lines into 2 distinct ability sections', () {
      final suggestion = CardOcrSuggestions.suggest('''
Хищение Силы: ты можешь в
бою сбросить одного монстра с
руки, чтобы применить его
уровень вместо твоего. Улучшать
этого монстра нельзя.
Загадочная Слабость: когда ты
встречаешь монстра, имя
которого начинается с той же
буквы, что и текущий день
недели, ты подвергаешься

штрафу -6.
''');
      expect(suggestion.sections.length, 2);
      expect(suggestion.sections[0].heading, 'Хищение Силы');
      expect(
        suggestion.sections[0].text,
        'ты можешь в бою сбросить одного монстра с руки, чтобы применить его уровень вместо твоего. Улучшать этого монстра нельзя.',
      );
      expect(suggestion.sections[1].heading, 'Загадочная Слабость');
      expect(
        suggestion.sections[1].text,
        'когда ты встречаешь монстра, имя которого начинается с той же буквы, что и текущий день недели, ты подвергаешься штрафу -6.',
      );
      expect(suggestion.reflowedText, contains('\n\n'));
    });

    test('suggest reflows Mystic OCR ignoring spurious blank line before lowercase wrap', () {
      final suggestion = CardOcrSuggestions.suggest('''
Управление Реальностью:
можешь сбросить две карты и
перебросить любой сделанный
тобой бросок кубика. Результат

первого броска не считается.

Зачарованная Душа: когда тебя
убивают, ты можешь выбрать
потерю уровня вместо смерти.
''');
      expect(suggestion.sections.length, 2);
      expect(suggestion.sections[0].heading, 'Управление Реальностью');
      expect(
        suggestion.sections[0].text,
        'можешь сбросить две карты и перебросить любой сделанный тобой бросок кубика. Результат первого броска не считается.',
      );
      expect(suggestion.sections[1].heading, 'Зачарованная Душа');
      expect(
        suggestion.sections[1].text,
        'когда тебя убивают, ты можешь выбрать потерю уровня вместо смерти.',
      );
    });
  });

  group('Host-client rules sync over WebSocket loopback', () {
    test(
      'syncs pre-edited cards on join, live edits mid-session, and resets',
      () async {
        final hostEngine = HostSessionEngine(hostPlayerName: 'Host');
        final initialOverrides = RulesOverrides.empty.upsertEntity(
          const RuleEntity(
            id: 'm2e.class.thief',
            kind: 'class',
            title: 'Вор 2.0',
            setId: 'm2e',
            ruleSections: [
              RuleSection(
                heading: 'Кража',
                text: 'Провал: сбрось другую карту.',
              ),
            ],
          ),
        );
        hostEngine.updateRulesOverrides(
          hash: 'hash-v1',
          overrides: initialOverrides.toJson(),
          broadcast: false,
        );

        final server = HostWebSocketServer(
          onClientConnected: hostEngine.handleIncomingConnection,
        );
        final port = await server.start(startPort: 18789);

        final received = <(String hash, Map<String, dynamic> ov)>[];
        final joinSync = Completer<void>();
        final liveSync = Completer<void>();
        final resetSync = Completer<void>();

        final client = ClientSessionEngine(
          playerName: 'Player',
          hostIps: const ['127.0.0.1'],
          port: port,
          rulesHash: 'client-old-hash',
          onRulesSynced: (hash, ov) {
            received.add((hash, ov));
            if (hash == 'hash-v1' && !joinSync.isCompleted) {
              joinSync.complete();
            }
            if (hash == 'hash-v2' && !liveSync.isCompleted) {
              liveSync.complete();
            }
            if (hash == 'hash-base' && !resetSync.isCompleted) {
              resetSync.complete();
            }
          },
        );

        try {
          final ok = await client.start();
          expect(ok, isTrue);

          await joinSync.future.timeout(const Duration(seconds: 3));
          expect(client.rulesHash, 'hash-v1');
          final syncedOv = RulesOverrides.fromJson(received.first.$2);
          expect(
            syncedOv.entities['m2e.class.thief']?.ruleSections.single.text,
            'Провал: сбрось другую карту.',
          );

          // Live edit propagated by host
          hostEngine.updateRulesOverrides(
            hash: 'hash-v2',
            overrides: initialOverrides
                .upsertEntity(
                  const RuleEntity(
                    id: 'm2e.class.wizard',
                    kind: 'class',
                    title: 'Волшебник 2.0',
                    setId: 'm2e',
                    ruleSections: [RuleSection(text: 'Отсканированный текст.')],
                  ),
                )
                .toJson(),
            broadcast: true,
          );
          await liveSync.future.timeout(const Duration(seconds: 3));
          expect(client.rulesHash, 'hash-v2');
          expect(
            RulesOverrides.fromJson(received[1].$2).entities
                .containsKey('m2e.class.wizard'),
            isTrue,
          );

          // Host resets overrides to empty -> client receives empty overrides
          hostEngine.updateRulesOverrides(
            hash: 'hash-base',
            overrides: RulesOverrides.empty.toJson(),
            broadcast: true,
          );
          await resetSync.future.timeout(const Duration(seconds: 3));
          expect(RulesOverrides.fromJson(received[2].$2).isEmpty, isTrue);
        } finally {
          client.dispose();
          hostEngine.dispose();
          await server.stop();
        }
      },
    );
  });

  group('CardEditorScreen', () {
    testWidgets(
      'inserts smart links, shows preview, and saves updated entity',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const seed = RulesBundle(
          schemaVersion: 1,
          contentId: 'munchkin_2_0',
          contentVersion: '2.1.0',
          sets: [RuleSet(id: 'm2e', title: 'Манчкин 2.0')],
          entities: [
            RuleEntity(
              id: 'm2e.class.thief',
              kind: 'class',
              title: 'Вор 2.0',
              setId: 'm2e',
              ruleSections: [RuleSection(heading: 'Кража', text: 'Черновик')],
            ),
          ],
        );

        final fakeNotifier = _FakeRulesNotifier([seed]);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [rulesProvider.overrideWith(() => fakeNotifier)],
            child: const MaterialApp(
              home: CardEditorScreen(
                initialEntity: RuleEntity(
                  id: 'm2e.class.thief',
                  kind: 'class',
                  title: 'Вор 2.0',
                  setId: 'm2e',
                  ruleSections: [
                    RuleSection(heading: 'Кража', text: 'Черновик'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open smart link picker, filter to Проклятие, and insert it
        await tester.tap(find.text('Ссылка'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Поиск термина или карты…'),
          'Проклятие',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Проклятие').last);
        await tester.pumpAndSettle();

        expect(find.byType(InteractiveRuleText), findsOneWidget);

        await tester.tap(find.text('Сохранить'));
        await tester.pumpAndSettle();

        expect(fakeNotifier.lastSaved, isNotNull);
        expect(
          fakeNotifier.lastSaved!.ruleSections.single.text,
          contains('[[Проклятие|term_curse]]'),
        );
      },
    );

    testWidgets(
      'line-break inspector shows raw breaks, merges lines, adds paragraphs, and applies suggestion',
      (tester) async {
        tester.view.physicalSize = const Size(420, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const rawLines =
            'Хищение Силы: сбрось\nмонстра.\nЗагадочная Слабость: штраф -6.';
        const seed = RulesBundle(
          schemaVersion: 1,
          contentId: 'super',
          contentVersion: '1.0.0',
          sets: [RuleSet(id: 'super', title: 'Супер')],
          entities: [
            RuleEntity(
              id: 'spinoff.super.exotic',
              kind: 'class',
              title: 'Экзот',
              setId: 'super',
              ruleSections: [RuleSection(text: rawLines)],
            ),
          ],
        );

        final fakeNotifier = _FakeRulesNotifier([seed]);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [rulesProvider.overrideWith(() => fakeNotifier)],
            child: const MaterialApp(
              home: CardEditorScreen(
                initialEntity: RuleEntity(
                  id: 'spinoff.super.exotic',
                  kind: 'class',
                  title: 'Экзот',
                  setId: 'super',
                  ruleSections: [RuleSection(text: rawLines)],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Строки (3)'));
        await tester.pumpAndSettle();
        expect(find.text('Разбивка строк (3):'), findsOneWidget);
        expect(find.text('Предложить склейку'), findsOneWidget);
        expect(find.text('По разделам (2)'), findsOneWidget);

        // Opt into smart reflow suggestion
        await tester.ensureVisible(find.text('Предложить склейку'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Предложить склейку'));
        await tester.pumpAndSettle();
        expect(find.text('пустая строка (новый абзац)'), findsOneWidget);

        await tester.tap(find.text('Сохранить'));
        await tester.pumpAndSettle();
        expect(
          fakeNotifier.lastSaved!.ruleSections.single.text,
          'Хищение Силы: сбрось монстра.\n\nЗагадочная Слабость: штраф -6.',
        );
      },
    );
  });
}
