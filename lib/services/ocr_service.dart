import 'dart:ui' show Rect;
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class OcrLineItem {
  final String text;
  final double height;
  final double top;
  final double left;
  final double right;

  OcrLineItem({
    required this.text,
    required this.height,
    required this.top,
    this.left = 0.0,
    this.right = 0.0,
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

    if (cjkLines.isEmpty) {
      return (rawText: latinResult.text, lines: latinLines);
    }
    if (latinLines.isEmpty) {
      return (rawText: cjkResult.text, lines: cjkLines);
    }

    // 依垂直座標 (top) 與水平區間 (left/right) 雙軸比對融合：
    // 1. 同一橫列若左右相距過遠（例如左欄姓名、右欄公司），不合併，各自保留
    // 2. 同區塊含漢字行優先採用 chinese 模型；非漢字行若有越文聲調或較完整則採 latin
    final merged = <OcrLineItem>[];
    final usedLatin = List<bool>.filled(latinLines.length, false);

    for (final cLine in cjkLines) {
      final hasCjk = _cjkRegex.hasMatch(cLine.text);
      OcrLineItem? bestLatin;
      int bestIdx = -1;
      double bestScore = 99999;

      for (int i = 0; i < latinLines.length; i++) {
        if (usedLatin[i]) continue;
        final lLine = latinLines[i];
        final vDist = (lLine.top - cLine.top).abs();
        final vThreshold = (cLine.height * 0.7).clamp(10.0, 40.0);
        if (vDist > vThreshold) continue;

        if (!_hasHorizontalMatch(cLine, lLine)) continue;

        final hGap = _horizontalGap(cLine, lLine);
        final score = vDist + hGap * 0.25;
        if (score < bestScore) {
          bestScore = score;
          bestLatin = lLine;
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

    // 先依垂直位置分列，同列再由左至右排序
    merged.sort((a, b) {
      final dy = (a.top - b.top).abs();
      final rowTol = ((a.height + b.height) * 0.35).clamp(8.0, 24.0);
      if (dy <= rowTol) {
        return a.left.compareTo(b.left);
      }
      return a.top.compareTo(b.top);
    });

    final combinedRaw = merged.map((e) => e.text).join('\n');
    return (rawText: combinedRaw, lines: merged);
  }

  bool _hasHorizontalMatch(OcrLineItem a, OcrLineItem b) {
    // 若無有效寬度資訊則退回垂直比對
    if (a.right <= a.left || b.right <= b.left) return true;
    final overlap =
        (a.right < b.right ? a.right : b.right) - (a.left > b.left ? a.left : b.left);
    if (overlap > 0) return true;
    final gap = _horizontalGap(a, b);
    final maxGap = (a.height * 1.2).clamp(12.0, 48.0);
    return gap <= maxGap;
  }

  double _horizontalGap(OcrLineItem a, OcrLineItem b) {
    if (a.right < b.left) return b.left - a.right;
    if (b.right < a.left) return a.left - b.right;
    return 0.0;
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
        final Rect box = line.boundingBox;
        lines.add(
          OcrLineItem(
            text: cleaned,
            height: box.height,
            top: box.top,
            left: box.left,
            right: box.right,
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
