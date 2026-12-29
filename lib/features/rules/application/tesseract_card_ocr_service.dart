import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

import 'card_ocr_service.dart';

/// 100% offline Russian card OCR powered by Tesseract4Android using bundled
/// `assets/tessdata/rus.traineddata` (and `eng.traineddata` for mixed cards).
///
/// Crucially, `tesseract_ocr` 0.6.0 passes raw files to Leptonica which ignores
/// JPEG EXIF orientation — causing Android camera photos to be read upside-down
/// or sideways! Before calling Tesseract, we invoke our native Android
/// preprocessor (`com.munchkin.munchkin_companion/ocr_preprocess`) to bake EXIF
/// rotation, apply user crop/rotation, normalize uneven lighting, and boost
/// text contrast into a lossless PNG.
class TesseractCardOcrService implements CardOcrService {
  static const MethodChannel _preprocessChannel = MethodChannel(
    'com.munchkin.munchkin_companion/ocr_preprocess',
  );

  const TesseractCardOcrService();

  /// Returns an EXIF-corrected preview image path on Android, or the original
  /// [imagePath] on other platforms.
  static Future<String> preparePreview(
    String imagePath, {
    int quarterTurns = 0,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return imagePath;
    }
    try {
      final out = await _preprocessChannel.invokeMethod<String>(
        'prepareCardImage',
        {
          'path': imagePath,
          'quarterTurns': quarterTurns,
          'cropLeft': 0.0,
          'cropTop': 0.0,
          'cropRight': 1.0,
          'cropBottom': 1.0,
          'enhance': false,
        },
      );
      return out ?? imagePath;
    } catch (_) {
      return imagePath;
    }
  }

  @override
  Future<CardOcrResult> scanImage(
    String imagePath, {
    CardOcrOptions options = const CardOcrOptions(),
  }) async {
    if (kIsWeb) {
      throw const CardOcrException(
        'Офлайн-сканирование OCR нацелено на Android. Введите текст вручную.',
      );
    }

    var preparedPath = imagePath;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final out = await _preprocessChannel.invokeMethod<String>(
          'prepareCardImage',
          {
            'path': imagePath,
            'quarterTurns': options.quarterTurns,
            'cropLeft': options.cropLeft,
            'cropTop': options.cropTop,
            'cropRight': options.cropRight,
            'cropBottom': options.cropBottom,
            'enhance': true,
          },
        );
        if (out != null && out.isNotEmpty) {
          preparedPath = out;
        }
      } catch (_) {
        // Fall back to original file if preprocessor encounters an unexpected error.
      }
    }

    try {
      final text = await TesseractOcr.extractText(
        preparedPath,
        config: OCRConfig(
          language: options.tesseractLanguage,
          engine: OCREngine.tesseract,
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
