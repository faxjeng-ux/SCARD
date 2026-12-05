import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/business_card.dart';
import 'security_service.dart';

/// 選配：連上公司內網或 VPN 時，呼叫工作站 Ollama (gemma4:12b) 精修四語複雜名片欄位
class AiRefineService {
  static Future<BusinessCard?> refineWithLocalOllama(
    BusinessCard current,
  ) async {
    final endpoint = SecurityService.instance.ollamaEndpoint;
    if (endpoint.isEmpty || current.rawText.trim().isEmpty) return null;

    final baseUrl = endpoint.endsWith('/')
        ? endpoint.substring(0, endpoint.length - 1)
        : endpoint;

    final prompt = '''
請將以下多語名片 OCR 文字（可能包含繁體中文、簡體中文、英文、越文）解析為純 JSON，欄位如下：
{"name":"","title":"","company":"","mobile":"","phone":"","fax":"","email":"","website":"","address":""}
僅輸出合法 JSON，不要其他說明。
OCR 文字：
${current.rawText}
''';

    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/generate'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'model': 'gemma4:12b',
            'prompt': prompt,
            'stream': false,
            'format': 'json',
            'keep_alive': 0,
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (resp.statusCode != 200) return null;
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawJson = (body['response'] ?? '') as String;
    final parsed = jsonDecode(rawJson) as Map<String, dynamic>;

    return current.copyWith(
      name: (parsed['name'] ?? current.name).toString(),
      title: (parsed['title'] ?? current.title).toString(),
      company: (parsed['company'] ?? current.company).toString(),
      mobile: (parsed['mobile'] ?? current.mobile).toString(),
      phone: (parsed['phone'] ?? current.phone).toString(),
      fax: (parsed['fax'] ?? current.fax).toString(),
      email: (parsed['email'] ?? current.email).toString(),
      website: (parsed['website'] ?? current.website).toString(),
      address: (parsed['address'] ?? current.address).toString(),
    );
  }
}
