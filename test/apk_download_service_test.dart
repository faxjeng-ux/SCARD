import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:s_card/services/apk_download_service.dart';

void main() {
  late Directory temp;
  final bytes = List<int>.filled(1024 * 1024, 0)
    ..[0] = 0x50
    ..[1] = 0x4b;
  setUp(() async => temp = await Directory.systemTemp.createTemp('apk_test_'));
  tearDown(() async => temp.delete(recursive: true));

  Future<File> download(http.Client client,
      {bool Function()? cancelled,
      void Function(int, int?)? onProgress}) {
    addTearDown(client.close);
    return ApkDownloadService.download(
      client: client,
      uri: Uri.parse('https://example.test/update.apk'),
      temporaryDirectory: temp,
      isCancelled: cancelled ?? () => false,
      onProgress: onProgress,
      timeout: const Duration(milliseconds: 100),
    );
  }

  test('valid APK downloads are isolated and preserve exact bytes', () async {
    final client = MockClient((_) async => http.Response.bytes(bytes, 200));
    final first = await download(client);
    final second = await download(client);
    expect(first.path, isNot(second.path));
    expect(await first.readAsBytes(), bytes);
  });

  test('HTML confirmation page is rejected', () async {
    final client = MockClient((_) async => http.Response('<html/>', 200,
        headers: {'content-type': 'text/html'}));
    await expectLater(download(client), throwsFormatException);
    expect(await temp.list().toList(), isEmpty);
  });

  test('truncated response removes partial APK', () async {
    final client = MockClient.streaming((_, __) async =>
        http.StreamedResponse(Stream.value(bytes), 200,
            contentLength: bytes.length + 10));
    await expectLater(download(client), throwsFormatException);
    expect(await temp.list().toList(), isEmpty);
  });

  test('stalled body times out and removes partial APK', () async {
    final controller = StreamController<List<int>>();
    final client = MockClient.streaming((_, __) async =>
        http.StreamedResponse(controller.stream, 200));
    await expectLater(download(client), throwsA(isA<TimeoutException>()));
    await controller.close();
    expect(await temp.list().toList(), isEmpty);
  });

  test('cancellation on last chunk cannot return an installable file', () async {
    var cancelled = false;
    final client = MockClient((_) async => http.Response.bytes(bytes, 200));
    await expectLater(
        download(client,
            cancelled: () => cancelled,
            onProgress: (_, __) => cancelled = true),
        throwsA(isA<ApkDownloadCancelled>()));
    expect(await temp.list().toList(), isEmpty);
  });

  test('stream failure cleans up partial file', () async {
    final client = MockClient.streaming((_, __) async =>
        http.StreamedResponse(Stream<List<int>>.error(StateError('offline')), 200));
    await expectLater(download(client), throwsStateError);
    expect(await temp.list().toList(), isEmpty);
  });
}
