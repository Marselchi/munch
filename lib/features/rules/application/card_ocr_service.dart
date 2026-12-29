import 'package:flutter/foundation.dart';

/// User-adjustable crop/rotation/language options passed to offline OCR.
@immutable
class CardOcrOptions {
  /// Additional clockwise 90° turns applied after EXIF orientation is baked in.
  final int quarterTurns;

  /// Normalized crop bounds (`0.0..1.0`) applied to the upright image so the
  /// user can strip off card borders and bottom cartoon artwork.
  final double cropLeft;
  final double cropTop;
  final double cropRight;
  final double cropBottom;

  /// When `false` (default), recognizes pure Russian (`rus`) so Latin glyphs
  /// do not pollute Cyrillic output. Enable for mixed EN/RU cards (`rus+eng`).
  final bool mixedEnglish;

  const CardOcrOptions({
    this.quarterTurns = 0,
    this.cropLeft = 0.12,
    this.cropTop = 0.04,
    this.cropRight = 0.88,
    this.cropBottom = 0.58,
    this.mixedEnglish = false,
  });

  String get tesseractLanguage => mixedEnglish ? 'rus+eng' : 'rus';
}

/// Parsed result returned by an offline OCR scan of a Munchkin card photo.
@immutable
class CardOcrResult {
  final String rawText;
  final String suggestedTitle;
  final String suggestedBody;

  const CardOcrResult({
    required this.rawText,
    required this.suggestedTitle,
    required this.suggestedBody,
  });

  /// Preserves Tesseract's actual line breaks faithfully (only trims stray
  /// spaces and drops empty lines) so the user can see exactly how OCR sliced
  /// the card and join or split lines in the editor.
  factory CardOcrResult.fromRawText(String raw) {
    final cleanedLines = raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();

    if (cleanedLines.isEmpty) {
      return const CardOcrResult(
        rawText: '',
        suggestedTitle: '',
        suggestedBody: '',
      );
    }

    final first = cleanedLines.first;
    final hasHeader = cleanedLines.length > 1 && first.length <= 60;
    final title = hasHeader ? first : '';
    final body = hasHeader
        ? cleanedLines.sublist(1).join('\n')
        : cleanedLines.join('\n');

    return CardOcrResult(
      rawText: cleanedLines.join('\n'),
      suggestedTitle: title,
      suggestedBody: body,
    );
  }
}

/// A suggested ability block produced only when the user opts into the
/// editor's reflow suggestion (`CardOcrSuggestions.suggest`).
@immutable
class CardOcrSection {
  final String heading;
  final String text;

  const CardOcrSection({required this.heading, required this.text});
}

/// Result of opt-in paragraph/section suggestion for raw OCR lines.
@immutable
class CardOcrSuggestion {
  final String reflowedText;
  final List<CardOcrSection> sections;

  const CardOcrSuggestion({required this.reflowedText, required this.sections});
}

/// Opt-in helper that suggests clean paragraph reflows and `Заголовок: текст`
/// splits without changing what `CardOcrResult.fromRawText` returns.
abstract final class CardOcrSuggestions {
  static final RegExp _hasWordChar = RegExp(r'[a-zA-Zа-яА-ЯёЁ0-9]');
  static final RegExp _headingLine = RegExp(
    r'^([А-ЯЁA-Z][^.!?:]{1,42}):\s*(.*)$',
  );
  static final RegExp _inlineHeadingSplit = RegExp(
    r'([.!?…]["»”)\]]*)\s+(?=[А-ЯЁA-Z][^.!?:]{1,42}:\s*\S)',
  );
  static final RegExp _startsLowercase = RegExp(r'^[а-яёa-z,;)\]]');
  static final RegExp _endsSentence = RegExp(r'[.!?…]["»”)\]]*$');

  /// Suggests reflowed paragraphs (joining narrow column wraps and ignoring
  /// spurious blank lines before lowercase continuations) and optional
  /// ability-section splits (including inline `Заголовок: текст` blocks after
  /// sentence punctuation).
  static CardOcrSuggestion suggest(String raw) {
    final lines = raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .where((line) => line.isNotEmpty && _hasWordChar.hasMatch(line))
        .expand((line) => _splitInlineHeadings(line))
        .toList();

    if (lines.isEmpty) {
      return const CardOcrSuggestion(reflowedText: '', sections: []);
    }

    final paragraphs = <String>[];
    final current = StringBuffer();

    for (final line in lines) {
      if (current.isEmpty) {
        current.write(line);
        continue;
      }

      final prev = current.toString().trimRight();
      final isNewHeading =
          _headingLine.hasMatch(line) &&
          (_endsSentence.hasMatch(prev) || !line.startsWith(_startsLowercase));
      final isBullet =
          line.startsWith('•') ||
          line.startsWith('- ') ||
          line.startsWith('— ');

      if (isNewHeading || (isBullet && _endsSentence.hasMatch(prev))) {
        paragraphs.add(prev);
        current
          ..clear()
          ..write(line);
        continue;
      }

      if (prev.endsWith('-') &&
          prev.length >= 2 &&
          RegExp(r'[а-яА-ЯёЁa-zA-Z]').hasMatch(prev[prev.length - 2]) &&
          _startsLowercase.hasMatch(line)) {
        final withoutHyphen = prev.substring(0, prev.length - 1);
        current
          ..clear()
          ..write(withoutHyphen)
          ..write(line);
      } else {
        current
          ..write(' ')
          ..write(line);
      }
    }

    if (current.isNotEmpty) {
      paragraphs.add(current.toString().trim());
    }

    final sections = <CardOcrSection>[];
    for (final p in paragraphs) {
      final m = _headingLine.firstMatch(p);
      if (m != null && m.group(2)!.trim().isNotEmpty) {
        sections.add(
          CardOcrSection(heading: m.group(1)!.trim(), text: m.group(2)!.trim()),
        );
      } else {
        sections.add(CardOcrSection(heading: '', text: p));
      }
    }

    return CardOcrSuggestion(
      reflowedText: paragraphs.join('\n\n'),
      sections: sections,
    );
  }

  static List<String> _splitInlineHeadings(String line) {
    final parts = <String>[];
    var start = 0;
    for (final m in _inlineHeadingSplit.allMatches(line)) {
      final cut = m.start + m.group(1)!.length;
      final piece = line.substring(start, cut).trim();
      if (piece.isNotEmpty) parts.add(piece);
      start = m.end;
    }
    final tail = line.substring(start).trim();
    if (tail.isNotEmpty) parts.add(tail);
    return parts;
  }
}

/// Exception thrown when offline OCR is unavailable or fails on this platform.
class CardOcrException implements Exception {
  final String message;
  const CardOcrException(this.message);

  @override
  String toString() => message;
}

/// Clean abstraction for 100% offline on-device Russian OCR.
abstract interface class CardOcrService {
  /// Extracts Russian (and optionally English) text from the local image at
  /// [imagePath] using [options].
  Future<CardOcrResult> scanImage(
    String imagePath, {
    CardOcrOptions options = const CardOcrOptions(),
  });
}
