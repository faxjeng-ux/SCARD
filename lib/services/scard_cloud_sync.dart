import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'backup_service.dart';

class CloudAuthResult {
  final String token;
  final String email;
  final String accountId;
  final bool registered;
  final int expiresAt;

  const CloudAuthResult({
    required this.token,
    required this.email,
    required this.accountId,
    required this.registered,
    required this.expiresAt,
  });
}

class CloudAuthUnauthorizedException implements Exception {
  final String message;
  const CloudAuthUnauthorizedException(this.message);
  @override
  String toString() => message;
}

class ScardCloudSync {
  static const String _syncUrl =
      'https://swico-scard.netlify.app/.netlify/functions/scard-sync';

  static String normalizeAccountId(String rawEmail) {
    return rawEmail.trim().toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
  }

  static Map<String, String> authHeaders(String authToken) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $authToken',
      };

  /// 【驗證】以企業信箱與密碼向後端驗證（首次登入自動建立帳號）並取得 Bearer Token
  static Future<CloudAuthResult> authenticate({
    required String email,
    required String password,
    http.Client? client,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || password.length < 6) {
      throw const FormatException('請輸入有效的企業信箱與至少 6 碼登入密碼');
    }
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .post(
            Uri.parse(_syncUrl),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'action': 'auth',
              'email': normalizedEmail,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 15));
      final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (res.statusCode != 200 || body['ok'] != true || body['token'] == null) {
        final msg = (body['error'] ?? '身分驗證失敗 (HTTP ${res.statusCode})').toString();
        if (res.statusCode == 401) {
          throw CloudAuthUnauthorizedException(msg);
        }
        throw Exception(msg);
      }
      return CloudAuthResult(
        token: body['token'] as String,
        email: (body['email'] ?? normalizedEmail) as String,
        accountId: (body['accountId'] ?? normalizeAccountId(normalizedEmail)) as String,
        registered: body['registered'] == true,
        expiresAt: (body['expiresAt'] as num?)?.toInt() ?? 0,
      );
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// 【推送】打包名片成 SCARD_BACKUP_V4 並上傳至雲端
  static Future<bool> pushCurrentCards({
    required String email,
    required String authToken,
    String password = '',
    http.Client? client,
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
    final httpClient = client ?? http.Client();

    try {
      final res = await httpClient
          .post(
            Uri.parse(_syncUrl),
            headers: authHeaders(authToken),
            body: jsonEncode({
              'accountId': accountId,
              'updatedAt': nowTs,
              'backup': backupMap,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (res.statusCode == 200) return true;
      if (res.statusCode == 401 || res.statusCode == 403) {
        throw const CloudAuthUnauthorizedException('登入憑證已過期或無效，請重新輸入密碼驗證');
      }
      if (res.statusCode == 409) {
        throw Exception('雲端已有更新的版本，請先執行拉取同步');
      }
      throw Exception('雲端推送失敗 (HTTP ${res.statusCode})');
    } finally {
      if (client == null) httpClient.close();
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  /// 【拉取】從雲端下載最新加密備份並還原至手機資料庫
  static Future<BackupRestoreResult?> pullAndRestore({
    required String email,
    required String authToken,
    String password = '',
    http.Client? client,
  }) async {
    final accountId = normalizeAccountId(email);
    final uri = Uri.parse('$_syncUrl?accountId=${Uri.encodeComponent(accountId)}');
    final httpClient = client ?? http.Client();
    late http.Response res;
    try {
      res = await httpClient
          .get(uri, headers: {'Authorization': 'Bearer $authToken'})
          .timeout(const Duration(seconds: 30));
    } finally {
      if (client == null) httpClient.close();
    }

    if (res.statusCode == 401 || res.statusCode == 403) {
      throw const CloudAuthUnauthorizedException('登入憑證已過期或無效，請重新輸入密碼驗證');
    }
    if (res.statusCode != 200) {
      throw Exception('雲端拉取失敗 (HTTP ${res.statusCode})');
    }

    final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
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
