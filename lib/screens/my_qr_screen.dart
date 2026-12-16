import 'dart:io';
import 'dart:ui' as ui;
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:share_plus/share_plus.dart';
import '../models/business_card.dart';
import '../services/security_service.dart';

class MyQrScreen extends StatefulWidget {
  final BusinessCard? customCard;
  const MyQrScreen({super.key, this.customCard});

  @override
  State<MyQrScreen> createState() => _MyQrScreenState();
}

class _MyQrScreenState extends State<MyQrScreen> {
  final GlobalKey _templateKey = GlobalKey();
  bool _useTemplateMode = true;

  // P2：選擇性分享欄位
  bool _includeMobile = true;
  bool _includePhone = true;
  bool _includeEmail = true;
  bool _includePlantDept = true;
  bool _includeNotes = false;

  bool get _isPersonal => widget.customCard == null;

  Future<void> _openEditMyCardDialog() async {
    final sec = SecurityService.instance;
    final nameCtrl = TextEditingController(text: sec.employeeName);
    final titleCtrl = TextEditingController(text: sec.employeeTitle);
    final deptCtrl = TextEditingController(text: sec.employeeDepartment);
    final mobileCtrl = TextEditingController(text: sec.employeePhone);
    final phoneCtrl = TextEditingController(text: sec.employeeCompanyPhone);
    final emailCtrl = TextEditingController(text: sec.employeeEmail);
    final notesCtrl = TextEditingController(text: sec.employeeNotes);
    String plant = sec.employeePlant;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('編輯我的名片資訊'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: '姓名'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: '職稱'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: BusinessCard.swicoPlants.contains(plant)
                        ? plant
                        : BusinessCard.swicoPlants.first,
                    decoration: const InputDecoration(labelText: '所屬廠區'),
                    items: BusinessCard.swicoPlants
                        .map((pl) => DropdownMenuItem(value: pl, child: Text(pl)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlg(() => plant = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: deptCtrl,
                    decoration: const InputDecoration(labelText: '部門（例：業務部）'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: mobileCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: '手機'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: '公司電話 / 分機'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: '備註 / 個人簡介'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('儲存'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      await sec.updateMyCardProfile(
        name: nameCtrl.text,
        title: titleCtrl.text,
        department: deptCtrl.text,
        mobile: mobileCtrl.text,
        companyPhone: phoneCtrl.text,
        email: emailCtrl.text,
        plant: plant,
        notes: notesCtrl.text,
      );
      if (mounted) setState(() {});
    }

    nameCtrl.dispose();
    titleCtrl.dispose();
    deptCtrl.dispose();
    mobileCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    notesCtrl.dispose();
  }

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

  Future<void> _exportTemplateImage(
    BusinessCard card,
    String previewText,
  ) async {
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
        text: previewText,
        subject: '${card.name} 的 SWICO 數位名片',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('匯出名片圖片失敗：$e')),
      );
    }
  }

  Future<void> _exportFilteredVCard(
    BusinessCard card,
    String vcardContent,
  ) async {
    final tempDir = await getTemporaryDirectory();
    final safeName = (card.name.isEmpty ? 'swico_contact' : card.name)
        .replaceAll(RegExp(r'[^\w\u4e00-\u9fff\-]+'), '_');
    final file = File(p.join(tempDir.path, '$safeName.vcf'));
    await file.writeAsString(vcardContent);
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'text/vcard')],
      text: 'SWICO 名片檔：${card.name}',
    );
  }

  void _openFullScreenQr(BusinessCard card, String vcardData) {
    ScreenBrightness()
        .setApplicationScreenBrightness(0.95)
        .catchError((_) {});
    showDialog(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.white,
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                '請掃描匯入 S-CARD / 手機通訊錄',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0D2B4E),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                card.name.isEmpty ? 'SWICO 同仁' : card.name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: QrImageView(
                  data: vcardData,
                  version: QrVersions.auto,
                  size: 280,
                  backgroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close),
                label: const Text('關閉全螢幕'),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      ScreenBrightness().resetApplicationScreenBrightness().catchError((_) {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final card =
        widget.customCard ?? SecurityService.instance.buildMyPersonalCard();
    final vcardData = card.toVCard(
      includeMobile: _includeMobile,
      includePhone: _includePhone,
      includeEmail: _includeEmail,
      includePlantDept: _includePlantDept,
      includeNotes: _includeNotes,
    );
    final previewText = card.toLineShareText(
      includeMobile: _includeMobile,
      includePhone: _includePhone,
      includeEmail: _includeEmail,
      includePlantDept: _includePlantDept,
      includeNotes: _includeNotes,
    );
    final hasUploadedImg =
        card.imagePath.isNotEmpty && File(card.imagePath).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isPersonal ? '我的 SWICO 名片' : '名片 QR Code'),
        actions: [
          IconButton(
            icon: const Icon(Icons.fullscreen),
            tooltip: '全螢幕顯示 QR',
            onPressed: () => _openFullScreenQr(card, vcardData),
          ),
          if (_isPersonal)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: '編輯我的名片資訊',
              onPressed: _openEditMyCardDialog,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                            if (_includePlantDept && card.plantDisplay.isNotEmpty)
                              Text(
                                [
                                  card.plantDisplay,
                                  if (card.department.isNotEmpty)
                                    card.department,
                                ].join(' · '),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            if (_includeMobile && card.mobile.isNotEmpty)
                              Text(
                                card.mobile,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                ),
                              ),
                            if (_includePhone && card.phone.isNotEmpty)
                              Text(
                                card.phone,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            if (_includeEmail && card.email.isNotEmpty)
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
                      GestureDetector(
                        onTap: () => _openFullScreenQr(card, vcardData),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: QrImageView(
                            data: vcardData,
                            version: QrVersions.auto,
                            size: 112,
                            backgroundColor: Colors.white,
                          ),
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
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '選擇分享欄位（隱私可控）',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
                if (_isPersonal)
                  TextButton.icon(
                    onPressed: _openEditMyCardDialog,
                    icon: const Icon(Icons.edit, size: 16),
                    label: const Text('編輯資料'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                FilterChip(
                  label: const Text('手機'),
                  selected: _includeMobile,
                  onSelected: (v) => setState(() => _includeMobile = v),
                ),
                FilterChip(
                  label: const Text('公司電話'),
                  selected: _includePhone,
                  onSelected: (v) => setState(() => _includePhone = v),
                ),
                FilterChip(
                  label: const Text('Email'),
                  selected: _includeEmail,
                  onSelected: (v) => setState(() => _includeEmail = v),
                ),
                FilterChip(
                  label: const Text('廠區/部門'),
                  selected: _includePlantDept,
                  onSelected: (v) => setState(() => _includePlantDept = v),
                ),
                FilterChip(
                  label: const Text('備註'),
                  selected: _includeNotes,
                  onSelected: (v) => setState(() => _includeNotes = v),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text(
                '▶ 分享前內容預覽',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SelectableText(
                    previewText,
                    style: const TextStyle(fontSize: 12.5, height: 1.45),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openFullScreenQr(card, vcardData),
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('全螢幕 QR'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _exportFilteredVCard(card, vcardData),
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('傳送 .vcf'),
                  ),
                ),
              ],
            ),
            if (_useTemplateMode || !_isPersonal) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    foregroundColor: const Color(0xFF0D2B4E),
                  ),
                  onPressed: () => _exportTemplateImage(card, previewText),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('匯出數位名片圖 (.png) 傳送至 LINE'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
