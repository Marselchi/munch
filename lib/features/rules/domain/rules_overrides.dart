import 'dart:convert';

import '../../../core/utils/sha256.dart';
import 'rules_entities.dart';

/// User-edited or newly added cards and rule blocks layered on top of bundled
/// rules packs. Pure Dart (no Flutter imports).
class RulesOverrides {
  static const int currentVersion = 1;
  static const String customContentId = 'custom_cards';

  final int version;
  final Map<String, RuleEntity> entities;
  final Map<String, RuleBlock> ruleBlocks;

  const RulesOverrides({
    this.version = currentVersion,
    this.entities = const {},
    this.ruleBlocks = const {},
  });

  static const RulesOverrides empty = RulesOverrides();

  bool get isEmpty => entities.isEmpty && ruleBlocks.isEmpty;
  int get totalCount => entities.length + ruleBlocks.length;

  bool hasEntityOverride(String entityId) => entities.containsKey(entityId);
  bool hasRuleBlockOverride(String blockId) => ruleBlocks.containsKey(blockId);

  RulesOverrides upsertEntity(RuleEntity entity) {
    final next = Map<String, RuleEntity>.from(entities);
    next[entity.id] = entity;
    return RulesOverrides(
      version: currentVersion,
      entities: next,
      ruleBlocks: ruleBlocks,
    );
  }

  RulesOverrides removeEntity(String entityId) {
    if (!entities.containsKey(entityId)) return this;
    final next = Map<String, RuleEntity>.from(entities)..remove(entityId);
    return RulesOverrides(
      version: currentVersion,
      entities: next,
      ruleBlocks: ruleBlocks,
    );
  }

  RulesOverrides upsertRuleBlock(RuleBlock block) {
    final next = Map<String, RuleBlock>.from(ruleBlocks);
    next[block.id] = block;
    return RulesOverrides(
      version: currentVersion,
      entities: entities,
      ruleBlocks: next,
    );
  }

  RulesOverrides removeRuleBlock(String blockId) {
    if (!ruleBlocks.containsKey(blockId)) return this;
    final next = Map<String, RuleBlock>.from(ruleBlocks)..remove(blockId);
    return RulesOverrides(
      version: currentVersion,
      entities: entities,
      ruleBlocks: next,
    );
  }

  Map<String, dynamic> toJson() {
    final sortedEntityKeys = entities.keys.toList()..sort();
    final sortedBlockKeys = ruleBlocks.keys.toList()..sort();
    return {
      'version': version,
      'entities': {for (final k in sortedEntityKeys) k: entities[k]!.toJson()},
      'ruleBlocks': {
        for (final k in sortedBlockKeys) k: ruleBlocks[k]!.toJson(),
      },
    };
  }

  factory RulesOverrides.fromJson(Map<String, dynamic> json) {
    final rawEntities = json['entities'] as Map<String, dynamic>? ?? const {};
    final rawBlocks = json['ruleBlocks'] as Map<String, dynamic>? ?? const {};

    final parsedEntities = <String, RuleEntity>{};
    for (final entry in rawEntities.entries) {
      if (entry.value is Map<String, dynamic>) {
        final ent = RuleEntity.fromJson(entry.value as Map<String, dynamic>);
        parsedEntities[ent.id] = ent;
      }
    }

    final parsedBlocks = <String, RuleBlock>{};
    for (final entry in rawBlocks.entries) {
      if (entry.value is Map<String, dynamic>) {
        final blk = RuleBlock.fromJson(entry.value as Map<String, dynamic>);
        parsedBlocks[blk.id] = blk;
      }
    }

    return RulesOverrides(
      version: json['version'] as int? ?? currentVersion,
      entities: parsedEntities,
      ruleBlocks: parsedBlocks,
    );
  }

  /// Applies [overrides] non-destructively onto [baseBundles].
  static List<RulesBundle> applyToBundles(
    List<RulesBundle> baseBundles,
    RulesOverrides overrides,
  ) {
    if (overrides.isEmpty) return baseBundles;

    final handledEntities = <String>{};
    final handledBlocks = <String>{};
    final setIdToBundleIndex = <String, int>{};

    final merged = <RulesBundle>[];
    for (var i = 0; i < baseBundles.length; i++) {
      final b = baseBundles[i];
      for (final s in b.sets) {
        setIdToBundleIndex[s.id] = i;
      }

      final newEntities = b.entities.map((e) {
        final ov = overrides.entities[e.id];
        if (ov != null) {
          handledEntities.add(e.id);
          return ov;
        }
        return e;
      }).toList();

      final newBlocks = b.ruleBlocks.map((rb) {
        final ov = overrides.ruleBlocks[rb.id];
        if (ov != null) {
          handledBlocks.add(rb.id);
          return ov;
        }
        return rb;
      }).toList();

      merged.add(
        RulesBundle(
          schemaVersion: b.schemaVersion,
          contentId: b.contentId,
          contentVersion: b.contentVersion,
          locale: b.locale,
          sets: b.sets,
          entities: newEntities,
          ruleBlocks: newBlocks,
        ),
      );
    }

    // Add newly created custom/2e entities & rule blocks
    final orphanEntities = <RuleEntity>[];
    for (final entry in overrides.entities.entries) {
      if (handledEntities.contains(entry.key)) continue;
      final entity = entry.value;
      final targetIdx = setIdToBundleIndex[entity.setId];
      if (targetIdx != null) {
        final target = merged[targetIdx];
        merged[targetIdx] = RulesBundle(
          schemaVersion: target.schemaVersion,
          contentId: target.contentId,
          contentVersion: target.contentVersion,
          locale: target.locale,
          sets: target.sets,
          entities: [...target.entities, entity],
          ruleBlocks: target.ruleBlocks,
        );
      } else {
        orphanEntities.add(entity);
      }
    }

    final orphanBlocks = <RuleBlock>[];
    for (final entry in overrides.ruleBlocks.entries) {
      if (handledBlocks.contains(entry.key)) continue;
      final block = entry.value;
      final targetIdx = setIdToBundleIndex[block.setId];
      if (targetIdx != null) {
        final target = merged[targetIdx];
        merged[targetIdx] = RulesBundle(
          schemaVersion: target.schemaVersion,
          contentId: target.contentId,
          contentVersion: target.contentVersion,
          locale: target.locale,
          sets: target.sets,
          entities: target.entities,
          ruleBlocks: [...target.ruleBlocks, block],
        );
      } else {
        orphanBlocks.add(block);
      }
    }

    if (orphanEntities.isNotEmpty || orphanBlocks.isNotEmpty) {
      merged.add(
        RulesBundle(
          schemaVersion: 1,
          contentId: customContentId,
          contentVersion: '1.0.0',
          locale: 'ru',
          sets: const [
            RuleSet(
              id: 'custom',
              title: 'Пользовательские карты',
              kind: 'expansion',
            ),
          ],
          entities: orphanEntities,
          ruleBlocks: orphanBlocks,
        ),
      );
    }

    return merged;
  }

  /// Computes a deterministic SHA-256 hash over the canonical effective
  /// textmap (`mergedBundles`), so any card edit, addition, reset, or pack
  /// difference produces a distinct hash across devices.
  static String computeBundlesHash(List<RulesBundle> mergedBundles) {
    final sortedBundles = List<RulesBundle>.from(mergedBundles)
      ..sort((a, b) => a.contentId.compareTo(b.contentId));

    final canonical = sortedBundles.map((b) {
      final entities = List<RuleEntity>.from(b.entities)
        ..sort((a, c) => a.id.compareTo(c.id));
      final blocks = List<RuleBlock>.from(b.ruleBlocks)
        ..sort((a, c) => a.id.compareTo(c.id));
      final sets = List<RuleSet>.from(b.sets)
        ..sort((a, c) => a.id.compareTo(c.id));
      return {
        'contentId': b.contentId,
        'contentVersion': b.contentVersion,
        'sets': sets.map((s) => s.toJson()).toList(),
        'entities': entities.map((e) => e.toJson()).toList(),
        'ruleBlocks': blocks.map((rb) => rb.toJson()).toList(),
      };
    }).toList();

    return Sha256.hashString(jsonEncode(canonical));
  }
}
