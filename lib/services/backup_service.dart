import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/business_card.dart';
import 'database_service.dart';
import 'security_service.dart';

class BackupService {
  static Future<Directory> _backupDir() async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDir.path, 'backups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 檢查是否到達週期備份時間，若到期則於本機自動產生備份檔並保留最近 5 份
  static Future<File?> runPeriodicBackupIfDue() async {
    final security = SecurityService.instance;
    final days = security.backupIntervalDays;
    if (days <= 0) return null;

    final last = security.lastBackupAt;
    if (last != null && DateTime.now().difference(last).inDays < days) {
      return null;
    }

    final cards = await DatabaseService.instance.getAllCards();
    if (cards.isEmpty) return null;

    final file = await createBackupFile(includeImages: true, prefix: 'auto');
    await security.markBackupCompleted();
    await _pruneOldBackups(keepLatest: 5);
    return file;
  }

  /// 建立完整 JSON 備份檔（含名片資料與 Base64 圖片，支援跨 Android/iOS 還原）
  static Future<File> createBackupFile({
    bool includeImages = true,
    String prefix = 'manual',
  }) async {
    final cards = await DatabaseService.instance.getAllCards();
    final exportedList = <Map<String, dynamic>>[];

    for (final card in cards) {
      final map = card.toMap();
      map.remove('id');
      if (includeImages &&
          card.imagePath.isNotEmpty &&
          await File(card.imagePath).exists()) {
        try {
          final bytes = await File(card.imagePath).readAsBytes();
          map['image_base64'] = base64Encode(bytes);
        } catch (_) {}
      }
      exportedList.add(map);
    }

    final payload = {
      'app': 'S-CARD',
      'version': 2,
      'exported_at': DateTime.now().toIso8601String(),
      'count': exportedList.length,
      'cards': exportedList,
    };

    final dir = await _backupDir();
    final now = DateTime.now();
    final tag =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File(p.join(dir.path, 'scard_${prefix}_$tag.json'));
    await file.writeAsString(jsonEncode(payload), encoding: utf8);
    return file;
  }

  /// 分享備份檔至 LINE / 雲端硬碟 / iCloud / NAS
  static Future<void> exportAndShareBackup() async {
    final file = await createBackupFile(includeImages: true, prefix: 'export');
    await SecurityService.instance.markBackupCompleted();
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/json')],
      text: 'S-CARD 崇瑋名片庫完整備份檔（可於 App 設定中還原）',
      subject: 'S-CARD 企業名片備份檔',
    );
  }

  /// 列出本機所有自動/手動備份檔案（由新到舊）
  static Future<List<File>> listLocalBackups() async {
    final dir = await _backupDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }

  /// 從 JSON 備份檔還原名片與圖片至本機資料庫（自動略過重複）
  static Future<({int restored, int skipped})> restoreFromFile(File file) async {
    final content = await file.readAsString(encoding: utf8);
    final data = jsonDecode(content) as Map<String, dynamic>;
    final rawCards = (data['cards'] as List<dynamic>?) ?? [];

    final appDir = await getApplicationDocumentsDirectory();
    final cardsDir = Directory(p.join(appDir.path, 'cards'));
    if (!await cardsDir.exists()) {
      await cardsDir.create(recursive: true);
    }

    int restored = 0;
    int skipped = 0;

    for (final item in rawCards) {
      final map = Map<String, dynamic>.from(item as Map);
      final imgBase64 = map.remove('image_base64') as String?;
      String restoredImgPath = '';

      if (imgBase64 != null && imgBase64.isNotEmpty) {
        try {
          final bytes = base64Decode(imgBase64);
          final outPath = p.join(
            cardsDir.path,
            'restored_${DateTime.now().microsecondsSinceEpoch}.jpg',
          );
          await File(outPath).writeAsBytes(bytes);
          restoredImgPath = outPath;
        } catch (_) {}
      }

      final card = BusinessCard.fromMap(map).copyWith(
        imagePath: restoredImgPath,
      );
      final ok = await DatabaseService.instance.insertIfNotDuplicate(card);
      if (ok) {
        restored++;
      } else {
        skipped++;
      }
    }

    return (restored: restored, skipped: skipped);
  }

  static Future<void> _pruneOldBackups({int keepLatest = 5}) async {
    final dir = await _backupDir();
    final autoFiles = dir
        .listSync()
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('scard_auto_'))
        .toList();
    autoFiles.sort(
      (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );
    if (autoFiles.length > keepLatest) {
      for (final old in autoFiles.sublist(keepLatest)) {
        try {
          await old.delete();
        } catch (_) {}
      }
    }
  }
}
