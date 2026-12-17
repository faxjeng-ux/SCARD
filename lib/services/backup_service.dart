import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/business_card.dart';
import 'database_service.dart';
import 'security_service.dart';

class BackupRestoreResult {
  final int restored;
  final int skipped;
  final int imageErrors;
  final bool settingsRestored;

  const BackupRestoreResult({
    required this.restored,
    required this.skipped,
    required this.imageErrors,
    this.settingsRestored = false,
  });
}

class BackupService {
  static const String _formatV3 = 'SCARD_BACKUP_V3';
  static const String _formatV4 = 'SCARD_BACKUP_V4';

  static Future<Directory> _backupDir() async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDir.path, 'backups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 檢查是否到達週期備份時間，若到期則於本機自動產生備份檔並保留最近 5 份
  static Future<File?> runPeriodicBackupIfDue() async {
    final security = SecurityService.instance;
    final days = security.backupIntervalDays;
    if (days <= 0) return null;

    final last = security.lastBackupAt;
    if (last != null && DateTime.now().difference(last).inDays < days) {
      return null;
    }

    final cards = await DatabaseService.instance.getAllCards();
    if (cards.isEmpty) return null;

    final file = await createBackupFile(includeImages: true, prefix: 'auto');
    await security.markBackupCompleted();
    await _pruneOldBackups(keepLatest: 5);
    return file;
  }

  /// 檢查檔案內容是否為有效的 S-CARD 備份檔
  static Future<bool> isValidBackupFile(File file) async {
    try {
      final raw = await file.readAsString(encoding: utf8);
      final trimmed = raw.trimLeft();
      if (!trimmed.startsWith('{')) return false;
      final data = jsonDecode(trimmed);
      if (data is! Map<String, dynamic>) return false;
      return data['format'] == _formatV3 ||
          data['format'] == _formatV4 ||
          data['cards'] is List;
    } catch (_) {
      return false;
    }
  }

  /// 讀取檔案是否為加密保護的備份檔
  static Future<bool> isEncryptedFile(File file) async {
    try {
      final raw = await file.readAsString(encoding: utf8);
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return (data['format'] == _formatV3 || data['format'] == _formatV4) &&
          (data['encrypted'] == true);
    } catch (_) {
      return false;
    }
  }

  /// 建立完整加密壓縮備份檔（含名片庫、正反面/頭像圖片、App 設定檔與「我的名片」）
  static Future<File> createBackupFile({
    bool includeImages = true,
    String prefix = 'manual',
    String? password,
  }) async {
    final cards = await DatabaseService.instance.getAllCards();
    final exportedList = >[];

    for (final card in cards) {
      final map = card.toMap();
      map.remove('id');
      if (includeImages) {
        final frontB64 = await _encodeFileIfExists(card.imagePath);
        if (frontB64 != null) map['image_base64'] = frontB64;

        final backB64 = await _encodeFileIfExists(card.backImagePath);
        if (backB64 != null) map['back_image_base64'] = backB64;

        final avatarB64 = await _encodeFileIfExists(card.avatarPath);
        if (avatarB64 != null) map['avatar_base64'] = avatarB64;
      }
      exportedList.add(map);
    }

    // 新增：讀取 scard_security.json（含 App 設定檔與個人「我的名片」）
    final sec = SecurityService.instance;
    final appDir = await getApplicationDocumentsDirectory();
    final settingsFile = File(p.join(appDir.path, 'scard_security.json'));
    Map<String, dynamic>? settingsMap;
    if (await settingsFile.exists()) {
      try {
        settingsMap = jsonDecode(await settingsFile.readAsString(encoding: utf8))
            as Map<String, dynamic>;
      } catch (_) {}
    }

    final myCardImageB64 = includeImages
        ? await _encodeFileIfExists(sec.myCardImagePath)
        : null;

    final innerPayload = {
      'app': 'S-CARD',
      'version': 4,
      'exported_at': DateTime.now().toIso8601String(),
      'count': exportedList.length,
      'cards': exportedList,
      if (settingsMap != null) 'settings': settingsMap,
      if (myCardImageB64 != null) 'my_card_image_base64': myCardImageB64,
    };

    final innerBytes = utf8.encode(jsonEncode(innerPayload));
    final compressed = gzip.encode(innerBytes);
    final checksum = _fnv1a64Hex(innerBytes);

    final pwd = (password ?? '').trim();
    final isEncrypted = pwd.isNotEmpty;
    final salt = isEncrypted ? _randomSalt(16) : Uint8List(0);
    final finalBytes = isEncrypted
        ? _xorKeystream(Uint8List.fromList(compressed), pwd, salt)
        : compressed;

    final envelope = {
      'format': _formatV3, // 維持與現行 V3 解密相容，內層 version=4 含設定檔
      'encrypted': isEncrypted,
      'salt': isEncrypted ? base64Encode(salt) : '',
      'checksum': checksum,
      'payload': base64Encode(finalBytes),
    };

    final dir = await _backupDir();
    final now = DateTime.now();
    final tag =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File(p.join(dir.path, 'scard_${prefix}_$tag.scard'));
    await file.writeAsString(jsonEncode(envelope), encoding: utf8);
    return file;
  }

  /// 分享加密備份檔至 LINE / 雲端硬碟 / iCloud / NAS
  static Future<void> exportAndShareBackup({String? password}) async {
    final file = await createBackupFile(
      includeImages: true,
      prefix: 'export',
      password: password,
    );
    await SecurityService.instance.markBackupCompleted();
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/octet-stream')],
      text: 'S-CARD 崇瑋名片庫完整備份檔（含名片、正反面與頭像、個人名片與設定檔）',
      subject: 'S-CARD 企業名片備份檔',
    );
  }

  /// 列出本機所有自動/手動備份檔案（由新到舊）
  static Future<List<File>> listLocalBackups() async {
    final dir = await _backupDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.scard') || f.path.endsWith('.json'))
        .toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }

  /// 從 .scard 或舊版 .json 備份檔還原名片、圖片、設定檔與個人名片
  static Future<BackupRestoreResult> restoreFromFile(
    File file, {
    String? password,
  }) async {
    final content = await file.readAsString(encoding: utf8);
    final root = jsonDecode(content) as Map<String, dynamic>;

    Map<String, dynamic> data;
    if (root['format'] == _formatV3 || root['format'] == _formatV4) {
      final isEncrypted = root['encrypted'] == true;
      final expectedChecksum = (root['checksum'] ?? '') as String;
      final payloadB64 = (root['payload'] ?? '') as String;
      if (payloadB64.isEmpty) {
        throw const FormatException('備份檔內容為空或已損毀');
      }
      var bytes = Uint8List.fromList(base64Decode(payloadB64));
      if (isEncrypted) {
        final pwd = (password ?? '').trim();
        if (pwd.isEmpty) {
          throw const FormatException('此備份檔受密碼保護，請輸入還原密碼');
        }
        final salt = Uint8List.fromList(
          base64Decode((root['salt'] ?? '') as String),
        );
        bytes = _xorKeystream(bytes, pwd, salt);
      }
      List<int> decompressed;
      try {
        decompressed = gzip.decode(bytes);
      } catch (_) {
        throw FormatException(
          isEncrypted ? '備份密碼錯誤或檔案已損毀' : '備份檔案已損毀（解壓失敗）',
        );
      }
      if (expectedChecksum.isNotEmpty &&
          _fnv1a64Hex(decompressed) != expectedChecksum) {
        throw FormatException(
          isEncrypted ? '備份密碼錯誤或校驗碼不符' : '備份檔案校驗碼不符，可能已損毀',
        );
      }
      data = jsonDecode(utf8.decode(decompressed)) as Map<String, dynamic>;
    } else {
      data = root;
    }

    final rawCards = (data['cards'] as List<dynamic>?) ?? [];
    final appDir = await getApplicationDocumentsDirectory();
    final cardsDir = Directory(p.join(appDir.path, 'cards'));
    if (!await cardsDir.exists()) {
      await cardsDir.create(recursive: true);
    }

    int restored = 0;
    int skipped = 0;
    int imageErrors = 0;

    for (final item in rawCards) {
      final map = Map<String, dynamic>.from(item as Map);
      final frontB64 = map.remove('image_base64') as String?;
      final backB64 = map.remove('back_image_base64') as String?;
      final avatarB64 = map.remove('avatar_base64') as String?;

      final frontRes = await _restoreImage(cardsDir.path, 'front', frontB64);
      final backRes = await _restoreImage(cardsDir.path, 'back', backB64);
      final avatarRes = await _restoreImage(cardsDir.path, 'avatar', avatarB64);

      if (frontRes.error) imageErrors++;
      if (backRes.error) imageErrors++;
      if (avatarRes.error) imageErrors++;

      final card = BusinessCard.fromMap(map).copyWith(
        imagePath: frontRes.path,
        backImagePath: backRes.path,
        avatarPath: avatarRes.path,
      );

      final ok = await DatabaseService.instance.insertIfNotDuplicate(card);
      if (ok) {
        restored++;
      } else {
        skipped++;
      }
    }

    // 新增：還原 App 設定檔與個人名片（scard_security.json）
    bool settingsRestored = false;
    if (data['settings'] is Map) {
      try {
        final settingsMap = Map<String, dynamic>.from(data['settings'] as Map);
        final myCardB64 = data['my_card_image_base64'] as String?;
        if (myCardB64 != null && myCardB64.isNotEmpty) {
          final myRes = await _restoreImage(cardsDir.path, 'mycard', myCardB64);
          if (myRes.path.isNotEmpty) {
            settingsMap['myCardImagePath'] = myRes.path;
          }
        }
        final settingsFile = File(p.join(appDir.path, 'scard_security.json'));
        await settingsFile.writeAsString(jsonEncode(settingsMap), encoding: utf8);
        await SecurityService.instance.init();
        settingsRestored = true;
      } catch (_) {}
    }

    return BackupRestoreResult(
      restored: restored,
      skipped: skipped,
      imageErrors: imageErrors,
      settingsRestored: settingsRestored,
    );
  }

  static Future<String?> _encodeFileIfExists(String path) async {
    if (path.isEmpty) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    try {
      final bytes = await file.readAsBytes();
      return base64Encode(bytes);
    } catch (_) {
      return null;
    }
  }

  static Future<({String path, bool error})> _restoreImage(
    String cardsDirPath,
    String kind,
    String? b64,
  ) async {
    if (b64 == null || b64.isEmpty) return (path: '', error: false);
    try {
      final bytes = base64Decode(b64);
      final outPath = p.join(
        cardsDirPath,
        'restored_${kind}_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );
      final outFile = File(outPath);
      await outFile.writeAsBytes(bytes, flush: true);
      if (!await outFile.exists()) return (path: '', error: true);
      return (path: outPath, error: false);
    } catch (_) {
      return (path: '', error: true);
    }
  }

  static Uint8List _randomSalt(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(length, (_) => rng.nextInt(256)));
  }

  static Uint8List _xorKeystream(
    Uint8List input,
    String password,
    Uint8List salt,
  ) {
    final keyBytes = utf8.encode(password);
    final out = Uint8List(input.length);
    var state = 0x9E3779B9;
    for (final b in salt) {
      state = ((state * 31) ^ b) & 0x7FFFFFFF;
    }
    for (final b in keyBytes) {
      state = ((state * 131) ^ b) & 0x7FFFFFFF;
    }
    for (int i = 0; i < input.length; i++) {
      state = ((state * 1103515245 + 12345) & 0x7FFFFFFF);
      final k = keyBytes[i % keyBytes.length] ^
          (salt.isEmpty ? 0 : salt[i % salt.length]) ^
          ((state >> 16) & 0xFF);
      out[i] = input[i] ^ k;
    }
    return out;
  }

  static String _fnv1a64Hex(List<int> bytes) {
    var hash = 0x811c9dc5;
    for (final b in bytes) {
      hash ^= b;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static Future<void> _pruneOldBackups({int keepLatest = 5}) async {
    final dir = await _backupDir();
    final autoFiles = dir
        .listSync()
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('scard_auto_'))
        .toList();
    autoFiles.sort(
      (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );
    if (autoFiles.length > keepLatest) {
      for (final old in autoFiles.sublist(keepLatest)) {
        try {
          await old.delete();
        } catch (_) {}
      }
    }
  }
}
