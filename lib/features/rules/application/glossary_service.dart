import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/static_glossary_spans.g.dart';
import '../domain/rules_glossary.dart';
import 'glossary_data.dart';

class TextSpanItem {
  final String text;
  final RuleTerm? matchedTerm;
  final String? linkedEntityId;
  final String? linkedRuleBlockId;

  const TextSpanItem.text(this.text)
    : matchedTerm = null,
      linkedEntityId = null,
      linkedRuleBlockId = null;

  const TextSpanItem.term(this.text, this.matchedTerm)
    : linkedEntityId = null,
      linkedRuleBlockId = null;

  const TextSpanItem.entity(this.text, this.linkedEntityId)
    : matchedTerm = null,
      linkedRuleBlockId = null;

  const TextSpanItem.ruleBlock(this.text, this.linkedRuleBlockId)
    : matchedTerm = null,
      linkedEntityId = null;

  bool get isTerm => matchedTerm != null;
  bool get isEntity => linkedEntityId != null;
  bool get isRuleBlock => linkedRuleBlockId != null;
  bool get isLink => isTerm || isEntity || isRuleBlock;
}

class GlossaryService {
  /// Matches explicit inline smart links:
  /// - `[[Текст|term_id]]` -> glossary term link
  /// - `[[Текст|entity:card_id]]` -> direct card link
  /// - `[[Текст|block:rule_block_id]]` -> direct rule article link
  static final RegExp _explicitLinkRegex = RegExp(
    r'\[\[([^\]|]+)\|([^\]]+)\]\]',
  );

  final Map<String, RuleTerm> _termsById = {};
  final Map<String, RuleTerm> _aliasMap = {};
  List<String> _sortedAliases = [];

  GlossaryService({List<RuleTerm> initialTerms = const []}) {
    registerTerms(initialTerms);
  }

  /// Removes explicit `[[label|target]]` smart-link markup for search indexing
  /// and plain-text previews.
  static String stripMarkup(String rawText) {
    if (!rawText.contains('[[')) return rawText;
    return rawText.replaceAllMapped(
      _explicitLinkRegex,
      (m) => m.group(1) ?? '',
    );
  }

  /// Formats an explicit inline smart-link marker.
  static String formatTermLink(String label, String termId) =>
      '[[$label|$termId]]';

  /// Formats an explicit inline link to a rule card (`RuleEntity`).
  static String formatEntityLink(String label, String entityId) =>
      '[[$label|entity:$entityId]]';

  /// Formats an explicit inline link to a rule article (`RuleBlock`).
  static String formatRuleBlockLink(String label, String ruleBlockId) =>
      '[[$label|block:$ruleBlockId]]';

  void registerTerm(RuleTerm term) {
    _termsById[term.id] = term;
    final primary = term.term.trim().toLowerCase();
    if (term.id != 'term_power') {
      _aliasMap[primary] = term;
    }

    for (final a in term.aliases) {
      final norm = a.trim().toLowerCase();
      if (norm.isNotEmpty) {
        _aliasMap[norm] = term;
      }
    }

    _sortAliases();
  }

  void registerTerms(Iterable<RuleTerm> terms) {
    for (final t in terms) {
      _termsById[t.id] = t;
      final primary = t.term.trim().toLowerCase();
      if (t.id != 'term_power') {
        _aliasMap[primary] = t;
      }
      for (final a in t.aliases) {
        final norm = a.trim().toLowerCase();
        if (norm.isNotEmpty) {
          _aliasMap[norm] = t;
        }
      }
    }
    _sortAliases();
  }

  void _sortAliases() {
    // Sort longer phrases first so that "Усилитель шмоток" matches before "Шмотка"
    _sortedAliases = _aliasMap.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
  }

  RuleTerm? getTermById(String id) => _termsById[id];

  // Conservative Russian stems aligned with tool/generate_glossary_spans.py
  // (intentionally excludes ambiguous stems like 'класс', 'печат', 'древн').
  static const Map<String, String> _stemToTermId = {
    'непотребств': 'term_bad_stuff',
    'уровн': 'term_level',
    'шмотк': 'term_item',
    'монстр': 'term_monster',
    'проклят': 'term_curse',
    'смыв': 'term_runaway',
    'наемник': 'term_hireling',
    'наёмник': 'term_hireling',
    'скакун': 'term_steed',
    'подземел': 'term_dungeon',
    'портал': 'term_portal',
    'сивучат': 'term_seal',
    'катастроф': 'term_disaster',
    'моджо': 'term_mojo',
    'безуми': 'term_madness',
    'акцент': 'term_accent',
    'корабл': 'term_ship',
    'стил': 'term_style',
    'фракци': 'term_faction',
    'элитн': 'term_elite',
    'легендарн': 'term_legendary',
    'щедрост': 'term_charity',
    'сокровищ': 'term_treasure',
    'лазер': 'term_laser',
  };

  RuleTerm? findTermByWord(String word) {
    final norm = word.trim().toLowerCase();
    if (_aliasMap.containsKey(norm)) {
      return _aliasMap[norm];
    }
    for (final entry in _stemToTermId.entries) {
      if (norm.startsWith(entry.key)) {
        return _termsById[entry.value];
      }
    }
    return null;
  }

  List<RuleTerm> get allTerms => _termsById.values.toList();

  /// Tokenizes [rawText] into plain text spans, glossary term links,
  /// explicit card links, and explicit rule article links.
  ///
  /// 1. Explicit `[[label|term_id]]` / `[[label|entity:id]]` / `[[label|block:id]]`
  ///    markers are parsed first so smart links always survive edits and LAN sync.
  /// 2. Plain text without explicit markers uses the precomputed static index
  ///    (O(1) lookup) when available.
  /// 3. Edited or unindexed segments fall back to deterministic dynamic alias +
  ///    conservative stem matching.
  List<TextSpanItem> parseText(String rawText) {
    if (rawText.isEmpty) {
      return [const TextSpanItem.text('')];
    }

    if (rawText.contains('[[')) {
      return _parseWithExplicitLinks(rawText);
    }

    // 1. Static precomputed spans (zero CPU cost, deterministic on all devices)
    final staticSpans = StaticGlossarySpans.spansByText[rawText];
    if (staticSpans != null) {
      return _buildSpansFromStatic(rawText, staticSpans);
    }

    // 2. Dynamic parsing fallback
    return _dynamicParseText(rawText);
  }

  List<TextSpanItem> _parseWithExplicitLinks(String rawText) {
    final result = <TextSpanItem>[];
    var cursor = 0;

    for (final m in _explicitLinkRegex.allMatches(rawText)) {
      if (m.start > cursor) {
        final segment = rawText.substring(cursor, m.start);
        result.addAll(_dynamicParseText(segment));
      }

      final label = (m.group(1) ?? '').trim();
      final target = (m.group(2) ?? '').trim();
      if (target.startsWith('entity:')) {
        final entityId = target.substring('entity:'.length).trim();
        if (entityId.isNotEmpty && label.isNotEmpty) {
          result.add(TextSpanItem.entity(label, entityId));
        } else {
          result.add(TextSpanItem.text(label));
        }
      } else if (target.startsWith('block:')) {
        final ruleBlockId = target.substring('block:'.length).trim();
        if (ruleBlockId.isNotEmpty && label.isNotEmpty) {
          result.add(TextSpanItem.ruleBlock(label, ruleBlockId));
        } else {
          result.add(TextSpanItem.text(label));
        }
      } else {
        final term = _termsById[target];
        if (term != null && label.isNotEmpty) {
          result.add(TextSpanItem.term(label, term));
        } else {
          result.add(TextSpanItem.text(label));
        }
      }
      cursor = m.end;
    }

    if (cursor < rawText.length) {
      result.addAll(_dynamicParseText(rawText.substring(cursor)));
    }

    return result.isEmpty ? [const TextSpanItem.text('')] : result;
  }

  List<TextSpanItem> _buildSpansFromStatic(
    String rawText,
    List<StaticSpan> staticSpans,
  ) {
    if (staticSpans.isEmpty) {
      return [TextSpanItem.text(rawText)];
    }

    final result = <TextSpanItem>[];
    int current = 0;

    for (final span in staticSpans) {
      if (span.start < current ||
          span.end > rawText.length ||
          span.start >= span.end) {
        return _dynamicParseText(rawText);
      }

      if (span.start > current) {
        result.add(TextSpanItem.text(rawText.substring(current, span.start)));
      }
      final term = _termsById[span.termId];
      final matchedText = rawText.substring(span.start, span.end);
      if (term != null) {
        result.add(TextSpanItem.term(matchedText, term));
      } else {
        result.add(TextSpanItem.text(matchedText));
      }
      current = span.end;
    }

    if (current < rawText.length) {
      result.add(TextSpanItem.text(rawText.substring(current)));
    }

    return result;
  }

  static final RegExp _wordRegex = RegExp(r'[a-zA-Zа-яА-ЯёЁ0-9_-]+');

  List<TextSpanItem> _dynamicParseText(String rawText) {
    if (rawText.isEmpty || _sortedAliases.isEmpty) {
      return rawText.isEmpty ? const [] : [TextSpanItem.text(rawText)];
    }

    final lower = rawText.toLowerCase();
    final matches = <TermMatchSpan>[];

    // 1. Exact alias matches (longer phrases first)
    for (final alias in _sortedAliases) {
      int searchStart = 0;
      while (searchStart < lower.length) {
        final found = lower.indexOf(alias, searchStart);
        if (found == -1) break;

        final foundEnd = found + alias.length;

        final isStartBoundary = (found == 0) || !_isWordChar(lower[found - 1]);
        final isEndBoundary =
            (foundEnd >= lower.length) || !_isWordChar(lower[foundEnd]);

        if (isStartBoundary && isEndBoundary) {
          final collides = matches.any(
            (m) =>
                (found >= m.start && found < m.end) ||
                (foundEnd > m.start && foundEnd <= m.end),
          );

          if (!collides) {
            matches.add(
              TermMatchSpan(
                start: found,
                end: foundEnd,
                matchedText: rawText.substring(found, foundEnd),
                term: _aliasMap[alias]!,
              ),
            );
          }
        }

        searchStart = found + 1;
      }
    }

    // 2. Conservative stem matches for inflected Russian words not already covered
    final sortedStems = _stemToTermId.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));
    for (final w in _wordRegex.allMatches(rawText)) {
      final covered = matches.any((m) => w.start >= m.start && w.end <= m.end);
      if (covered) continue;
      final wordLower = w.group(0)!.toLowerCase();
      for (final stemEntry in sortedStems) {
        if (wordLower.startsWith(stemEntry.key)) {
          final term = _termsById[stemEntry.value];
          if (term != null) {
            matches.add(
              TermMatchSpan(
                start: w.start,
                end: w.end,
                matchedText: w.group(0)!,
                term: term,
              ),
            );
          }
          break;
        }
      }
    }

    if (matches.isEmpty) {
      return [TextSpanItem.text(rawText)];
    }

    matches.sort((a, b) => a.start.compareTo(b.start));

    final result = <TextSpanItem>[];
    int current = 0;

    for (final match in matches) {
      if (match.start < current) continue;
      if (match.start > current) {
        result.add(TextSpanItem.text(rawText.substring(current, match.start)));
      }
      result.add(TextSpanItem.term(match.matchedText, match.term));
      current = match.end;
    }

    if (current < rawText.length) {
      result.add(TextSpanItem.text(rawText.substring(current)));
    }

    return result;
  }

  static bool _isWordChar(String char) {
    if (char.isEmpty) return false;
    final code = char.codeUnitAt(0);
    return (code >= 48 && code <= 57) ||
        (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        (code >= 0x0400 && code <= 0x04FF);
  }
}

final glossaryServiceProvider = Provider<GlossaryService>((ref) {
  return GlossaryService(initialTerms: GlossaryData.allTerms);
});
