import 'dart:io';
import 'package:flutter/material.dart';
import '../models/business_card.dart';
import '../services/backup_service.dart';
import '../services/database_service.dart';
import '../services/security_service.dart';
import '../services/vcard_service.dart';
import 'card_detail_screen.dart';

class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  final _security = SecurityService.instance;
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
      plantFilter: _selectedPlant,
    );
    if (!mounted) return;
    setState(() => _companyCards = all);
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

  Future<void> _openHandoverDialog() async {
    if (!_security.canManageHandover) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('僅「廠區主管」或「系統管理員」可執行離職交接')),
      );
      return;
    }

    final owners = _companyCards
        .map((c) => c.ownerName.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    if (owners.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('目前公司共用名片尚無建檔人員可移交')),
      );
      return;
    }

    String fromOwner = owners.first;
    final toCtrl = TextEditingController(text: _security.employeeName);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('離職交接／批次移轉歸屬'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '將離職或調動同仁名下的「公司共用名片」批次移交給接任同仁，並自動寫入異動紀錄。',
                style: TextStyle(fontSize: 12.5, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: fromOwner,
                decoration: const InputDecoration(labelText: '原建檔人員（移出）'),
                items: owners
                    .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => fromOwner = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: toCtrl,
                decoration: const InputDecoration(labelText: '接任同仁姓名（移入）'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('確認移交'),
            ),
          ],
        ),
      ),
    );

    final toOwner = toCtrl.text.trim();
    toCtrl.dispose();
    if (confirm != true || toOwner.isEmpty || fromOwner == toOwner) return;

    final count = await DatabaseService.instance.reassignOwnerCards(
      fromOwner: fromOwner,
      toOwner: toOwner,
      operatorName: _security.employeeName,
    );
    await _loadTeamCards();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已完成交接：共移轉 $count 筆名片給 $toOwner')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final syncConfigured = _security.syncEndpoint.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SWICO 團隊共用名片'),
        actions: [
          if (_security.canManageHandover)
            IconButton(
              icon: const Icon(Icons.swap_horiz_outlined),
              tooltip: '離職交接／批次移轉',
              onPressed: _openHandoverDialog,
            ),
          if (_security.canBatchExport) ...[
            IconButton(
              icon: const Icon(Icons.backup_outlined),
              tooltip: '匯出團隊加密封包 (.scard)',
              onPressed: () => BackupService.exportAndShareBackup(),
            ),
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: '分享團隊名片至 LINE',
              onPressed: _shareTeamBatch,
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFE6EEF8),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified_user_outlined,
                    size: 18, color: Color(0xFF0D2B4E)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '權限：${_security.roleLabel}（${_security.employeePlantCode}）· '
                    '${syncConfigured ? '已綁定中央同步' : '本機＋加密封包協作'}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0D2B4E),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: Row(
              children: [
                _plantChip('all', '全部廠區'),
                _plantChip('TWSW', 'TWSW｜台灣廠區'),
                _plantChip('VNSW', 'VNSW｜越南崇瑋'),
                _plantChip('VPSW', 'VPSW｜永福崇瑋'),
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
                                    BusinessCard.monogram(card.name),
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
                              if (card.plantBadge.isNotEmpty) card.plantBadge,
                              if (card.department.isNotEmpty) card.department,
                              card.title,
                              if (card.ownerName.isNotEmpty)
                                '建檔：${card.ownerName}',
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
