import 'dart:io';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/business_card.dart';
import '../services/card_parser.dart';
import '../services/ocr_service.dart';
import '../services/security_service.dart';
import '../services/vcard_service.dart';
import 'batch_review_screen.dart';
import 'card_detail_screen.dart';

class ScanTabScreen extends StatefulWidget {
  final VoidCallback onCardsUpdated;

  const ScanTabScreen({super.key, required this.onCardsUpdated});

  @override
  State<ScanTabScreen> createState() => _ScanTabScreenState();
}

class _ScanTabScreenState extends State<ScanTabScreen> {
  final _ocrService = OcrService();
  final _imagePicker = ImagePicker();
  final _security = SecurityService.instance;
  bool _isProcessing = false;
  String _progressText = '';

  @override
  void dispose() {
    _ocrService.dispose();
    super.dispose();
  }

  Future<String> _saveImageLocally(String rawPath, {XFile? xFile}) async {
    final appDir = await getApplicationDocumentsDirectory();
    final cardsDir = Directory(p.join(appDir.path, 'cards'));
    if (!await cardsDir.exists()) await cardsDir.create(recursive: true);
    final destPath = p.join(
      cardsDir.path,
      'card_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    if (xFile != null) {
      await File(destPath).writeAsBytes(await xFile.readAsBytes());
      return destPath;
    }
    await File(rawPath.replaceFirst('file://', '')).copy(destPath);
    return destPath;
  }

  Future<BusinessCard> _recognizeOrFallback(String savedPath) async {
    final owner = '${_security.employeeName} (${_security.employeePlant})';
    try {
      final ocrResult = await _ocrService.recognizeImage(savedPath);
      return CardParser.parse(
        rawText: ocrResult.rawText,
        lines: ocrResult.lines,
        imagePath: savedPath,
      ).copyWith(
        scope: BusinessCard.scopeCompany,
        groupName: _security.employeePlant,
        ownerName: owner,
      );
    } catch (e) {
      return BusinessCard(
        scope: BusinessCard.scopeCompany,
        groupName: _security.employeePlant,
        ownerName: owner,
        imagePath: savedPath,
        notes: 'OCR 辨識提示：$e',
      );
    }
  }

  Future<void> _scanSingleCard() async {
    try {
      final pics = await CunningDocumentScanner.getPictures(
        noOfPages: 1,
        isGalleryImportAllowed: true,
      );
      if (pics != null && pics.isNotEmpty) {
        await _processSingleImage(rawPath: pics.first);
        return;
      }
    } catch (_) {
      final photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (photo != null) {
        await _processSingleImage(rawPath: photo.path, xFile: photo);
      }
    }
  }

  Future<void> _scanBatchCards() async {
    final collected = <({String rawPath, XFile? xFile})>[];
    bool keepGoing = true;

    while (keepGoing && mounted) {
      try {
        final pics = await CunningDocumentScanner.getPictures(
          noOfPages: 1,
          isGalleryImportAllowed: true,
        );
        if (pics != null && pics.isNotEmpty) {
          for (final path in pics) {
            collected.add((rawPath: path, xFile: null));
          }
        } else {
          break;
        }
      } catch (_) {
        final photo = await _imagePicker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 85,
        );
        if (photo != null) {
          collected.add((rawPath: photo.path, xFile: photo));
        } else {
          break;
        }
      }

      if (!mounted) break;
      final next = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text('已拍攝 ${collected.length} 張名片'),
          content: const Text('是否繼續拍攝下一張名片？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('結束並開始辨識 (${collected.length} 張)'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('繼續拍下一張'),
            ),
          ],
        ),
      );
      keepGoing = next == true;
    }

    if (collected.isNotEmpty && mounted) {
      await _processBatchImages(collected);
    }
  }

  Future<void> _pickSingleFromGallery() async {
    final picked = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (picked != null) {
      await _processSingleImage(rawPath: picked.path, xFile: picked);
    }
  }

  Future<void> _pickBatchFromGallery() async {
    final pickedList = await _imagePicker.pickMultiImage(
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (pickedList.isNotEmpty) {
      await _processBatchImages(
        pickedList.map((xf) => (rawPath: xf.path, xFile: xf)).toList(),
      );
    }
  }

  Future<void> _scanQrToImport() async {
    final picked = await _imagePicker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (picked == null) return;
    setState(() {
      _isProcessing = true;
      _progressText = '正在解析 QR Code 名片...';
    });
    try {
      final savedPath = await _saveImageLocally(picked.path, xFile: picked);
      final rawQr = await _ocrService.scanQrCodeFromImage(savedPath);
      if (rawQr == null || !rawQr.toUpperCase().contains('BEGIN:VCARD')) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('未偵測到標準名片 QR Code')),
          );
        }
        return;
      }
      final parsed = VCardService.parseVCards(rawQr);
      if (parsed.isEmpty || !mounted) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => CardDetailScreen(card: parsed.first, isNew: true),
        ),
      );
      if (saved == true) widget.onCardsUpdated();
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _progressText = '';
        });
      }
    }
  }

  Future<void> _processSingleImage({
    required String rawPath,
    XFile? xFile,
  }) async {
    setState(() {
      _isProcessing = true;
      _progressText = '正在執行四語離線 OCR 辨識...';
    });
    try {
      final savedPath = await _saveImageLocally(rawPath, xFile: xFile);
      final parsedCard = await _recognizeOrFallback(savedPath);
      if (!mounted) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => CardDetailScreen(card: parsedCard, isNew: true),
        ),
      );
      if (saved == true) widget.onCardsUpdated();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('讀取照片失敗：$e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _progressText = '';
        });
      }
    }
  }

  Future<void> _processBatchImages(
    List<({String rawPath, XFile? xFile})> inputs,
  ) async {
    setState(() {
      _isProcessing = true;
      _progressText = '準備批次辨識 ${inputs.length} 張名片...';
    });
    final results = <BusinessCard>[];
    try {
      for (int i = 0; i < inputs.length; i++) {
        if (mounted) {
          setState(() {
            _progressText = '正在四語離線辨識第 ${i + 1} / ${inputs.length} 張名片...';
          });
        }
        final savedPath = await _saveImageLocally(
          inputs[i].rawPath,
          xFile: inputs[i].xFile,
        );
        results.add(await _recognizeOrFallback(savedPath));
      }
      if (!mounted || results.isEmpty) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => BatchReviewScreen(cards: results),
        ),
      );
      if (saved == true) widget.onCardsUpdated();
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _progressText = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('掃描名片（四語離線）')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_isProcessing) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(
              _progressText,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
          ],
          _actionCard(
            icon: Icons.document_scanner_outlined,
            title: '單張拍照掃描',
            subtitle: '自動偵測四邊裁切 · 支援繁/簡/英/越文',
            primary: true,
            onTap: _isProcessing ? null : _scanSingleCard,
          ),
          _actionCard(
            icon: Icons.burst_mode_outlined,
            title: '連續批次拍攝',
            subtitle: '每拍完一張自動接續下一張，展場掃描最省時',
            onTap: _isProcessing ? null : _scanBatchCards,
          ),
          _actionCard(
            icon: Icons.photo_outlined,
            title: '從相簿選取單張照片',
            subtitle: '自動調整解析度並進行四語 OCR 解析',
            onTap: _isProcessing ? null : _pickSingleFromGallery,
          ),
          _actionCard(
            icon: Icons.collections_outlined,
            title: '從相簿批次多選照片',
            subtitle: '一次挑選多張名片相片整批建檔',
            onTap: _isProcessing ? null : _pickBatchFromGallery,
          ),
          _actionCard(
            icon: Icons.qr_code_scanner,
            title: '掃描名片 QR Code 匯入',
            subtitle: '掃描同事或客戶的數位名片 QR Code',
            onTap: _isProcessing ? null : _scanQrToImport,
          ),
        ],
      ),
    );
  }

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
    bool primary = false,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: primary
              ? Theme.of(context).colorScheme.primary
              : Colors.grey.shade300,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: primary
              ? Theme.of(context).colorScheme.primary
              : const Color(0xFFE6EEF8),
          child: Icon(
            icon,
            color: primary ? Colors.white : const Color(0xFF0D2B4E),
          ),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.5)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
