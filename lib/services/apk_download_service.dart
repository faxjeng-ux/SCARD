import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;

class ApkDownloadCancelled implements Exception {}

/// Downloads to an isolated temporary directory and removes partial files.
/// Package authenticity is checked by Android's package installer, not here.
class ApkDownloadService {
  static Future<File> download({
    required http.Client client,
    required Uri uri,
    required Directory temporaryDirectory,
    required bool Function() isCancelled,
    void Function(int received, int? total)? onProgress,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('更新下載連結必須使用 HTTPS');
    }
    void checkCancelled() {
      if (isCancelled()) throw ApkDownloadCancelled();
    }

    Directory? workspace;
    IOSink? sink;
    var complete = false;
    try {
      checkCancelled();
      final response =
          await client.send(http.Request('GET', uri)).timeout(timeout);
      checkCancelled();
      if (response.statusCode != 200 ||
          (response.headers['content-type'] ?? '')
              .toLowerCase()
              .contains('text/html')) {
        throw const FormatException('伺服器未回傳 APK，請重試或使用瀏覽器下載');
      }
      workspace = await temporaryDirectory.createTemp('scard_update_');
      final file = File('${workspace.path}/scard_update.apk');
      sink = file.openWrite();
      var received = 0;
      final total = response.contentLength;
      await sink.addStream(response.stream.timeout(timeout).map((chunk) {
        checkCancelled();
        received += chunk.length;
        if (total != null && received > total) {
          throw const FormatException('APK 下載長度與伺服器資訊不符');
        }
        onProgress?.call(received, total);
        return chunk;
      }));
      await sink.flush();
      await sink.close();
      sink = null;
      checkCancelled();
      if (total != null && received != total) {
        throw const FormatException('APK 下載中斷，請重新下載');
      }
      final header = await file.openRead(0, 2).fold<List<int>>(
          <int>[], (bytes, chunk) => bytes..addAll(chunk));
      if (received < 1024 * 1024 ||
          header.length < 2 ||
          header[0] != 0x50 ||
          header[1] != 0x4b) {
        throw const FormatException('下載檔案不是有效的 APK 封裝');
      }
      complete = true;
      return file;
    } finally {
      try {
        await sink?.close();
      } finally {
        if (!complete && workspace != null && await workspace.exists()) {
          await workspace.delete(recursive: true);
        }
      }
    }
  }
}
