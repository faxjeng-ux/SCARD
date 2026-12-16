import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/business_card.dart';
import '../services/database_service.dart';
import '../services/security_service.dart';
import '../services/update_service.dart';
import '../services/vcard_service.dart';
import 'card_detail_screen.dart';
import 'card_fullscreen_viewer.dart';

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
  String _versionLabel = 'v2.8.0';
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

  String _densityLabel(String density) {
    switch (density) {
      case SecurityService.densityCompact:
        return '精簡';
      case SecurityService.densityDense:
        return '緊湊';
      default:
        return '標準';
    }
  }

  @override
  Widget build(BuildContext context) {
    final masked = _security.privacyMaskEnabled;
    final primary = Theme.of(context).colorScheme.primary;
    final density = _security.cardDensity;
    final isCompact = density == SecurityService.densityCompact;
    final isDense = density == SecurityService.densityDense;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('S-CARD 名片庫', style: TextStyle(fontSize: 18)),
            Text(
              'SWICO · ${_security.employeePlantCode} · $_versionLabel',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: '調整版面密度',
            onSelected: (val) => _security.setCardDensity(val),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: SecurityService.densityStandard,
                child: Text('標準版面（完整標籤與摘要）'),
              ),
              PopupMenuItem(
                value: SecurityService.densityCompact,
                child: Text('精簡版面（一頁約 6–7 筆）'),
              ),
              PopupMenuItem(
                value: SecurityService.densityDense,
                child: Text('緊湊清單（一頁 8–10 筆）'),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.view_agenda_outlined, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    _densityLabel(density),
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: Icon(masked ? Icons.visibility_off : Icons.visibility_outlined),
            tooltip: 'NDA 隱私遮罩',
            onPressed: () => _security.togglePrivacyMask(),
          ),
          IconButton(
            icon: const Icon(Icons.lock_outline),
            tooltip: '立即鎖定',
            onPressed: () => _security.lockNow(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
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
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          '尚無符合條件的名片\n請切換至底部「掃描」分頁新增或匯入',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey, fontSize: 14.5),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: primary),
                          onPressed: widget.onSwitchToScan,
                          icon: const Icon(Icons.center_focus_strong_outlined),
                          label: const Text('前往掃描名片'),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      isDense ? 8 : 12,
                    ),
                    itemCount: _cards.length + (_hasMore ? 1 : 0),
                    separatorBuilder: (_, __) =>
                        SizedBox(height: isDense ? 4 : (isCompact ? 6 : 8)),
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
                      final hasAvatar = card.avatarPath.isNotEmpty &&
                          File(card.avatarPath).existsSync();
                      final subtitleParts = [
                        masked && card.company.isNotEmpty
                            ? '*** (NDA 隱私保護)'
                            : card.company,
                        card.title,
                      ].where((s) => s.isNotEmpty).join(' · ');
                      final snippet = _searchController.text.trim().isNotEmpty
                          ? card.matchSnippet(_searchController.text)
                          : '';

                      final avatarRadius = isDense ? 15.0 : (isCompact ? 18.0 : 22.0);
                      final boxSize = isDense ? 32.0 : (isCompact ? 38.0 : 44.0);

                      return Card(
                        elevation: 0,
                        margin: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(isDense ? 10 : 14),
                          side: BorderSide(color: Colors.grey.shade300),
                        ),
                        child: ListTile(
                          dense: isDense || isCompact,
                          visualDensity: isDense
                              ? const VisualDensity(vertical: -3)
                              : (isCompact
                                  ? const VisualDensity(vertical: -1)
                                  : VisualDensity.standard),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: isDense ? 10 : 14,
                            vertical: isDense ? 0 : (isCompact ? 2 : 6),
                          ),
                          leading: GestureDetector(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => CardFullscreenViewer(card: card),
                              ),
                            ),
                            child: hasAvatar
                                ? CircleAvatar(
                                    radius: avatarRadius,
                                    backgroundImage:
                                        FileImage(File(card.avatarPath)),
                                  )
                                : Container(
                                    width: boxSize,
                                    height: boxSize,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE6EEF8),
                                      borderRadius: BorderRadius.circular(
                                          isDense ? 8 : 12),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      BusinessCard.monogram(card.name),
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF0D2B4E),
                                        fontSize: isDense ? 11.5 : 13.5,
                                      ),
                                    ),
                                  ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  card.name.isEmpty ? '未命名聯絡人' : card.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: isDense ? 14 : 15,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isDense && card.plantBadge.isNotEmpty)
                                _pillTag(card.plantBadge),
                            ],
                          ),
                          subtitle: isDense
                              ? (subtitleParts.isNotEmpty
                                  ? Text(
                                      subtitleParts,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11.5),
                                    )
                                  : null)
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (subtitleParts.isNotEmpty)
                                      Text(
                                        isCompact && card.plantBadge.isNotEmpty
                                            ? '$subtitleParts · ${card.plantBadge}'
                                            : subtitleParts,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: isCompact ? 12 : 12.5,
                                        ),
                                      ),
                                    if (!isCompact &&
                                        snippet.isNotEmpty &&
                                        !masked)
                                      Text(
                                        snippet,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF1A73E8),
                                        ),
                                      ),
                                    if (!isCompact) ...[
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 4,
                                        runSpacing: 4,
                                        children: [
                                          if (card.plantBadge.isNotEmpty)
                                            _pillTag(card.plantBadge),
                                          if (card.country.isNotEmpty)
                                            _pillTag(card.country.split(' ').first),
                                          _pillTag(
                                            card.isCompany ? '公司共用' : '個人收藏',
                                          ),
                                        ],
                                      ),
                                    ],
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
                              : Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.fullscreen,
                                        size: 20,
                                        color: Color(0xFF0D2B4E),
                                      ),
                                      tooltip: '橫向全螢幕檢視名片',
                                      onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              CardFullscreenViewer(card: card),
                                        ),
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right, size: 18),
                                  ],
                                ),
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
        ],
      ),
    );
  }

  Widget _pillTag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFE6EEF8),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF0D2B4E),
        ),
      ),
    );
  }
}
