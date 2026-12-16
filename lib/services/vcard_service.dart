import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/business_card.dart';

class VCardService {
  static Future<void> exportAndShare(
    BusinessCard card, {
    bool includeNotes = false,
  }) async {
    final dir = await getTemporaryDirectory();
    final safeName = (card.name.isEmpty ? 'contact' : card.name)
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File(p.join(dir.path, '$safeName.vcf'));
    await file.writeAsString(
      card.toVCard(includeNotes: includeNotes),
      encoding: utf8,
    );

    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'text/vcard')],
      text: card.toLineShareText(includeNotes: includeNotes),
      subject: '${card.name} 的名片資訊',
    );
  }

  static Future<void> shareTextOnly(
    BusinessCard card, {
    bool includeNotes = false,
  }) async {
    await Share.share(
      card.toLineShareText(includeNotes: includeNotes),
      subject: '${card.name} 的名片資訊',
    );
  }

  static Future<void> exportBatchAndShare(
    List<BusinessCard> cards, {
    String label = '全部名片',
  }) async {
    if (cards.isEmpty) return;
    final dir = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final file = File(p.join(dir.path, 'scard_${timestamp}.vcf'));
    final content = cards.map((c) => c.toVCard()).join('\n');
    await file.writeAsString(content, encoding: utf8);

    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'text/vcard')],
      text: '【S-CARD $label】共 ${cards.length} 張名片，下載後可使用「S-CARD 崇瑋名片通」匯入 App 共同瀏覽。',
      subject: 'S-CARD $label批次匯出 (${cards.length} 筆)',
    );
  }

  /// 解析名片王或系統匯出的 .vcf（支援 QUOTED-PRINTABLE 中文解碼）
  static List<BusinessCard> parseVCards(
    String content, {
    String fallbackScope = BusinessCard.scopePersonal,
  }) {
    final cards = <BusinessCard>[];
    // 處理標準折行與 Quoted-Printable 軟換行 (=\r\n)
    final unfolded = content
        .replaceAll('=\r\n', '')
        .replaceAll('=\n', '')
        .replaceAll('\r\n ', '')
        .replaceAll('\r\n\t', '')
        .replaceAll('\n ', '')
        .replaceAll('\n\t', '');

    final blocks = unfolded.split(RegExp(r'END:VCARD', caseSensitive: false));

    for (final rawBlock in blocks) {
      if (!rawBlock.toUpperCase().contains('BEGIN:VCARD')) continue;

      String scope = fallbackScope;
      String groupName = '';
      String name = '', company = '', title = '', mobile = '';
      String phone = '', fax = '', email = '', website = '';
      String address = '', notes = '';

      final lines = rawBlock.split(RegExp(r'\r?\n'));
      for (final line in lines) {
        final colonIdx = line.indexOf(':');
        if (colonIdx <= 0) continue;

        final keyPart = line.substring(0, colonIdx).toUpperCase();
        var rawValue = line.substring(colonIdx + 1).trim();
        if (keyPart.contains('QUOTED-PRINTABLE')) {
          rawValue = _decodeQuotedPrintable(rawValue);
        }
        final value = _unescapeVCard(rawValue);
        if (value.isEmpty) continue;

        final propName = keyPart.split(';').first;
        switch (propName) {
          case 'FN':
            name = value;
            break;
          case 'N':
            if (name.isEmpty) name = value.replaceAll(';', ' ').trim();
            break;
          case 'ORG':
            company = value.replaceAll(';', ' ').trim();
            break;
          case 'TITLE':
            title = value;
            break;
          case 'TEL':
            if (keyPart.contains('FAX')) {
              if (fax.isEmpty) fax = value;
            } else if (keyPart.contains('CELL') || keyPart.contains('IPHONE')) {
              if (mobile.isEmpty) mobile = value;
            } else {
              if (phone.isEmpty) {
                phone = value;
              } else if (mobile.isEmpty) {
                mobile = value;
              }
            }
            break;
          case 'EMAIL':
            if (email.isEmpty) email = value;
            break;
          case 'URL':
            if (website.isEmpty) website = value;
            break;
          case 'ADR':
            final cleanedAddr = value
                .split(';')
                .where((part) => part.trim().isNotEmpty)
                .join(' ');
            if (address.isEmpty && cleanedAddr.isNotEmpty) {
              address = cleanedAddr;
            }
            break;
          case 'NOTE':
            notes = value;
            break;
          case 'CATEGORIES':
            final tags = value
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            for (final tag in tags) {
              final upper = tag.toUpperCase();
              if (upper == 'COMPANY') {
                scope = BusinessCard.scopeCompany;
              } else if (upper == 'PERSONAL') {
                scope = BusinessCard.scopePersonal;
              } else if (groupName.isEmpty) {
                groupName = tag;
              }
            }
            break;
        }
      }

      if (name.isNotEmpty ||
          company.isNotEmpty ||
          mobile.isNotEmpty ||
          email.isNotEmpty) {
        cards.add(
          BusinessCard(
            scope: scope,
            groupName: groupName,
            name: name,
            company: company,
            title: title,
            mobile: mobile,
            phone: phone,
            fax: fax,
            email: email,
            website: website,
            address: address,
            notes: notes,
          ),
        );
      }
    }
    return cards;
  }

  /// 解析名片王匯出的 .xlsx 檔案（支援 export_data 41 欄格式）
  static List<BusinessCard> parseExcel(
    Uint8List bytes, {
    String fallbackScope = BusinessCard.scopePersonal,
    String defaultPlantCode = '',
    String defaultOwnerName = '',
  }) {
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) return [];
    final sheetName = excel.tables.containsKey('export_data')
        ? 'export_data'
        : excel.tables.keys.first;
    final sheet = excel.tables[sheetName];
    if (sheet == null || sheet.rows.length < 2) return [];

    final rows = sheet.rows.map((row) {
      return row.map((cell) {
        final val = cell?.value;
        return val == null ? '' : val.toString().trim();
      }).toList();
    }).toList();

    return _rowsToBusinessCards(
      rows,
      fallbackScope: fallbackScope,
      defaultPlantCode: defaultPlantCode,
      defaultOwnerName: defaultOwnerName,
    );
  }

  /// 解析名片王匯出的 .csv 檔案（支援繁/簡/英文與名片王 41 欄表頭自動對應）
  static List<BusinessCard> parseCsv(
    String content, {
    String fallbackScope = BusinessCard.scopePersonal,
    String defaultPlantCode = '',
    String defaultOwnerName = '',
  }) {
    final cleaned = content.replaceFirst('\uFEFF', '');
    final rows = _parseCsvRows(cleaned);
    return _rowsToBusinessCards(
      rows,
      fallbackScope: fallbackScope,
      defaultPlantCode: defaultPlantCode,
      defaultOwnerName: defaultOwnerName,
    );
  }

  static List<BusinessCard> _rowsToBusinessCards(
    List<List<String>> rows, {
    required String fallbackScope,
    required String defaultPlantCode,
    required String defaultOwnerName,
  }) {
    if (rows.length < 2) return [];

    final headers = rows.first.map((h) => h.trim().toLowerCase()).toList();
    int findCol(List<String> candidates, {List<String> exclude = const []}) {
      for (final c in candidates) {
        for (int i = 0; i < headers.length; i++) {
          final h = headers[i];
          if (exclude.any((ex) => h.contains(ex))) continue;
          if (h == c || h.contains(c)) return i;
        }
      }
      return -1;
    }

    final idxName = findCol(['姓名', 'name', 'full name', '聯絡人']);
    final idxCompany = findCol(['公司1', '公司', 'company', 'org', 'organization']);
    final idxCompany2 = findCol(['公司2']);
    final idxDept = findCol(['部門1', '部門', '部门', 'department', 'dept']);
    final idxTitle = findCol(['職位1', '職稱', '職位', '职称', '职位', 'title', 'job', 'position']);
    final idxMobile = findCol(['手機1', '手機', '手机1', '手机', 'mobile', 'cell']);
    final idxMobile2 = findCol(['手機2', '手机2']);
    final idxPhone = findCol(['電話1', '電話', '电话1', '电话', 'tel', 'phone', 'work']);
    final idxPhone2 = findCol(['電話2', '电话2']);
    final idxFax = findCol(['傳真1', '傳真', '传真1', '传真', 'fax']);
    final idxEmail = findCol(['電子郵件1', 'email', 'e-mail', '信箱', '郵件']);
    final idxEmail2 = findCol(['電子郵件2']);
    final idxWeb = findCol(['網站', '网站', '網址', 'web', 'url']);
    final idxAddr = findCol(['地址1', '地址', 'address', 'adr']);
    final idxAddr2 = findCol(['地址2']);
    final idxNotes = findCol(['備註1', '備註', '备注1', '备注', 'note']);
    final idxNotes2 = findCol(['備註2', '备注2']);
    final idxNotes3 = findCol(['備註3', '备注3']);
    final idxIndustry = findCol(['行業', '行业']);
    final idxNickname = findCol(['暱稱', '昵称']);

    String cell(List<String> row, int idx) =>
        (idx >= 0 && idx < row.length) ? row[idx].trim() : '';

    final cards = <BusinessCard>[];
    for (int r = 1; r < rows.length; r++) {
      final row = rows[r];
      final name = cell(row, idxName);
      final company = cell(row, idxCompany);
      final mobile = cell(row, idxMobile);
      final email = cell(row, idxEmail);
      if (name.isEmpty && company.isEmpty && mobile.isEmpty && email.isEmpty) {
        continue;
      }

      var web = cell(row, idxWeb);
      if (web.toUpperCase().startsWith('WORK:')) {
        web = web.substring(5).trim();
      }

      final extraNotes = <String>[
        if (cell(row, idxNotes).isNotEmpty) cell(row, idxNotes),
        if (cell(row, idxCompany2).isNotEmpty && cell(row, idxCompany2) != company)
          '第二公司: ${cell(row, idxCompany2)}',
        if (cell(row, idxMobile2).isNotEmpty) '手機2: ${cell(row, idxMobile2)}',
        if (cell(row, idxPhone2).isNotEmpty) '電話2: ${cell(row, idxPhone2)}',
        if (cell(row, idxEmail2).isNotEmpty) 'Email2: ${cell(row, idxEmail2)}',
        if (cell(row, idxAddr2).isNotEmpty) '地址2: ${cell(row, idxAddr2)}',
        if (cell(row, idxNotes2).isNotEmpty) '備註2: ${cell(row, idxNotes2)}',
        if (cell(row, idxNotes3).isNotEmpty) '備註3: ${cell(row, idxNotes3)}',
        if (cell(row, idxIndustry).isNotEmpty) '行業: ${cell(row, idxIndustry)}',
        if (cell(row, idxNickname).isNotEmpty) '暱稱: ${cell(row, idxNickname)}',
      ];

      cards.add(
        BusinessCard(
          scope: fallbackScope,
          plantCode: fallbackScope == BusinessCard.scopeCompany ? defaultPlantCode : '',
          department: cell(row, idxDept),
          groupName: fallbackScope == BusinessCard.scopeCompany && defaultPlantCode.isNotEmpty
              ? BusinessCard.formatPlantLabel(defaultPlantCode)
              : '',
          ownerName: defaultOwnerName,
          name: name,
          company: company,
          title: cell(row, idxTitle),
          mobile: mobile,
          phone: cell(row, idxPhone),
          fax: cell(row, idxFax),
          email: email,
          website: web,
          address: cell(row, idxAddr),
          notes: extraNotes.join(' | '),
        ),
      );
    }
    return cards;
  }

  static List<List<String>> _parseCsvRows(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          row.add(field.toString());
          field.clear();
        } else if (ch == '\r') {
          continue;
        } else if (ch == '\n') {
          row.add(field.toString());
          field.clear();
          rows.add(row);
          row = <String>[];
        } else {
          field.write(ch);
        }
      }
    }
    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(row);
    }
    return rows;
  }

  static String _decodeQuotedPrintable(String input) {
    final bytes = <int>[];
    for (int i = 0; i < input.length; i++) {
      if (input[i] == '=' && i + 2 < input.length) {
        final hex = input.substring(i + 1, i + 3);
        final val = int.tryParse(hex, radix: 16);
        if (val != null) {
          bytes.add(val);
          i += 2;
          continue;
        }
      }
      bytes.addAll(utf8.encode(input[i]));
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static String _unescapeVCard(String value) {
    return value
        .replaceAll('\\n', '\n')
        .replaceAll('\\N', '\n')
        .replaceAll('\\;', ';')
        .replaceAll('\\,', ',')
        .replaceAll('\\\\', '\\');
  }
}
