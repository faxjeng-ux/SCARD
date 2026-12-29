import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'security_service.dart';
import 'apk_download_service.dart';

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
  static bool _downloadInProgress = false;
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
    if (!context.mounted || _downloadInProgress) return;
    _downloadInProgress = true;
    final progress = ValueNotifier<double?>(null);
    final statusText = ValueNotifier<String>('正在連線至更新伺服器...');
    var cancelled = false;
    final client = http.Client();
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('下載新版 S-CARD'),
          content: ValueListenableBuilder<double?>(
            valueListenable: progress,
            builder: (_, value, __) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: value),
                const SizedBox(height: 12),
                ValueListenableBuilder<String>(
                  valueListenable: statusText,
                  builder: (_, text, __) => Text(text),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                cancelled = true;
                statusText.value = '正在取消下載...';
                client.close();
              },
              child: const Text('取消'),
            ),
          ],
        ),
      ),
    );
    void closeDownloadDialog() {
      // Remove only our own route, including when the installer throws later.
      if (route.isActive && navigator.mounted) navigator.removeRoute(route);
    }

    navigator.push(route);
    try {
      final file = await ApkDownloadService.download(
        client: client,
        uri: Uri.parse(apkUrl),
        temporaryDirectory: await getTemporaryDirectory(),
        isCancelled: () => cancelled || !context.mounted || !route.isActive,
        onProgress: (received, total) {
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          progress.value = total != null && total > 0 ? received / total : null;
          statusText.value = total != null && total > 0
              ? '已下載 $mb MB / ${(total / (1024 * 1024)).toStringAsFixed(1)} MB'
              : '已下載 $mb MB...';
        },
      );
      closeDownloadDialog();
      if (cancelled || !context.mounted) return;
      final result = await OpenFilex.open(file.path);
      if (context.mounted && result.type != ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(
            '無法自動開啟安裝程式（${result.message}），請確認已允許「安裝未知應用程式」。',
          )),
        );
      }
    } catch (e) {
      closeDownloadDialog();
      if (!cancelled && e is! ApkDownloadCancelled && context.mounted) {
        _showRetryDialog(context, apkUrl, e.toString());
      }
    } finally {
      client.close();
      closeDownloadDialog();
      await route.completed;
      progress.dispose();
      statusText.dispose();
      _downloadInProgress = false;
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
