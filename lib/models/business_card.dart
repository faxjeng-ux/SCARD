import '../services/chinese_converter.dart';

class BusinessCard {
  static const String scopePersonal = 'personal';
  static const String scopeCompany = 'company';

  static const List<String> swicoPlants = [
    '1. TWSW 台灣廠區',
    '2. VNSW 越南崇瑋',
    '3. VPSW 永福崇瑋',
  ];

  static const List<String> plantCodes = ['TWSW', 'VNSW', 'VPSW'];

  static String extractPlantCode(String raw) {
    final upper = raw.trim().toUpperCase();
    if (upper.contains('TWSW')) return 'TWSW';
    if (upper.contains('VNSW')) return 'VNSW';
    if (upper.contains('VPSW')) return 'VPSW';
    return '';
  }

  static String formatPlantLabel(String codeOrRaw) {
    final code = extractPlantCode(codeOrRaw);
    switch (code) {
      case 'TWSW':
        return 'TWSW｜台灣廠區';
      case 'VNSW':
        return 'VNSW｜越南崇瑋';
      case 'VPSW':
        return 'VPSW｜永福崇瑋';
      default:
        return codeOrRaw.trim();
    }
  }

  static const List<String> countryOptions = [
    '台灣 (TW)',
    '越南 (VN)',
    '中國 (CN)',
    '日本 (JP)',
    '韓國 (KR)',
    '東南亞 (ASEAN)',
    '歐美 (US/EU)',
    '其他',
  ];

  static const List<String> suggestedTags = [
    'VIP客戶',
    '模具供應商',
    '壓鑄材料',
    '展會認識',
    '潛在合作',
  ];

  final int? id;
  final String scope; // 'personal' | 'company'
  final String plantCode; // 結構化廠區代碼：TWSW / VNSW / VPSW
  final String department; // 部門欄位（獨立儲存）
  final String groupName; // 相容舊版廠區/部門合併欄位
  final String country; // 區域/國別
  final List<String> tags; // 標籤列表
  final String ownerName; // 掃描／建立人員
  final String name;
  final String title;
  final String company;
  final String mobile;
  final String phone;
  final String fax;
  final String email;
  final String website;
  final String address;
  final String notes;
  final String auditLog; // 異動紀錄與離職交接歷程
  final String imagePath; // 正面名片圖片
  final String backImagePath; // 背面名片圖片
  final String avatarPath; // 聯絡人個人照
  final String rawText;
  final DateTime createdAt;
  final DateTime updatedAt;

  BusinessCard({
    this.id,
    this.scope = scopePersonal,
    this.plantCode = '',
    this.department = '',
    this.groupName = '',
    this.country = '',
    this.tags = const [],
    this.ownerName = '',
    this.name = '',
    this.title = '',
    this.company = '',
    this.mobile = '',
    this.phone = '',
    this.fax = '',
    this.email = '',
    this.website = '',
    this.address = '',
    this.notes = '',
    this.auditLog = '',
    this.imagePath = '',
    this.backImagePath = '',
    this.avatarPath = '',
    this.rawText = '',
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  bool get isCompany => scope == scopeCompany;

  /// 頭像文字優先序：2. 若含中文字元取中文最後 2 碼；3. 純英越文取首尾字首（無空白取前 2 碼大寫）
  static String monogram(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'SW';
    final cjkMatches = RegExp(r'[\u4e00-\u9fff]').allMatches(trimmed).map((m) => m.group(0)!).toList();
    if (cjkMatches.isNotEmpty) {
      if (cjkMatches.length >= 2) {
        return '${cjkMatches[cjkMatches.length - 2]}${cjkMatches.last}';
      }
      return cjkMatches.first;
    }
    final parts = trimmed.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.length >= 2) {
      return (parts.first[0] + parts.last[0]).toUpperCase();
    }
    return trimmed.length >= 2
        ? trimmed.substring(0, 2).toUpperCase()
        : trimmed.toUpperCase();
  }


  /// 安全抽取廠區代碼（優先使用結構化 plantCode，其次從 groupName 抽取）
  String get plantBadge {
    if (plantCode.trim().isNotEmpty) return plantCode.trim().toUpperCase();
    final extracted = extractPlantCode(groupName);
    if (extracted.isNotEmpty) return extracted;
    final g = groupName.trim().replaceFirst(RegExp(r'^\d+\.\s*'), '');
    return g.isEmpty ? '' : g.split(' ').first;
  }

  /// 統一格式顯示廠區（例如 "TWSW｜台灣廠區"）
  String get plantDisplay {
    final code = plantBadge;
    if (code.isNotEmpty) return formatPlantLabel(code);
    return groupName.trim();
  }

  /// 產生搜尋命中摘要（提示使用者關鍵字命中於哪個欄位）
  String matchSnippet(String query) {
    final tokens = query
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return '';

    final fields = <(String, String)>[
      ('公司', company),
      ('職稱', title),
      ('部門', department),
      ('廠區', plantDisplay),
      ('標籤', tags.join('、')),
      ('備註', notes),
      ('地址', address),
      ('OCR原文', rawText.replaceAll('\n', ' ')),
    ];

    for (final token in tokens) {
      final tLower = token.toLowerCase();
      final tSimp = ChineseConverter.toSimplified(tLower);
      final tTrad = ChineseConverter.toTraditional(tLower);
      final tNoAcc = normalizeForSearch(tLower);

      for (final (label, val) in fields) {
        if (val.isEmpty) continue;
        final vLower = val.toLowerCase();
        final vNoAcc = normalizeForSearch(vLower);
        if (vLower.contains(tLower) ||
            vLower.contains(tSimp) ||
            vLower.contains(tTrad) ||
            vNoAcc.contains(tNoAcc)) {
          final preview =
              val.length > 36 ? '${val.substring(0, 36)}...' : val;
          return '命中$label：$preview';
        }
      }
    }
    return '';
  }

  /// 將越文聲調符號正規化為基本英文字母
  static String normalizeForSearch(String input) {
    const vietnameseMap = {
      'à': 'a', 'á': 'a', 'ả': 'a', 'ã': 'a', 'ạ': 'a',
      'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ẳ': 'a', 'ẵ': 'a', 'ặ': 'a',
      'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ẩ': 'a', 'ẫ': 'a', 'ậ': 'a',
      'đ': 'd',
      'è': 'e', 'é': 'e', 'ẻ': 'e', 'ẽ': 'e', 'ẹ': 'e',
      'ê': 'e', 'ề': 'e', 'ế': 'e', 'ể': 'e', 'ễ': 'e', 'ệ': 'e',
      'ì': 'i', 'í': 'i', 'ỉ': 'i', 'ĩ': 'i', 'ị': 'i',
      'ò': 'o', 'ó': 'o', 'ỏ': 'o', 'õ': 'o', 'ọ': 'o',
      'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ổ': 'o', 'ỗ': 'o', 'ộ': 'o',
      'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ở': 'o', 'ỡ': 'o', 'ợ': 'o',
      'ù': 'u', 'ú': 'u', 'ủ': 'u', 'ũ': 'u', 'ụ': 'u',
      'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ử': 'u', 'ữ': 'u', 'ự': 'u',
      'ỳ': 'y', 'ý': 'y', 'ỷ': 'y', 'ỹ': 'y', 'ỵ': 'y',
    };
    final lower = input.toLowerCase();
    final sb = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      sb.write(vietnameseMap[ch] ?? ch);
    }
    return sb.toString();
  }

  /// 建立包含「原文 + 簡體 + 繁體 + 越文去聲調」的全文索引
  String buildSearchIndex() {
    final combined = [
      name,
      title,
      company,
      plantCode,
      plantDisplay,
      department,
      groupName,
      country,
      tags.join(' '),
      ownerName,
      mobile,
      phone,
      fax,
      email,
      website,
      address,
      notes,
      rawText,
    ].where((e) => e.isNotEmpty).join(' ');

    final lower = combined.toLowerCase();
    final simp = ChineseConverter.toSimplified(lower);
    final trad = ChineseConverter.toTraditional(lower);
    final noAccent = normalizeForSearch(lower);
    return '$lower $simp $trad $noAccent';
  }

  BusinessCard copyWith({
    int? id,
    String? scope,
    String? plantCode,
    String? department,
    String? groupName,
    String? country,
    List<String>? tags,
    String? ownerName,
    String? name,
    String? title,
    String? company,
    String? mobile,
    String? phone,
    String? fax,
    String? email,
    String? website,
    String? address,
    String? notes,
    String? auditLog,
    String? imagePath,
    String? backImagePath,
    String? avatarPath,
    String? rawText,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return BusinessCard(
      id: id ?? this.id,
      scope: scope ?? this.scope,
      plantCode: plantCode ?? this.plantCode,
      department: department ?? this.department,
      groupName: groupName ?? this.groupName,
      country: country ?? this.country,
      tags: tags ?? this.tags,
      ownerName: ownerName ?? this.ownerName,
      name: name ?? this.name,
      title: title ?? this.title,
      company: company ?? this.company,
      mobile: mobile ?? this.mobile,
      phone: phone ?? this.phone,
      fax: fax ?? this.fax,
      email: email ?? this.email,
      website: website ?? this.website,
      address: address ?? this.address,
      notes: notes ?? this.notes,
      auditLog: auditLog ?? this.auditLog,
      imagePath: imagePath ?? this.imagePath,
      backImagePath: backImagePath ?? this.backImagePath,
      avatarPath: avatarPath ?? this.avatarPath,
      rawText: rawText ?? this.rawText,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    final effectivePlant = plantBadge;
    return {
      if (id != null) 'id': id,
      'scope': scope,
      'plant_code': effectivePlant,
      'department': department,
      'group_name': groupName.isNotEmpty
          ? groupName
          : (effectivePlant.isNotEmpty ? formatPlantLabel(effectivePlant) : ''),
      'country': country,
      'tags': tags.join(','),
      'owner_name': ownerName,
      'name': name,
      'title': title,
      'company': company,
      'mobile': mobile,
      'phone': phone,
      'fax': fax,
      'email': email,
      'website': website,
      'address': address,
      'notes': notes,
      'audit_log': auditLog,
      'image_path': imagePath,
      'back_image_path': backImagePath,
      'avatar_path': avatarPath,
      'raw_text': rawText,
      'search_index': buildSearchIndex(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory BusinessCard.fromMap(Map<String, dynamic> map) {
    final rawTags = (map['tags'] ?? '') as String;
    final tagList = rawTags
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final rawGroup = (map['group_name'] ?? '') as String;
    final rawPlant = (map['plant_code'] ?? '') as String;
    final resolvedPlant =
        rawPlant.trim().isNotEmpty ? rawPlant.trim() : extractPlantCode(rawGroup);

    return BusinessCard(
      id: map['id'] as int?,
      scope: (map['scope'] ?? scopePersonal) as String,
      plantCode: resolvedPlant,
      department: (map['department'] ?? '') as String,
      groupName: rawGroup,
      country: (map['country'] ?? '') as String,
      tags: tagList,
      ownerName: (map['owner_name'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      title: (map['title'] ?? '') as String,
      company: (map['company'] ?? '') as String,
      mobile: (map['mobile'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      fax: (map['fax'] ?? '') as String,
      email: (map['email'] ?? '') as String,
      website: (map['website'] ?? '') as String,
      address: (map['address'] ?? '') as String,
      notes: (map['notes'] ?? '') as String,
      auditLog: (map['audit_log'] ?? '') as String,
      imagePath: (map['image_path'] ?? '') as String,
      backImagePath: (map['back_image_path'] ?? '') as String,
      avatarPath: (map['avatar_path'] ?? '') as String,
      rawText: (map['raw_text'] ?? '') as String,
      createdAt: DateTime.tryParse((map['created_at'] ?? '') as String) ??
          DateTime.now(),
      updatedAt: DateTime.tryParse((map['updated_at'] ?? '') as String) ??
          DateTime.now(),
    );
  }

  String toVCard({
    bool includeMobile = true,
    bool includePhone = true,
    bool includeEmail = true,
    bool includePlantDept = true,
    bool includeNotes = true,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('BEGIN:VCARD');
    buffer.writeln('VERSION:3.0');
    buffer.writeln('FN:${_escapeVCard(name)}');
    buffer.writeln('N:${_escapeVCard(name)};;;;');
    if (company.isNotEmpty) buffer.writeln('ORG:${_escapeVCard(company)}');
    final fullTitle = [
      if (includePlantDept && department.isNotEmpty) department,
      if (title.isNotEmpty) title,
    ].join(' · ');
    if (fullTitle.isNotEmpty) buffer.writeln('TITLE:${_escapeVCard(fullTitle)}');
    if (includeMobile && mobile.isNotEmpty) {
      buffer.writeln('TEL;TYPE=CELL:$mobile');
    }
    if (includePhone && phone.isNotEmpty) {
      buffer.writeln('TEL;TYPE=WORK,VOICE:$phone');
    }
    if (fax.isNotEmpty) buffer.writeln('TEL;TYPE=WORK,FAX:$fax');
    if (includeEmail && email.isNotEmpty) {
      buffer.writeln('EMAIL;TYPE=WORK:$email');
    }
    if (website.isNotEmpty) buffer.writeln('URL:$website');
    if (address.isNotEmpty) {
      buffer.writeln('ADR;TYPE=WORK:;;${_escapeVCard(address)};;;;');
    }
    if (includeNotes && notes.isNotEmpty) {
      buffer.writeln('NOTE:${_escapeVCard(notes)}');
    }

    final cats = <String>[isCompany ? 'COMPANY' : 'PERSONAL'];
    if (includePlantDept && plantBadge.isNotEmpty) cats.add(plantBadge);
    if (includePlantDept && department.isNotEmpty) {
      cats.add(_escapeVCard(department));
    }
    if (country.isNotEmpty) cats.add(_escapeVCard(country));
    for (final t in tags) {
      cats.add(_escapeVCard(t));
    }
    buffer.writeln('CATEGORIES:${cats.join(',')}');
    buffer.writeln('END:VCARD');
    return buffer.toString();
  }

  String toLineShareText({
    bool includeMobile = true,
    bool includePhone = true,
    bool includeEmail = true,
    bool includePlantDept = true,
    bool includeNotes = true,
  }) {
    final scopeLabel = isCompany
        ? (plantDisplay.isNotEmpty ? 'SWICO 公司共用 ($plantDisplay)' : 'SWICO 公司共用')
        : '個人名片';
    final lines = <String>[];
    lines.add('【$scopeLabel】${name.isEmpty ? '未命名聯絡人' : name}');
    if (company.isNotEmpty) lines.add('公司：$company');
    if (includePlantDept && department.isNotEmpty) lines.add('部門：$department');
    if (title.isNotEmpty) lines.add('職稱：$title');
    if (country.isNotEmpty) lines.add('區域：$country');
    if (includeMobile && mobile.isNotEmpty) lines.add('手機：$mobile');
    if (includePhone && phone.isNotEmpty) lines.add('電話：$phone');
    if (fax.isNotEmpty) lines.add('傳真：$fax');
    if (includeEmail && email.isNotEmpty) lines.add('Email：$email');
    if (website.isNotEmpty) lines.add('網站：$website');
    if (address.isNotEmpty) lines.add('地址：$address');
    if (includeNotes && notes.isNotEmpty) lines.add('備註：$notes');
    if (tags.isNotEmpty) lines.add('標籤：${tags.join('、')}');
    if (ownerName.isNotEmpty) lines.add('建立者：$ownerName');
    return lines.join('\n');
  }

  String _escapeVCard(String value) {
    return value
        .replaceAll('\\', '\\\\')
        .replaceAll('\n', '\\n')
        .replaceAll(';', '\\;')
        .replaceAll(',', '\\,');
  }
}
