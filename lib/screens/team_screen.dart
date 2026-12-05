import 'dart:io';
import 'package:flutter/material.dart';
import '../models/business_card.dart';
import '../services/database_service.dart';
import '../services/vcard_service.dart';
import 'card_detail_screen.dart';

class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  List<BusinessCard> _companyCards = [];
  String _selectedPlant = 'all';

  @override
  void initState() {
    super.initState();
    _loadTeamCards();
  }

  Future<void> _loadTeamCards() async {
    final all = await DatabaseService.instance.getAllCards(
      scopeFilter: BusinessCard.scopeCompany,
    );
    if (!mounted) return;
    setState(() {
      if (_selectedPlant == 'all') {
        _companyCards = all;
      } else {
        _companyCards = all
            .where((c) => c.groupName.contains(_selectedPlant))
            .toList();
      }
    });
  }

  Future<void> _shareTeamBatch() async {
    if (_companyCards.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('目前此廠區尚無公司共用名片可分享')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('SWICO 資安外傳確認'),
        content: Text(
          '即將分享 ${_companyCards.length} 筆「公司共用名片」至 LINE 團隊群組，請確認接收對象為公司授權同仁。',
        ),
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
    if (ok == true) {
      await VCardService.exportBatchAndShare(
        _companyCards,
        label: _selectedPlant == 'all' ? 'SWICO 團隊名片' : '$_selectedPlant 團隊名片',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SWICO 團隊共用名片'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: '分享團隊名片至 LINE',
            onPressed: _shareTeamBatch,
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                _plantChip('all', '全部廠區'),
                _plantChip('TWSW', '1. TWSW 台灣廠區'),
                _plantChip('VNSW', '2. VNSW 越南崇瑋'),
                _plantChip('VPSW', '3. VPSW 永福崇瑋'),
              ],
            ),
          ),
          Expanded(
            child: _companyCards.isEmpty
                ? const Center(
                    child: Text(
                      '此廠區尚無「公司共用」名片\n請於掃描或詳情頁切換為公司共用',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _companyCards.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final card = _companyCards[index];
                      return Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.grey.shade300),
                        ),
                        child: ListTile(
                          leading: card.avatarPath.isNotEmpty &&
                                  File(card.avatarPath).existsSync()
                              ? CircleAvatar(
                                  backgroundImage:
                                      FileImage(File(card.avatarPath)),
                                )
                              : Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE6EEF8),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _monogram(card.name),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0D2B4E),
                                    ),
                                  ),
                                ),
                          title: Text(
                            card.name.isEmpty ? '未命名聯絡人' : card.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              card.company,
                              card.title,
                              if (card.ownerName.isNotEmpty) '建檔：${card.ownerName}',
                            ].where((e) => e.isNotEmpty).join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            final changed = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    CardDetailScreen(card: card, isNew: false),
                              ),
                            );
                            if (changed == true) _loadTeamCards();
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

  Widget _plantChip(String key, String label) {
    final selected = _selectedPlant == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) {
          setState(() => _selectedPlant = key);
          _loadTeamCards();
        },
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
}
