import '../services/chinese_converter.dart';

class BusinessCard {
  static const String scopePersonal = 'personal';
  static const String scopeCompany = 'company';

  static const List<String> swicoPlants = [
    '1. TWSW 台灣廠區',
    '2. VNSW 越南崇瑋',
    '3. VPSW 永福崇瑋',
  ];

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
  final String groupName; // 廠區或部門標籤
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
  final String imagePath; // 正面名片圖片
  final String backImagePath; // 背面名片圖片
  final String avatarPath; // 聯絡人個人照
  final String rawText;
  final DateTime createdAt;
  final DateTime updatedAt;

  BusinessCard({
    this.id,
    this.scope = scopePersonal,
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
    this.imagePath = '',
    this.backImagePath = '',
    this.avatarPath = '',
    this.rawText = '',
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  bool get isCompany => scope == scopeCompany;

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
      imagePath: imagePath ?? this.imagePath,
      backImagePath: backImagePath ?? this.backImagePath,
      avatarPath: avatarPath ?? this.avatarPath,
      rawText: rawText ?? this.rawText,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'scope': scope,
      'group_name': groupName,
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

    return BusinessCard(
      id: map['id'] as int?,
      scope: (map['scope'] ?? scopePersonal) as String,
      groupName: (map['group_name'] ?? '') as String,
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

  String toVCard() {
    final buffer = StringBuffer();
    buffer.writeln('BEGIN:VCARD');
    buffer.writeln('VERSION:3.0');
    buffer.writeln('FN:${_escapeVCard(name)}');
    buffer.writeln('N:${_escapeVCard(name)};;;;');
    if (company.isNotEmpty) buffer.writeln('ORG:${_escapeVCard(company)}');
    if (title.isNotEmpty) buffer.writeln('TITLE:${_escapeVCard(title)}');
    if (mobile.isNotEmpty) buffer.writeln('TEL;TYPE=CELL:$mobile');
    if (phone.isNotEmpty) buffer.writeln('TEL;TYPE=WORK,VOICE:$phone');
    if (fax.isNotEmpty) buffer.writeln('TEL;TYPE=WORK,FAX:$fax');
    if (email.isNotEmpty) buffer.writeln('EMAIL;TYPE=WORK:$email');
    if (website.isNotEmpty) buffer.writeln('URL:$website');
    if (address.isNotEmpty) {
      buffer.writeln('ADR;TYPE=WORK:;;${_escapeVCard(address)};;;;');
    }
    if (notes.isNotEmpty) buffer.writeln('NOTE:${_escapeVCard(notes)}');

    final cats = <String>[isCompany ? 'COMPANY' : 'PERSONAL'];
    if (groupName.isNotEmpty) cats.add(_escapeVCard(groupName));
    if (country.isNotEmpty) cats.add(_escapeVCard(country));
    for (final t in tags) {
      cats.add(_escapeVCard(t));
    }
    buffer.writeln('CATEGORIES:${cats.join(',')}');
    buffer.writeln('END:VCARD');
    return buffer.toString();
  }

  String toLineShareText() {
    final scopeLabel = isCompany
        ? (groupName.isNotEmpty ? 'SWICO 公司共用 ($groupName)' : 'SWICO 公司共用')
        : '個人名片';
    final lines = <String>[];
    lines.add('【$scopeLabel】${name.isEmpty ? '未命名聯絡人' : name}');
    if (company.isNotEmpty) lines.add('公司：$company');
    if (title.isNotEmpty) lines.add('職稱：$title');
    if (country.isNotEmpty) lines.add('區域：$country');
    if (mobile.isNotEmpty) lines.add('手機：$mobile');
    if (phone.isNotEmpty) lines.add('電話：$phone');
    if (fax.isNotEmpty) lines.add('傳真：$fax');
    if (email.isNotEmpty) lines.add('Email：$email');
    if (website.isNotEmpty) lines.add('網站：$website');
    if (address.isNotEmpty) lines.add('地址：$address');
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
