import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/importer.dart';
import '../data/pack_registry.dart';
import '../data/rules_overrides_store.dart';
import '../domain/rules_entities.dart';
import '../domain/rules_overrides.dart';
import 'search_index.dart';
import 'search_service.dart';

class RulesState {
  final List<RulesBundle> baseBundles;
  final List<RulesBundle> bundles;
  final RulesOverrides overrides;
  final String rulesHash;
  final SearchIndex index;
  final SearchService service;
  final String activeQuery;
  final SearchResultGroup searchResults;
  final bool isLoading;

  const RulesState({
    this.baseBundles = const [],
    required this.bundles,
    this.overrides = RulesOverrides.empty,
    this.rulesHash = '',
    required this.index,
    required this.service,
    this.activeQuery = '',
    this.searchResults = const SearchResultGroup(),
    this.isLoading = false,
  });

  RulesState copyWith({
    List<RulesBundle>? baseBundles,
    List<RulesBundle>? bundles,
    RulesOverrides? overrides,
    String? rulesHash,
    SearchIndex? index,
    SearchService? service,
    String? activeQuery,
    SearchResultGroup? searchResults,
    bool? isLoading,
  }) {
    return RulesState(
      baseBundles: baseBundles ?? this.baseBundles,
      bundles: bundles ?? this.bundles,
      overrides: overrides ?? this.overrides,
      rulesHash: rulesHash ?? this.rulesHash,
      index: index ?? this.index,
      service: service ?? this.service,
      activeQuery: activeQuery ?? this.activeQuery,
      searchResults: searchResults ?? this.searchResults,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class RulesNotifier extends Notifier<RulesState> {
  @override
  RulesState build() {
    Future.microtask(() => loadRules());
    final emptyIndex = SearchIndex.build(const []);
    return RulesState(
      bundles: const [],
      index: emptyIndex,
      service: SearchService(index: emptyIndex),
      isLoading: true,
    );
  }

  RulesState _buildMergedState(
    List<RulesBundle> baseBundles,
    RulesOverrides overrides, {
    String? activeQuery,
  }) {
    final merged = RulesOverrides.applyToBundles(baseBundles, overrides);
    final hash = RulesOverrides.computeBundlesHash(merged);
    final index = SearchIndex.build(merged);
    final service = SearchService(index: index);
    final query = activeQuery ?? state.activeQuery;
    final results = query.trim().isNotEmpty
        ? service.search(query)
        : const SearchResultGroup();

    return RulesState(
      baseBundles: baseBundles,
      bundles: merged,
      overrides: overrides,
      rulesHash: hash,
      index: index,
      service: service,
      activeQuery: query,
      searchResults: results,
      isLoading: false,
    );
  }

  Future<void> loadRules() async {
    state = state.copyWith(isLoading: true);
    final baseBundles = await PackRegistry.loadAllBundles();
    final overrides = await RulesOverridesStore.load();
    state = _buildMergedState(baseBundles, overrides);
  }

  void search(String query) {
    if (query.trim().isEmpty) {
      state = state.copyWith(
        activeQuery: '',
        searchResults: const SearchResultGroup(),
      );
      return;
    }

    final results = state.service.search(query);
    state = state.copyWith(activeQuery: query, searchResults: results);
  }

  Future<RulesState> saveEntity(RuleEntity entity) async {
    final nextOverrides = state.overrides.upsertEntity(entity);
    await RulesOverridesStore.save(nextOverrides);
    state = _buildMergedState(state.baseBundles, nextOverrides);
    return state;
  }

  Future<RulesState> resetEntity(String entityId) async {
    final nextOverrides = state.overrides.removeEntity(entityId);
    await RulesOverridesStore.save(nextOverrides);
    state = _buildMergedState(state.baseBundles, nextOverrides);
    return state;
  }

  Future<RulesState> saveRuleBlock(RuleBlock block) async {
    final nextOverrides = state.overrides.upsertRuleBlock(block);
    await RulesOverridesStore.save(nextOverrides);
    state = _buildMergedState(state.baseBundles, nextOverrides);
    return state;
  }

  Future<RulesState> resetAllOverrides() async {
    await RulesOverridesStore.clear();
    state = _buildMergedState(state.baseBundles, RulesOverrides.empty);
    return state;
  }

  /// Applies authoritative card overrides received from the session host and
  /// persists them locally so future joins start with the matching hash.
  Future<RulesState> applySyncedOverrides(
    RulesOverrides remoteOverrides,
  ) async {
    await RulesOverridesStore.save(remoteOverrides);
    final next = _buildMergedState(state.baseBundles, remoteOverrides);
    state = next;
    return next;
  }

  Future<void> importPack(String jsonString) async {
    await RulesImporter.importPackJson(jsonString);
    await loadRules();
  }

  Future<void> removePack(String contentId) async {
    await PackRegistry.removeImportedPack(contentId);
    await loadRules();
  }
}

final rulesProvider = NotifierProvider<RulesNotifier, RulesState>(
  RulesNotifier.new,
);

/// List of all classes, races, and cards available across installed rule packs
/// (including edited/custom cards).
final allRuleEntitiesProvider = Provider<List<RuleEntity>>((ref) {
  final bundles = ref.watch(rulesProvider.select((s) => s.bundles));
  final entities = <RuleEntity>[];
  for (final b in bundles) {
    entities.addAll(b.entities);
  }
  return entities;
});

final rulesHashProvider = Provider<String>((ref) {
  return ref.watch(rulesProvider.select((s) => s.rulesHash));
});

final rulesOverridesProvider = Provider<RulesOverrides>((ref) {
  return ref.watch(rulesProvider.select((s) => s.overrides));
});

final ruleEntityByIdProvider = Provider.family<RuleEntity?, String>((ref, id) {
  final entities = ref.watch(allRuleEntitiesProvider);
  for (final e in entities) {
    if (e.id == id) return e;
  }
  return null;
});
