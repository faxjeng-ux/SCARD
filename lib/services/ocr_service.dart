import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class OcrLineItem {
  final String text;
  final double height;
  final double top;

  OcrLineItem({
    required this.text,
    required this.height,
    required this.top,
  });
}

class OcrService {
  // 雙引擎交叉辨識：chinese 負責繁簡中＋英文，latin 負責英越文聲調字元
  final TextRecognizer _chineseRecognizer =
      TextRecognizer(script: TextRecognitionScript.chinese);
  final TextRecognizer _latinRecognizer =
      TextRecognizer(script: TextRecognitionScript.latin);
  final BarcodeScanner _barcodeScanner = BarcodeScanner(
    formats: [BarcodeFormat.qrCode],
  );

  static final _vietnameseDiacriticRegex = RegExp(
    r'[ăâđêôơưĂÂĐÊÔƠƯàáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩịòóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ]',
  );
  static final _cjkRegex = RegExp(r'[\u4e00-\u9fff]');

  Future<({String rawText, List<OcrLineItem> lines})> recognizeImage(
    String imagePath,
  ) async {
    final inputImage = InputImage.fromFilePath(imagePath);

    final cjkResult = await _chineseRecognizer.processImage(inputImage);
    final latinResult = await _latinRecognizer.processImage(inputImage);

    final cjkLines = _extractLines(cjkResult);
    final latinLines = _extractLines(latinResult);

    // 若其中一方為空則直接回傳另一方
    if (cjkLines.isEmpty) {
      return (rawText: latinResult.text, lines: latinLines);
    }
    if (latinLines.isEmpty) {
      return (rawText: cjkResult.text, lines: cjkLines);
    }

    // 依垂直座標 (top) 比對融合：
    // 1. 含漢字行優先採用 chinese 模型
    // 2. 不含漢字且 latin 版含有越文聲調或較完整英文字元時，採用 latin 模型
    final merged = <OcrLineItem>[];
    final usedLatin = List<bool>.filled(latinLines.length, false);

    for (final cLine in cjkLines) {
      final hasCjk = _cjkRegex.hasMatch(cLine.text);
      OcrLineItem? bestLatin;
      int bestIdx = -1;
      double bestDist = 99999;

      for (int i = 0; i < latinLines.length; i++) {
        if (usedLatin[i]) continue;
        final dist = (latinLines[i].top - cLine.top).abs();
        final threshold = (cLine.height * 0.7).clamp(10.0, 40.0);
        if (dist <= threshold && dist < bestDist) {
          bestDist = dist;
          bestLatin = latinLines[i];
          bestIdx = i;
        }
      }

      if (bestLatin != null) {
        usedLatin[bestIdx] = true;
        if (hasCjk) {
          merged.add(cLine);
        } else if (_vietnameseDiacriticRegex.hasMatch(bestLatin.text) ||
            bestLatin.text.length >= cLine.text.length) {
          merged.add(bestLatin);
        } else {
          merged.add(cLine);
        }
      } else {
        merged.add(cLine);
      }
    }

    for (int i = 0; i < latinLines.length; i++) {
      if (!usedLatin[i]) {
        merged.add(latinLines[i]);
      }
    }

    merged.sort((a, b) => a.top.compareTo(b.top));
    final combinedRaw = merged.map((e) => e.text).join('\n');
    return (rawText: combinedRaw, lines: merged);
  }

  /// 掃描圖片中的 vCard QR Code
  Future<String?> scanQrCodeFromImage(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final barcodes = await _barcodeScanner.processImage(inputImage);
    for (final b in barcodes) {
      final raw = b.rawValue;
      if (raw != null && raw.trim().isNotEmpty) {
        return raw.trim();
      }
    }
    return null;
  }

  List<OcrLineItem> _extractLines(RecognizedText recognized) {
    final lines = <OcrLineItem>[];
    for (final block in recognized.blocks) {
      for (final line in block.lines) {
        final cleaned = line.text.trim();
        if (cleaned.isEmpty) continue;
        lines.add(
          OcrLineItem(
            text: cleaned,
            height: line.boundingBox.height,
            top: line.boundingBox.top,
          ),
        );
      }
    }
    lines.sort((a, b) => a.top.compareTo(b.top));
    return lines;
  }

  Future<void> dispose() async {
    await _chineseRecognizer.close();
    await _latinRecognizer.close();
    await _barcodeScanner.close();
  }
}
