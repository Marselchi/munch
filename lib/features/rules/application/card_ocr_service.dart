import 'package:flutter/foundation.dart';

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

  /// Normalizes stray OCR line breaks and whitespace while preserving
  /// paragraph breaks, and heuristically extracts the first short non-empty
  /// line as the card title.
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

/// Exception thrown when offline OCR is unavailable or fails on this platform.
class CardOcrException implements Exception {
  final String message;
  const CardOcrException(this.message);

  @override
  String toString() => message;
}

/// Clean abstraction for 100% offline on-device Russian OCR.
abstract interface class CardOcrService {
  /// Extracts Russian (and mixed Latin) text from the local image at [imagePath].
  Future<CardOcrResult> scanImage(String imagePath);
}
