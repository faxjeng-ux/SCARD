import 'dart:io';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/business_card.dart';
import '../services/ai_refine_service.dart';
import '../services/card_parser.dart';
import '../services/database_service.dart';
import '../services/ocr_service.dart';
import '../services/security_service.dart';
import '../services/vcard_service.dart';
import '../widgets/watermark_overlay.dart';
import 'card_fullscreen_viewer.dart';
import 'my_qr_screen.dart';

class CardDetailScreen extends StatefulWidget {
  final BusinessCard card;
  final bool isNew;
  final bool returnDraftOnly;

  const CardDetailScreen({
    super.key,
    required this.card,
    required this.isNew,
    this.returnDraftOnly = false,
  });

  @override
  State<CardDetailScreen> createState() => _CardDetailScreenState();
}

class _CardDetailScreenState extends State<CardDetailScreen> {
  final _security = SecurityService.instance;
  late String _scope;
  late String _country;
  late List<String> _tags;
  List<String> _knownTags = [];
  List<BusinessCard> _companyPeers = [];
  late String _frontImagePath;
  late String _backImagePath;
  late String _avatarPath;
  late String _rawText;
  bool _showBackSide = false;
  bool _refining = false;

  late String _plantCode;
  late final TextEditingController _deptCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _companyCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _faxCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _websiteCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    final c = widget.card;
    _scope = c.scope;
    _country = c.country;
    _tags = List.of(c.tags);
    _frontImagePath = c.imagePath;
    _backImagePath = c.backImagePath;
    _avatarPath = c.avatarPath;
    _rawText = c.rawText;
    _plantCode = c.plantBadge.isNotEmpty
        ? c.plantBadge
        : _security.employeePlantCode;
    _deptCtrl = TextEditingController(text: c.department);
    _nameCtrl = TextEditingController(text: c.name);
    _titleCtrl = TextEditingController(text: c.title);
    _companyCtrl = TextEditingController(text: c.company);
    _mobileCtrl = TextEditingController(text: c.mobile);
    _phoneCtrl = TextEditingController(text: c.phone);
    _faxCtrl = TextEditingController(text: c.fax);
    _emailCtrl = TextEditingController(text: c.email);
    _websiteCtrl = TextEditingController(text: c.website);
    _addressCtrl = TextEditingController(text: c.address);
    _notesCtrl = TextEditingController(text: c.notes);
    _loadKnownTags();
    _loadCompanyPeers();
  }

  @override
  void dispose() {
    _deptCtrl.dispose();
    _nameCtrl.dispose();
    _titleCtrl.dispose();
    _companyCtrl.dispose();
    _mobileCtrl.dispose();
    _phoneCtrl.dispose();
    _faxCtrl.dispose();
    _emailCtrl.dispose();
    _websiteCtrl.dispose();
    _addressCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadKnownTags() async {
    final used = await DatabaseService.instance.getAllUsedTags(limit: 12);
    if (mounted) setState(() => _knownTags = used);
  }

  Future<void> _loadCompanyPeers() async {
    if (widget.isNew || widget.card.company.trim().isEmpty) return;
    final peers = await DatabaseService.instance.getCompanyColleagues(widget.card);
    if (mounted) setState(() => _companyPeers = peers);
  }

  void _applyCardToControllers(BusinessCard c) {
    _nameCtrl.text = c.name;
    _titleCtrl.text = c.title;
    _companyCtrl.text = c.company;
    _mobileCtrl.text = c.mobile;
    _phoneCtrl.text = c.phone;
    _faxCtrl.text = c.fax;
    _emailCtrl.text = c.email;
    _websiteCtrl.text = c.website;
    _addressCtrl.text = c.address;
    if (c.country.isNotEmpty) _country = c.country;
  }

  BusinessCard _buildCardFromForm() {
    return widget.card.copyWith(
      scope: _scope,
      country: _country,
      tags: _tags,
      plantCode: _scope == BusinessCard.scopeCompany ? _plantCode : '',
      department: _scope == BusinessCard.scopeCompany ? _deptCtrl.text.trim() : '',
      groupName: _scope == BusinessCard.scopeCompany
          ? BusinessCard.formatPlantLabel(_plantCode)
          : '',
      imagePath: _frontImagePath,
      backImagePath: _backImagePath,
      avatarPath: _avatarPath,
      rawText: _rawText,
      name: _nameCtrl.text.trim(),
      title: _titleCtrl.text.trim(),
      company: _companyCtrl.text.trim(),
      mobile: _mobileCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      fax: _faxCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      website: _websiteCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
    );
  }

  Future<void> _pickAvatar() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('拍照作為聯絡人個人照'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('從相簿選取個人照'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (picked == null) return;

    final appDir = await getApplicationDocumentsDirectory();
    final avatarDir = Directory(p.join(appDir.path, 'avatars'));
    if (!await avatarDir.exists()) await avatarDir.create(recursive: true);
    final dest = p.join(
      avatarDir.path,
      'avatar_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await File(dest).writeAsBytes(await picked.readAsBytes());
    if (mounted) setState(() => _avatarPath = dest);
  }

  /// 補拍名片背面並使用自動邊緣偵測裁切
  Future<void> _captureBackSide() async {
    String? rawPath;
    XFile? xFile;

    try {
      final pictures = await CunningDocumentScanner.getPictures(
        noOfPages: 1,
        isGalleryImportAllowed: true,
      );
      if (pictures != null && pictures.isNotEmpty) {
        rawPath = pictures.first.replaceFirst('file://', '');
      }
    } catch (_) {
      xFile = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
    }

    if (rawPath == null && xFile == null) return;

    setState(() => _refining = true);
    final ocr = OcrService();
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final cardsDir = Directory(p.join(appDir.path, 'cards'));
      if (!await cardsDir.exists()) await cardsDir.create(recursive: true);
      final backDest = p.join(
        cardsDir.path,
        'card_back_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );
      if (xFile != null) {
        await File(backDest).writeAsBytes(await xFile.readAsBytes());
      } else if (rawPath != null) {
        await File(rawPath).copy(backDest);
      }

      final ocrResult = await ocr.recognizeImage(backDest);
      final backParsed = CardParser.parse(
        rawText: ocrResult.rawText,
        lines: ocrResult.lines,
        imagePath: backDest,
      );
      final merged = CardParser.mergeFrontAndBack(
        _buildCardFromForm(),
        backParsed,
      );
      setState(() {
        _backImagePath = backDest;
        _showBackSide = true;
        _rawText = merged.rawText;
        _applyCardToControllers(merged);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('背面辨識失敗：$e')),
        );
      }
    } finally {
      await ocr.dispose();
      if (mounted) setState(() => _refining = false);
    }
  }

  Future<void> _addCustomTag() async {
    final ctrl = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新增自訂標籤'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: '例如：年度合約、越南展會'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('新增'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (added != null && added.isNotEmpty && !_tags.contains(added)) {
      setState(() => _tags.add(added));
    }
  }

  Future<void> _refineWithOllama() async {
    if (_security.ollamaEndpoint.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('請先於設定頁填入公司內網 Ollama 位址')),
      );
      return;
    }
    setState(() => _refining = true);
    try {
      final current = _buildCardFromForm();
      final refined = await AiRefineService.refineWithLocalOllama(current);
      if (refined == null || !mounted) return;
      final diffs = AiRefineService.computeDiff(current, refined);
      if (diffs.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('AI 精修完成，目前欄位皆已正確無需變更')),
        );
        return;
      }

      final selected = {for (final d in diffs) d.key: true};
      final apply = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: const Text('AI 精修前後差異預覽'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: diffs.length,
                separatorBuilder: (_, __) => const Divider(height: 12),
                itemBuilder: (_, idx) {
                  final d = diffs[idx];
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: selected[d.key] ?? true,
                    onChanged: (v) => setDlg(() => selected[d.key] = v ?? false),
                    title: Text(
                      d.label,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '原：${d.before.isEmpty ? "（空白）" : d.before}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        Text(
                          '新：${d.after}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF0D2B4E),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('套用勾選欄位'),
              ),
            ],
          ),
        ),
      );

      if (apply != true || !mounted) return;
      final prevSnapshot = current;
      final merged = current.copyWith(
        name: (selected['name'] ?? false) ? refined.name : current.name,
        title: (selected['title'] ?? false) ? refined.title : current.title,
        company: (selected['company'] ?? false) ? refined.company : current.company,
        mobile: (selected['mobile'] ?? false) ? refined.mobile : current.mobile,
        phone: (selected['phone'] ?? false) ? refined.phone : current.phone,
        fax: (selected['fax'] ?? false) ? refined.fax : current.fax,
        email: (selected['email'] ?? false) ? refined.email : current.email,
        website: (selected['website'] ?? false) ? refined.website : current.website,
        address: (selected['address'] ?? false) ? refined.address : current.address,
      );
      setState(() => _applyCardToControllers(merged));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('已套用勾選的 AI 精修欄位'),
          action: SnackBarAction(
            label: '復原',
            onPressed: () {
              if (mounted) {
                setState(() => _applyCardToControllers(prevSnapshot));
              }
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI 精修連線失敗：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _refining = false);
    }
  }

  Future<void> _addFollowUpNote() async {
    final ctrl = TextEditingController();
    final entry = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新增跟進紀錄'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: '例如：已提供 800 噸壓鑄機報價，預計下週回覆',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('寫入並儲存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (entry == null || entry.isEmpty) return;

    final now = DateTime.now();
    final ts =
        '${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final line = '[$ts ${_security.employeeName}] $entry';
    final existing = _notesCtrl.text.trim();
    _notesCtrl.text = existing.isEmpty ? line : '$line\n$existing';
    await _save();
  }

  Future<void> _save() async {
    final now = DateTime.now();
    final ts =
        '${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final logEntry = widget.isNew
        ? '[$ts ${_security.employeeName}] 建立名片'
        : '[$ts ${_security.employeeName}] 更新名片資料';
    final prevLog = widget.card.auditLog.trim();
    final nextLog = prevLog.isEmpty ? logEntry : '$logEntry\n$prevLog';
    final updated = _buildCardFromForm().copyWith(auditLog: nextLog);
    if (widget.returnDraftOnly) {
      if (mounted) Navigator.pop(context, updated);
      return;
    }
    if (widget.isNew) {
      await DatabaseService.instance.insertCard(updated);
    } else {
      await DatabaseService.instance.updateCard(updated);
    }
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (widget.card.id == null) return;
    await DatabaseService.instance.deleteCard(widget.card.id!);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _launchUri(String scheme, String value) async {
    if (value.isEmpty) return;
    final uri = Uri.parse('$scheme:$value');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<bool> _confirmCompanyShare() async {
    if (_scope != BusinessCard.scopeCompany) return true;
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('SWICO 資安外傳確認'),
        content: const Text('此名片屬於「公司共用機密」，請確認分享對象為公司授權人員或內部群組。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('確認分享'),
          ),
        ],
      ),
    );
    return res == true;
  }

  void _showShareSheet() {
    final card = _buildCardFromForm();
    bool includePrivateNotes = false;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (card.notes.trim().isNotEmpty)
                SwitchListTile(
                  dense: true,
                  title: const Text('轉傳時包含我的私人備註'),
                  subtitle: const Text('預設關閉，避免內部筆記或議價紀錄流出'),
                  value: includePrivateNotes,
                  onChanged: (v) => setSheetState(() => includePrivateNotes = v),
                ),
            ListTile(
              leading: const Icon(Icons.qr_code_2),
              title: const Text('顯示名片 QR Code'),
              subtitle: const Text('對方手機掃碼即可存入手機或匯入 S-CARD'),
              onTap: () async {
                Navigator.pop(ctx);
                if (await _confirmCompanyShare() && mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MyQrScreen(customCard: card),
                    ),
                  );
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.contact_page_outlined),
              title: const Text('分享名片檔 (.vcf) 至 LINE / 通訊錄'),
              onTap: () async {
                Navigator.pop(ctx);
                if (await _confirmCompanyShare()) {
                  await VCardService.exportAndShare(card, includeNotes: includePrivateNotes);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.chat_outlined),
              title: const Text('分享文字名片摘要至 LINE'),
              onTap: () async {
                Navigator.pop(ctx);
                if (await _confirmCompanyShare()) {
                  await VCardService.shareTextOnly(card, includeNotes: includePrivateNotes);
                }
              },
            ),
          ],
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activePath = _showBackSide && _backImagePath.isNotEmpty
        ? _backImagePath
        : _frontImagePath;
    final hasImage = activePath.isNotEmpty && File(activePath).existsSync();
    final hasAvatar = _avatarPath.isNotEmpty && File(_avatarPath).existsSync();
    final masked = _security.privacyMaskEnabled;

    final allDisplayTags = <String>{
      ..._tags,
      ..._knownTags,
      ...BusinessCard.suggestedTags,
    }.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? '確認辨識結果' : '名片詳細資訊'),
        actions: [
          IconButton(
            icon: Icon(masked ? Icons.visibility_off : Icons.visibility_outlined),
            tooltip: 'NDA 隱私遮罩',
            onPressed: () => setState(() => _security.togglePrivacyMask()),
          ),
          if (!widget.returnDraftOnly)
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: '分享 (QR / LINE)',
              onPressed: _showShareSheet,
            ),
          if (!widget.isNew && !widget.returnDraftOnly)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: '刪除名片',
              onPressed: _delete,
            ),
          TextButton(
            onPressed: _save,
            child: const Text(
              '儲存',
              style: TextStyle(fontSize: 16, color: Color(0xFFF59E0B)),
            ),
          ),
        ],
      ),
      body: WatermarkOverlay(
        enabled: _scope == BusinessCard.scopeCompany,
        text: _security.watermarkText,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_refining) const LinearProgressIndicator(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: _pickAvatar,
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 34,
                        backgroundColor: Colors.grey.shade200,
                        backgroundImage:
                            hasAvatar ? FileImage(File(_avatarPath)) : null,
                        child: hasAvatar
                            ? null
                            : const Icon(Icons.add_a_photo_outlined, size: 26),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '個人照',
                        style: TextStyle(fontSize: 11, color: Color(0xFF0D2B4E)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CardFullscreenViewer(
                          card: _buildCardFromForm(),
                          initialBack: _showBackSide,
                        ),
                      ),
                    ),
                    child: hasImage
                        ? Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(
                                  File(activePath),
                                  height: 140,
                                  width: double.infinity,
                                  fit: BoxFit.contain,
                                ),
                              ),
                              Container(
                                margin: const EdgeInsets.all(6),
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Icon(
                                  Icons.fullscreen,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                            ],
                          )
                        : Container(
                            height: 110,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Center(
                              child: Text('無名片影像（點此橫向全螢幕檢視）'),
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (_backImagePath.isNotEmpty)
                  Expanded(
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('正面')),
                        ButtonSegment(value: true, label: Text('反面')),
                      ],
                      selected: {_showBackSide},
                      onSelectionChanged: (s) =>
                          setState(() => _showBackSide = s.first),
                    ),
                  )
                else
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _refining ? null : _captureBackSide,
                      icon: const Icon(Icons.flip_camera_android_outlined),
                      label: const Text('+ 補拍背面自動裁切'),
                    ),
                  ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _refining ? null : _refineWithOllama,
                  icon: const Icon(Icons.auto_fix_high),
                  label: const Text('AI 精修'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: BusinessCard.scopePersonal,
                  label: Text('個人名片'),
                  icon: Icon(Icons.person_outline),
                ),
                ButtonSegment(
                  value: BusinessCard.scopeCompany,
                  label: Text('公司共用'),
                  icon: Icon(Icons.business_outlined),
                ),
              ],
              selected: {_scope},
              onSelectionChanged: (selected) {
                setState(() => _scope = selected.first);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: BusinessCard.countryOptions.contains(_country)
                  ? _country
                  : null,
              decoration: const InputDecoration(
                labelText: '區域／國別',
                prefixIcon: Icon(Icons.public),
              ),
              hint: const Text('選擇客戶所屬國家或區域'),
              items: BusinessCard.countryOptions
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _country = v);
              },
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                ...allDisplayTags.map((tag) {
                  final selected = _tags.contains(tag);
                  return FilterChip(
                    label: Text(tag, style: const TextStyle(fontSize: 12)),
                    selected: selected,
                    onSelected: (val) {
                      setState(() {
                        if (val) {
                          _tags.add(tag);
                        } else {
                          _tags.remove(tag);
                        }
                      });
                    },
                  );
                }),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: const Text('自訂標籤', style: TextStyle(fontSize: 12)),
                  onPressed: _addCustomTag,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_scope == BusinessCard.scopeCompany) ...[
              DropdownButtonFormField<String>(
                value: BusinessCard.plantCodes.contains(_plantCode)
                    ? _plantCode
                    : BusinessCard.plantCodes.first,
                decoration: const InputDecoration(
                  labelText: '所屬廠區（結構化代碼）',
                  prefixIcon: Icon(Icons.factory_outlined),
                ),
                items: BusinessCard.plantCodes
                    .map(
                      (code) => DropdownMenuItem(
                        value: code,
                        child: Text(BusinessCard.formatPlantLabel(code)),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _plantCode = v);
                },
              ),
              const SizedBox(height: 12),
              _field('部門（選填，如：業務部、採購部）', _deptCtrl),
              if (widget.card.ownerName.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    '建檔人員：${widget.card.ownerName}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                  ),
                ),
            ],
            _field('姓名', _nameCtrl),
            _field('公司名稱', _companyCtrl, readOnlyMasked: masked),
            _field('職稱', _titleCtrl),
            _field(
              '手機',
              _mobileCtrl,
              keyboardType: TextInputType.phone,
              readOnlyMasked: masked,
              suffix: IconButton(
                icon: const Icon(Icons.call_outlined),
                onPressed: () => _launchUri('tel', _mobileCtrl.text.trim()),
              ),
            ),
            _field(
              '公司電話',
              _phoneCtrl,
              keyboardType: TextInputType.phone,
              readOnlyMasked: masked,
              suffix: IconButton(
                icon: const Icon(Icons.call_outlined),
                onPressed: () => _launchUri('tel', _phoneCtrl.text.trim()),
              ),
            ),
            _field('傳真', _faxCtrl, keyboardType: TextInputType.phone),
            _field(
              'Email',
              _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              readOnlyMasked: masked,
              suffix: IconButton(
                icon: const Icon(Icons.email_outlined),
                onPressed: () => _launchUri('mailto', _emailCtrl.text.trim()),
              ),
            ),
            _field('網站', _websiteCtrl, keyboardType: TextInputType.url),
            _field('地址', _addressCtrl, maxLines: 2, readOnlyMasked: masked),
            _field('備註', _notesCtrl, maxLines: 3),
            if (_rawText.isNotEmpty) ...[
              const SizedBox(height: 12),
              ExpansionTile(
                title: const Text('▶ 查看 OCR 原文'),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(_rawText),
                  ),
                ],
              ),
            ],
            if (_companyPeers.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.shade300),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                      child: Text(
                        '同公司其他聯絡人 (${_companyPeers.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: Color(0xFF0D2B4E),
                        ),
                      ),
                    ),
                    ..._companyPeers.map((peer) => ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: const Color(0xFFE6EEF8),
                            child: Text(
                              BusinessCard.monogram(peer.name),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0D2B4E),
                              ),
                            ),
                          ),
                          title: Text(
                            peer.name.isEmpty ? '未命名聯絡人' : peer.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            [peer.department, peer.title, peer.plantBadge]
                                .where((s) => s.isNotEmpty)
                                .join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.chevron_right, size: 18),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  CardDetailScreen(card: peer, isNew: false),
                            ),
                          ),
                        )),
                  ],
                ),
              ),
            ],
            if (widget.card.auditLog.isNotEmpty) ...[
              const SizedBox(height: 8),
              ExpansionTile(
                title: const Text('▶ 查看異動與交接紀錄'),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      widget.card.auditLog,
                      style: const TextStyle(fontSize: 12.5, height: 1.4),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: widget.returnDraftOnly
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _addFollowUpNote,
                        icon: const Icon(Icons.edit_note),
                        label: const Text(
                          '新增跟進',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _showShareSheet,
                        icon: const Icon(Icons.share_outlined),
                        label: const Text(
                          '分享名片',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    TextInputType? keyboardType,
    int maxLines = 1,
    Widget? suffix,
    bool readOnlyMasked = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: readOnlyMasked
            ? TextEditingController(text: '•••••• (NDA 隱私遮罩)')
            : controller,
        readOnly: readOnlyMasked,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: suffix,
        ),
      ),
    );
  }
}
