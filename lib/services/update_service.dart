import 'dart:async';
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
    final manifestUrl = SecurityService.instance.effectiveManifestUrl;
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
          .timeout(const Duration(seconds: 12));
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
          '尚未綁定公司 version.json 自動檢查連結。\n您可以直接開啟 SWICO Google Drive 更新資料夾下載最新版本。',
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
    final progress = ValueNotifier<double?>(null);
    final statusText = ValueNotifier<String>('正在連線至更新伺服器...');
    bool cancelled = false;
    final client = http.Client();

    if (!context.mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('下載新版 S-CARD'),
        content: ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (_, val, __) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(value: val),
              const SizedBox(height: 12),
              ValueListenableBuilder<String>(
                valueListenable: statusText,
                builder: (_, text, __) => Text(
                  text,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              cancelled = true;
              client.close();
              Navigator.pop(ctx);
            },
            child: const Text('取消'),
          ),
        ],
      ),
    );

    try {
      final request = http.Request('GET', Uri.parse(apkUrl));
      final streamed =
          await client.send(request).timeout(const Duration(seconds: 30));

      final contentType =
          (streamed.headers['content-type'] ?? '').toLowerCase();
      if (streamed.statusCode != 200 || contentType.contains('text/html')) {
        throw Exception('伺服器回傳非 APK 檔案（可能需透過瀏覽器確認大檔下載）');
      }

      final total = streamed.contentLength ?? 0;
      int received = 0;
      final dir = await getTemporaryDirectory();
      final apkFile = File(p.join(dir.path, 'scard_update.apk'));
      final sink = apkFile.openWrite();

      await for (final chunk in streamed.stream) {
        if (cancelled) {
          await sink.close();
          return;
        }
        sink.add(chunk);
        received += chunk.length;
        final mb = (received / (1024 * 1024)).toStringAsFixed(1);
        if (total > 0) {
          progress.value = received / total;
          final totalMb = (total / (1024 * 1024)).toStringAsFixed(1);
          statusText.value = '已下載 $mb MB / $totalMb MB';
        } else {
          statusText.value = '已下載 $mb MB...';
        }
      }
      await sink.flush();
      await sink.close();

      // 驗證 APK 完整性（必須為 ZIP/APK 'PK' 檔頭且大於 1 MB）
      final size = await apkFile.length();
      final header = await apkFile.openRead(0, 2).first;
      final isZipHeader =
          header.length >= 2 && header[0] == 0x50 && header[1] == 0x4B;
      if (!isZipHeader || size < 1024 * 1024) {
        throw Exception('下載的 APK 檔案不完整（${(size / 1024).round()} KB）');
      }

      if (context.mounted) Navigator.pop(context);

      final result = await OpenFilex.open(apkFile.path);
      if (context.mounted && result.type != ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '無法自動開啟安裝程式（${result.message}），請確認已允許「安裝未知應用程式」。',
            ),
          ),
        );
      }
    } catch (e) {
      if (cancelled || !context.mounted) return;
      Navigator.pop(context);
      _showRetryDialog(context, apkUrl, e.toString());
    } finally {
      client.close();
      progress.dispose();
      statusText.dispose();
    }
  }

  static void _showRetryDialog(
    BuildContext context,
    String apkUrl,
    String reason,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('更新下載未完成'),
        content: Text(
          '$reason\n\n您可以重試下載，或改用手機瀏覽器開啟 Google Drive 下載 APK。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          OutlinedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await launchUrl(
                Uri.parse(apkUrl),
                mode: LaunchMode.externalApplication,
              );
            },
            child: const Text('瀏覽器下載'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _downloadAndInstallApk(context, apkUrl);
            },
            child: const Text('重試'),
          ),
        ],
      ),
    );
  }
}
