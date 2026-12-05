import 'dart:io';
import 'dart:ui' as ui;
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../models/business_card.dart';
import '../services/security_service.dart';
import '../services/vcard_service.dart';
import 'settings_screen.dart';

class MyQrScreen extends StatefulWidget {
  final BusinessCard? customCard;
  const MyQrScreen({super.key, this.customCard});

  @override
  State<MyQrScreen> createState() => _MyQrScreenState();
}

class _MyQrScreenState extends State<MyQrScreen> {
  final GlobalKey _templateKey = GlobalKey();
  bool _useTemplateMode = true;

  bool get _isPersonal => widget.customCard == null;

  Future<void> _uploadMyCardPhoto({required bool fromCamera}) async {
    String? sourcePath;
    XFile? xFile;

    if (fromCamera) {
      try {
        final pics = await CunningDocumentScanner.getPictures(
          noOfPages: 1,
          isGalleryImportAllowed: true,
        );
        if (pics != null && pics.isNotEmpty) {
          sourcePath = pics.first.replaceFirst('file://', '');
        }
      } catch (_) {
        xFile = await ImagePicker().pickImage(
          source: ImageSource.camera,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 85,
        );
      }
    } else {
      xFile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
    }

    if (sourcePath == null && xFile == null) return;
    final appDir = await getApplicationDocumentsDirectory();
    final dest = p.join(
      appDir.path,
      'my_card_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    if (xFile != null) {
      await File(dest).writeAsBytes(await xFile.readAsBytes());
    } else if (sourcePath != null) {
      await File(sourcePath).copy(dest);
    }

    await SecurityService.instance.saveMyCardImage(dest);
    if (mounted) {
      setState(() => _useTemplateMode = false);
    }
  }

  Future<void> _exportTemplateImage(BusinessCard card) async {
    try {
      final boundary = _templateKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final tempDir = await getTemporaryDirectory();
      final out = File(p.join(tempDir.path, 'swico_my_card.png'));
      await out.writeAsBytes(byteData.buffer.asUint8List());

      await Share.shareXFiles(
        [XFile(out.path, mimeType: 'image/png')],
        text: card.toLineShareText(),
        subject: '${card.name} 的 SWICO 數位名片',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('匯出名片圖片失敗：$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final card =
        widget.customCard ?? SecurityService.instance.buildMyPersonalCard();
    final vcardData = card.toVCard();
    final hasUploadedImg =
        card.imagePath.isNotEmpty && File(card.imagePath).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isPersonal ? '我的 SWICO 名片' : '名片 QR Code'),
        actions: [
          if (_isPersonal)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: '編輯個人資料',
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
                if (mounted) setState(() {});
              },
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            if (_isPersonal) ...[
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      label: Text('SWICO 數位範本'),
                      icon: Icon(Icons.badge_outlined),
                    ),
                    ButtonSegment(
                      value: false,
                      label: Text('實體名片照片'),
                      icon: Icon(Icons.photo_outlined),
                    ),
                  ],
                  selected: {_useTemplateMode},
                  onSelectionChanged: (s) =>
                      setState(() => _useTemplateMode = s.first),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (_useTemplateMode || !_isPersonal)
              RepaintBoundary(
                key: _templateKey,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D2B4E),
                    borderRadius: BorderRadius.circular(14),
                    border: const Border(
                      bottom: BorderSide(color: Color(0xFFF59E0B), width: 5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '崇瑋工業 SWICO',
                              style: TextStyle(
                                color: Color(0xFFF59E0B),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              card.name.isEmpty ? 'SWICO 同仁' : card.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (card.title.isNotEmpty)
                              Text(
                                card.title,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                            const SizedBox(height: 8),
                            if (card.groupName.isNotEmpty)
                              Text(
                                card.groupName,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            if (card.mobile.isNotEmpty)
                              Text(
                                card.mobile,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                ),
                              ),
                            if (card.email.isNotEmpty)
                              Text(
                                card.email,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: QrImageView(
                          data: vcardData,
                          version: QrVersions.auto,
                          size: 108,
                          backgroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              if (hasUploadedImg)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(
                    File(card.imagePath),
                    height: 220,
                    fit: BoxFit.contain,
                  ),
                )
              else
                Container(
                  height: 180,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: const Center(
                    child: Text('尚未上傳實體名片，請點擊下方按鈕拍攝或匯入'),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _uploadMyCardPhoto(fromCamera: true),
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('拍照自動裁切'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _uploadMyCardPhoto(fromCamera: false),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('相簿上傳'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            if (_useTemplateMode || !_isPersonal)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    foregroundColor: const Color(0xFF0D2B4E),
                  ),
                  onPressed: () => _exportTemplateImage(card),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('匯出數位名片圖 (.png) 傳送至 LINE'),
                ),
              ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => VCardService.exportAndShare(card),
                icon: const Icon(Icons.share_outlined),
                label: const Text('傳送 .vcf 聯絡人檔案至 LINE'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
