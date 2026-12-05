import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/business_card.dart';
import '../services/database_service.dart';
import '../services/security_service.dart';
import '../services/update_service.dart';
import '../services/vcard_service.dart';
import 'card_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onSwitchToScan;

  const HomeScreen({super.key, required this.onSwitchToScan});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _security = SecurityService.instance;
  final _searchController = TextEditingController();
  List<BusinessCard> _cards = [];
  String _scopeFilter = 'all';
  String _countryFilter = 'all';
  String _versionLabel = 'v2.7.0';
  Timer? _searchDebounce;
  static const int _pageSize = 40;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _security.addListener(_onSecurityUpdate);
    _initHome();
  }

  Future<void> _initHome() async {
    final ver = await UpdateService.getCurrentVersionLabel();
    if (mounted) setState(() => _versionLabel = ver);
    await _loadCards();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _security.removeListener(_onSecurityUpdate);
    _searchController.dispose();
    super.dispose();
  }

  void _onSecurityUpdate() {
    if (mounted) setState(() {});
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      _loadCards();
    });
  }

  Future<void> _loadCards({bool loadMore = false}) async {
    final offset = loadMore ? _cards.length : 0;
    final list = await DatabaseService.instance.getAllCards(
      query: _searchController.text,
      scopeFilter: _scopeFilter,
      countryFilter: _countryFilter,
      limit: _pageSize,
      offset: offset,
    );
    if (!mounted) return;
    setState(() {
      if (loadMore) {
        _cards = [..._cards, ...list];
      } else {
        _cards = list;
      }
      _hasMore = list.length >= _pageSize;
    });
  }

  Future<void> _importFromExternalFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['vcf', 'csv'],
      );
      if (result == null || result.files.single.path == null) return;

      if (!mounted) return;
      final defaultScope = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('匯入至哪個分類？'),
          content: const Text('若檔案內含分類標記將自動套用；未標記者將存入所選分類。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, BusinessCard.scopePersonal),
              child: const Text('個人收藏'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, BusinessCard.scopeCompany),
              child: const Text('公司共用'),
            ),
          ],
        ),
      );
      if (defaultScope == null) return;

      final file = File(result.files.single.path!);
      final content = await file.readAsString(encoding: utf8);
      final ext = result.files.single.extension?.toLowerCase() ?? 'vcf';
      final parsedCards = ext == 'csv'
          ? VCardService.parseCsv(content, fallbackScope: defaultScope)
          : VCardService.parseVCards(content, fallbackScope: defaultScope);

      if (parsedCards.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('檔案中找不到有效的名片格式')),
        );
        return;
      }

      int addedCount = 0;
      int skippedCount = 0;
      for (final card in parsedCards) {
        final inserted = await DatabaseService.instance.insertIfNotDuplicate(card);
        if (inserted) {
          addedCount++;
        } else {
          skippedCount++;
        }
      }

      await _loadCards();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('成功匯入 $addedCount 張名片（略過重複 $skippedCount 張）'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('匯入失敗：$e')),
      );
    }
  }

  Future<void> _exportByScope(String scope, String label) async {
    final targetCards = await DatabaseService.instance.getAllCards(
      scopeFilter: scope,
    );
    if (targetCards.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('目前沒有「$label」可匯出')),
      );
      return;
    }

    if (scope == BusinessCard.scopeCompany && mounted) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('SWICO 資安外傳確認'),
          content: Text(
            '即將匯出 ${targetCards.length} 筆「公司機密名片」至外部應用程式（如 LINE），請確認接收對象為公司授權人員。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('確認匯出'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    await VCardService.exportBatchAndShare(targetCards, label: label);
  }

  void _showImportExportSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.file_download_outlined),
              title: const Text('匯入名片王 / 通訊錄 (.vcf / .csv)'),
              subtitle: const Text('支援舊版中文防亂碼與名片王 CSV 整批匯入'),
              onTap: () {
                Navigator.pop(ctx);
                _importFromExternalFile();
              },
            ),
            ListTile(
              leading: const Icon(Icons.business_outlined),
              title: const Text('匯出「公司共用」名片至 LINE (.vcf)'),
              onTap: () {
                Navigator.pop(ctx);
                _exportByScope(BusinessCard.scopeCompany, '公司群組名片');
              },
            ),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('匯出「個人收藏」名片 (.vcf)'),
              onTap: () {
                Navigator.pop(ctx);
                _exportByScope(BusinessCard.scopePersonal, '個人名片');
              },
            ),
          ],
        ),
      ),
    );
  }

  String _monogram(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'SW';
    if (trimmed.contains(' ')) {
      final parts = trimmed.split(RegExp(r'\s+'));
      return (parts.first[0] + parts.last[0]).toUpperCase();
    }
    return trimmed.length >= 2 ? trimmed.substring(trimmed.length - 2) : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final masked = _security.privacyMaskEnabled;
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('S-CARD 名片庫', style: TextStyle(fontSize: 18)),
            Text(
              'SWICO $_versionLabel · ${_security.employeePlant}',
              style: const TextStyle(fontSize: 11, color: Color(0xFFF59E0B)),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              masked ? Icons.visibility_off : Icons.visibility_outlined,
            ),
            tooltip: masked ? '關閉隱私遮罩' : '開啟 NDA 隱私遮罩',
            onPressed: _security.togglePrivacyMask,
          ),
          IconButton(
            icon: const Icon(Icons.lock_outline),
            tooltip: '立即鎖定',
            onPressed: _security.lockNow,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: SearchBar(
              controller: _searchController,
              hintText: '多關鍵字搜尋（例：TWSW 採購 / 繁簡越文）...',
              leading: const Icon(Icons.search),
              trailing: [
                if (_searchController.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      _loadCards();
                    },
                  ),
              ],
              onChanged: _onSearchChanged,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'all', label: Text('全部')),
                      ButtonSegment(
                          value: BusinessCard.scopeCompany, label: Text('公司')),
                      ButtonSegment(
                          value: BusinessCard.scopePersonal, label: Text('個人')),
                    ],
                    selected: {_scopeFilter},
                    onSelectionChanged: (selected) {
                      setState(() => _scopeFilter = selected.first);
                      _loadCards();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    value: _countryFilter,
                    isDense: true,
                    decoration: const InputDecoration(
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    items: [
                      const DropdownMenuItem(value: 'all', child: Text('全部區域')),
                      ...BusinessCard.countryOptions.map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(c.split(' ').first),
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _countryFilter = v);
                        _loadCards();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _cards.isEmpty
                ? const Center(
                    child: Text(
                      '尚無符合條件的名片\n請點擊下方「掃描名片」或「匯入 / 匯出」',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 14.5),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    itemCount: _cards.length + (_hasMore ? 1 : 0),
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      if (index >= _cards.length) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: OutlinedButton(
                            onPressed: () => _loadCards(loadMore: true),
                            child: const Text('載入更多名片'),
                          ),
                        );
                      }
                      final card = _cards[index];
                      final snippet = _searchController.text.trim().isNotEmpty
                          ? card.matchSnippet(_searchController.text)
                          : '';
                      final hasAvatar = card.avatarPath.isNotEmpty &&
                          File(card.avatarPath).existsSync();
                      final subtitleParts = [
                        masked && card.company.isNotEmpty
                            ? '*** (NDA 隱私保護)'
                            : card.company,
                        card.title,
                      ].where((s) => s.isNotEmpty).join(' · ');

                      return Card(
                        elevation: 0,
                        margin: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: Colors.grey.shade300),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          leading: hasAvatar
                              ? CircleAvatar(
                                  radius: 22,
                                  backgroundImage:
                                      FileImage(File(card.avatarPath)),
                                )
                              : Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE6EEF8),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _monogram(card.name),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0D2B4E),
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                          title: Text(
                            card.name.isEmpty ? '未命名聯絡人' : card.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (subtitleParts.isNotEmpty)
                                Text(
                                  subtitleParts,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              if (snippet.isNotEmpty && !masked)
                                Text(
                                  snippet,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF1A73E8),
                                  ),
                                ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  if (card.plantBadge.isNotEmpty)
                                    _pillTag(card.plantBadge),
                                  if (card.country.isNotEmpty)
                                    _pillTag(card.country.split(' ').first),
                                  _pillTag(card.isCompany ? '公司共用' : '個人收藏'),
                                ],
                              ),
                            ],
                          ),
                          trailing: _security.themeTemplate ==
                                  SecurityService.templateMinimal
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (card.mobile.isNotEmpty ||
                                        card.phone.isNotEmpty)
                                      IconButton(
                                        icon: const Icon(
                                          Icons.call_outlined,
                                          color: Color(0xFF1A73E8),
                                        ),
                                        onPressed: () {
                                          final tel = card.mobile.isNotEmpty
                                              ? card.mobile
                                              : card.phone;
                                          launchUrl(Uri.parse('tel:$tel'));
                                        },
                                      ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.share_outlined,
                                        color: Color(0xFF047857),
                                      ),
                                      onPressed: () =>
                                          VCardService.exportAndShare(card),
                                    ),
                                  ],
                                )
                              : const Icon(Icons.chevron_right),
                          onTap: () async {
                            final changed = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    CardDetailScreen(card: card, isNew: false),
                              ),
                            );
                            if (changed == true) _loadCards();
                          },
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: primary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: widget.onSwitchToScan,
                        icon: const Icon(Icons.center_focus_strong_outlined),
                        label: const Text(
                          '掃描名片',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _showImportExportSheet,
                        icon: const Icon(Icons.swap_vert),
                        label: const Text(
                          '匯入 / 匯出',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '可試搜「銀寶」、「an」或「採購」，點名片可查看詳情。',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pillTag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Colors.grey.shade300, width: 0.7),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10.5, color: Colors.grey.shade800),
      ),
    );
  }
}
