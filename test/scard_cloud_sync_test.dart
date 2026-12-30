import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:s_card/services/scard_cloud_sync.dart';

void main() {
  test('authenticate rejects short passwords before network call', () async {
    final client = MockClient((_) async => fail('must not hit network'));
    await expectLater(
      ScardCloudSync.authenticate(
        email: 'jerry@swicovp.com',
        password: '123',
        client: client,
      ),
      throwsFormatException,
    );
  });

  test('authenticate sends action=auth and returns bearer token', () async {
    late Map<String, dynamic> sentBody;
    final client = MockClient((req) async {
      sentBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'ok': true,
          'registered': true,
          'token': 'hdr.sig',
          'email': 'jerry@swicovp.com',
          'accountId': 'jerryswicovpcom',
          'expiresAt': 1700000000000,
        }),
        200,
      );
    });

    final result = await ScardCloudSync.authenticate(
      email: ' Jerry@SwicoVP.com ',
      password: 'secret-password',
      client: client,
    );
    expect(sentBody['action'], 'auth');
    expect(sentBody['email'], 'jerry@swicovp.com');
    expect(result.token, 'hdr.sig');
    expect(result.registered, isTrue);
  });

  test('authenticate throws CloudAuthUnauthorizedException on 401', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({'error': '信箱或密碼錯誤'}),
        401,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    await expectLater(
      ScardCloudSync.authenticate(
        email: 'jerry@swicovp.com',
        password: 'wrong-password',
        client: client,
      ),
      throwsA(isA<CloudAuthUnauthorizedException>()),
    );
  });

  test('authHeaders uses Bearer token without legacy shared secret', () {
    final headers = ScardCloudSync.authHeaders('tok.sig');
    expect(headers['Authorization'], 'Bearer tok.sig');
    expect(headers.containsKey('X-Sync-Secret'), isFalse);
  });
}
