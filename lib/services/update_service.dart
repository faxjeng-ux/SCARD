import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'security_service.dart';

class AppUpdateInfo {
  final String version;
  final int buildNumber;
  final String apkUrl;
  final String iosUrl;
  final String notes;

  AppUpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.apkUrl,
    required this.iosUrl,
    required this.notes,
  });
}

class UpdateService {
  static Future<String> getCurrentVersionLabel() async {
    final info = await PackageInfo.fromPlatform();
    return 'v${info.version} (${info.buildNumber})';
  }

  static Future<void> checkForUpdate(
    BuildContext context, {
    bool silentIfLatest = false,
  }) async {
    final manifestUrl = SecurityService.instance.updateManifestUrl;
    if (manifestUrl.isEmpty) {
      if (!silentIfLatest && context.mounted) {
        _showDriveFolderDialog(context);
      }
      return;
    }

    try {
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 1;

      final resp = await http
          .get(Uri.parse(manifestUrl))
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}');
      }

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final remoteBuild = (data['build'] as num?)?.toInt() ?? 0;
      final remoteVersion = (data['version'] ?? '') as String;
      final apkUrl = (data['apk_url'] ?? '') as String;
      final iosUrl = (data['ios_url'] ?? '') as String;
      final notes = (data['notes'] ?? '包含效能與辨識優化') as String;

      if (!context.mounted) return;
      if (remoteBuild > currentBuild) {
        final update = AppUpdateInfo(
          version: remoteVersion,
          buildNumber: remoteBuild,
          apkUrl: apkUrl,
          iosUrl: iosUrl,
          notes: notes,
        );
        _showUpdateAvailableDialog(context, info.version, update);
      } else if (!silentIfLatest) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('目前已是最新版本 v${info.version}')),
        );
      }
    } catch (e) {
      if (!silentIfLatest && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('檢查更新失敗：$e')),
        );
      }
    }
  }

  static void _showDriveFolderDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('前往 SWICO 更新資料夾'),
        content: const Text(
          '尚未設定 version.json 自動檢查連結。\n您可以直接開啟 SWICO Google Drive 更新資料夾查看最新版本。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('關閉'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final uri = Uri.parse(SecurityService.defaultDriveFolderUrl);
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            },
            child: const Text('開啟 Google Drive'),
          ),
        ],
      ),
    );
  }

  static void _showUpdateAvailableDialog(
    BuildContext context,
    String currentVersion,
    AppUpdateInfo update,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('發現新版本 v${update.version}'),
        content: Text(
          '目前版本：v$currentVersion\n最新版本：v${update.version} (${update.buildNumber})\n\n更新說明：\n${update.notes}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('稍後再說'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (Platform.isAndroid && update.apkUrl.isNotEmpty) {
                await _downloadAndInstallApk(context, update.apkUrl);
              } else {
                final target = Platform.isIOS && update.iosUrl.isNotEmpty
                    ? update.iosUrl
                    : SecurityService.defaultDriveFolderUrl;
                await launchUrl(
                  Uri.parse(target),
                  mode: LaunchMode.externalApplication,
                );
              }
            },
            child: Text(Platform.isAndroid ? '立即下載並安裝' : '前往更新頁面'),
          ),
        ],
      ),
    );
  }

  static Future<void> _downloadAndInstallApk(
    BuildContext context,
    String apkUrl,
  ) async {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('正在從 Google Drive 下載新版 APK...')),
    );
    try {
      final resp = await http
          .get(Uri.parse(apkUrl))
          .timeout(const Duration(minutes: 2));
      final contentType = (resp.headers['content-type'] ?? '').toLowerCase();
      // 若 Google Drive 回傳大檔病毒掃描警告網頁，改用系統瀏覽器開啟下載
      if (resp.statusCode != 200 || contentType.contains('text/html')) {
        await launchUrl(
          Uri.parse(apkUrl),
          mode: LaunchMode.externalApplication,
        );
        return;
      }
      final dir = await getTemporaryDirectory();
      final apkFile = File(p.join(dir.path, 'scard_update.apk'));
      await apkFile.writeAsBytes(resp.bodyBytes);
      await OpenFilex.open(apkFile.path);
    } catch (_) {
      await launchUrl(
        Uri.parse(apkUrl),
        mode: LaunchMode.externalApplication,
      );
    }
  }
}
