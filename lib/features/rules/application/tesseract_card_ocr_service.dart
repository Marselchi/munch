import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

import 'card_ocr_service.dart';

/// 100% offline Russian + English card OCR powered by Tesseract4Android using
/// bundled `assets/tessdata/rus.traineddata` and `eng.traineddata`.
/// On desktop platforms where Tesseract native bindings are absent, throws a
/// friendly [CardOcrException] so the editor stays usable manually.
class TesseractCardOcrService implements CardOcrService {
  const TesseractCardOcrService();

  @override
  Future<CardOcrResult> scanImage(String imagePath) async {
    if (kIsWeb) {
      throw const CardOcrException(
        'Офлайн-сканирование OCR нацелено на Android. Введите текст вручную.',
      );
    }

    try {
      final text = await TesseractOcr.extractText(
        imagePath,
        config: OCRConfig(
          language: 'rus+eng',
          engine: OCREngine.tesseract,
          options: const {TesseractConfig.preserveInterwordSpaces: '1'},
        ),
      );
      return CardOcrResult.fromRawText(text);
    } on MissingPluginException {
      throw const CardOcrException(
        'Офлайн OCR (Tesseract) недоступен на этой платформе — используйте Android или введите текст вручную.',
      );
    } on PlatformException catch (e) {
      throw CardOcrException(
        'Не удалось распознать текст с фото: ${e.message ?? e.code}',
      );
    } catch (e) {
      throw CardOcrException('Ошибка распознавания текста: $e');
    }
  }
}

final cardOcrServiceProvider = Provider<CardOcrService>((ref) {
  return const TesseractCardOcrService();
});
