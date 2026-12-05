import 'dart:io';
import 'package:flutter/material.dart';
import '../models/business_card.dart';
import '../services/database_service.dart';
import 'card_detail_screen.dart';

class BatchReviewScreen extends StatefulWidget {
  final List<BusinessCard> cards;

  const BatchReviewScreen({super.key, required this.cards});

  @override
  State<BatchReviewScreen> createState() => _BatchReviewScreenState();
}

class _BatchReviewScreenState extends State<BatchReviewScreen> {
  late List<BusinessCard> _items;
  late String _batchScope;
  final _groupCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.cards);
    _batchScope = _items.isNotEmpty
        ? _items.first.scope
        : BusinessCard.scopeCompany;
  }

  @override
  void dispose() {
    _groupCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAll() async {
    setState(() => _saving = true);
    int savedCount = 0;
    for (final card in _items) {
      final finalCard = card.copyWith(
        scope: _batchScope,
        groupName: _batchScope == BusinessCard.scopeCompany
            ? _groupCtrl.text.trim()
            : '',
      );
      await DatabaseService.instance.insertCard(finalCard);
      savedCount++;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已批次儲存 $savedCount 張名片')),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('批次辨識確認 (${_items.length} 張)'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: BusinessCard.scopeCompany,
                        label: Text('整批存為「公司共用」'),
                        icon: Icon(Icons.business_outlined),
                      ),
                      ButtonSegment(
                        value: BusinessCard.scopePersonal,
                        label: Text('整批存為「個人」'),
                        icon: Icon(Icons.person_outline),
                      ),
                    ],
                    selected: {_batchScope},
                    onSelectionChanged: (s) {
                      setState(() => _batchScope = s.first);
                    },
                  ),
                ),
                if (_batchScope == BusinessCard.scopeCompany) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _groupCtrl,
                    decoration: const InputDecoration(
                      labelText: '整批群組 / 廠區標籤（選填，如：VN-VP 展會）',
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              itemCount: _items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final card = _items[index];
                return ListTile(
                  leading: card.imagePath.isNotEmpty &&
                          File(card.imagePath).existsSync()
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.file(
                            File(card.imagePath),
                            width: 64,
                            height: 40,
                            fit: BoxFit.cover,
                          ),
                        )
                      : const CircleAvatar(child: Icon(Icons.contact_mail)),
                  title: Text(
                    card.name.isEmpty ? '未辨識出姓名（點擊編輯）' : card.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    [card.company, card.mobile.isNotEmpty ? card.mobile : card.phone]
                        .where((e) => e.isNotEmpty)
                        .join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => setState(() => _items.removeAt(index)),
                  ),
                  onTap: () async {
                    // 單張檢視與微調後更新於批次清單
                    final edited = await Navigator.push<BusinessCard>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CardDetailScreen(
                          card: card,
                          isNew: true,
                          returnDraftOnly: true,
                        ),
                      ),
                    );
                    if (edited != null) {
                      setState(() => _items[index] = edited);
                    }
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: (_items.isEmpty || _saving) ? null : _saveAll,
                  icon: const Icon(Icons.save_alt),
                  label: Text('全部儲存 (${_items.length} 張)'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
