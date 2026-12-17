import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'backup_service.dart';

class ScardCloudSync {
  static const String _syncUrl =
      'https://swico-scard.netlify.app/.netlify/functions/scard-sync';
  static const String _syncSecret = 'SwicoScardSync2026!';

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'X-Sync-Secret': _syncSecret,
      };

  static String normalizeAccountId(String rawEmail) {
    return rawEmail.trim().toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
  }

  /// 【推送】打包名片成 SCARD_BACKUP_V4 並上傳至 GitHub 雲端
  static Future<bool> pushCurrentCards({
    required String email,
    String password = '',
  }) async {
    final accountId = normalizeAccountId(email);
    final file = await BackupService.createBackupFile(
      includeImages: true,
      prefix: 'cloud_sync',
      password: password,
    );
    final jsonStr = await file.readAsString(encoding: utf8);
    final backupMap = jsonDecode(jsonStr) as Map<String, dynamic>;
    final nowTs = DateTime.now().millisecondsSinceEpoch;

    final res = await http.post(
      Uri.parse(_syncUrl),
      headers: _headers,
      body: jsonEncode({
        'accountId': accountId,
        'updatedAt': nowTs,
        'backup': backupMap,
      }),
    );

    try {
      await file.delete();
    } catch (_) {}

    if (res.statusCode == 200) return true;
    if (res.statusCode == 409) {
      throw Exception('雲端已有更新的版本，請先執行拉取同步');
    }
    throw Exception('雲端推送失敗 (HTTP ${res.statusCode}): ${res.body}');
  }

  /// 【拉取】從雲端下載最新加密備份並還原至手機資料庫
  static Future<BackupRestoreResult?> pullAndRestore({
    required String email,
    String password = '',
  }) async {
    final accountId = normalizeAccountId(email);
    final uri = Uri.parse('$_syncUrl?accountId=${Uri.encodeComponent(accountId)}');
    final res = await http.get(uri, headers: {'X-Sync-Secret': _syncSecret});

    if (res.statusCode != 200) {
      throw Exception('雲端拉取失敗 (HTTP ${res.statusCode})');
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (body['exists'] != true || body['data']?['backup'] == null) {
      return null;
    }

    final tempDir = await getTemporaryDirectory();
    final tempFile = File('${tempDir.path}/scard_cloud_restore.scard');
    await tempFile.writeAsString(
      jsonEncode(body['data']['backup']),
      encoding: utf8,
    );

    final result = await BackupService.restoreFromFile(
      tempFile,
      password: password,
    );
    try {
      await tempFile.delete();
    } catch (_) {}

    return result;
  }
}
