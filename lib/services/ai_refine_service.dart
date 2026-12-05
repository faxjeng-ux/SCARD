import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/business_card.dart';
import 'security_service.dart';

class AiFieldDiff {
  final String key;
  final String label;
  final String before;
  final String after;

  const AiFieldDiff({
    required this.key,
    required this.label,
    required this.before,
    required this.after,
  });
}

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
若無法確定某欄位請留空字串 ""，不要猜測或編造；僅輸出合法 JSON，不要其他說明。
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

    // 空字串保護：若 AI 回傳空字串或 null，一律保留原本的值
    String pick(String key, String fallback) {
      final val = (parsed[key] ?? '').toString().trim();
      return val.isNotEmpty ? val : fallback;
    }

    return current.copyWith(
      name: pick('name', current.name),
      title: pick('title', current.title),
      company: pick('company', current.company),
      mobile: pick('mobile', current.mobile),
      phone: pick('phone', current.phone),
      fax: pick('fax', current.fax),
      email: pick('email', current.email),
      website: pick('website', current.website),
      address: pick('address', current.address),
    );
  }

  static List<AiFieldDiff> computeDiff(
    BusinessCard before,
    BusinessCard after,
  ) {
    final pairs = <(String, String, String, String)>[
      ('name', '姓名', before.name, after.name),
      ('title', '職稱', before.title, after.title),
      ('company', '公司名稱', before.company, after.company),
      ('mobile', '手機', before.mobile, after.mobile),
      ('phone', '公司電話', before.phone, after.phone),
      ('fax', '傳真', before.fax, after.fax),
      ('email', 'Email', before.email, after.email),
      ('website', '網站', before.website, after.website),
      ('address', '地址', before.address, after.address),
    ];

    return [
      for (final p in pairs)
        if (p.$3.trim() != p.$4.trim() && p.$4.trim().isNotEmpty)
          AiFieldDiff(
            key: p.$1,
            label: p.$2,
            before: p.$3.trim(),
            after: p.$4.trim(),
          ),
    ];
  }
}
