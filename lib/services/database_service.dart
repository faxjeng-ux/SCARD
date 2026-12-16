import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/business_card.dart';
import 'chinese_converter.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._();
  DatabaseService._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'scard_swico.db');

    return openDatabase(
      path,
      version: 6,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE cards (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            scope TEXT NOT NULL DEFAULT 'personal',
            plant_code TEXT NOT NULL DEFAULT '',
            department TEXT NOT NULL DEFAULT '',
            group_name TEXT DEFAULT '',
            country TEXT DEFAULT '',
            tags TEXT DEFAULT '',
            owner_name TEXT DEFAULT '',
            name TEXT NOT NULL,
            title TEXT,
            company TEXT,
            mobile TEXT,
            phone TEXT,
            fax TEXT,
            email TEXT,
            website TEXT,
            address TEXT,
            notes TEXT,
            audit_log TEXT DEFAULT '',
            image_path TEXT,
            back_image_path TEXT DEFAULT '',
            avatar_path TEXT DEFAULT '',
            raw_text TEXT,
            search_index TEXT DEFAULT '',
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE cards ADD COLUMN scope TEXT NOT NULL DEFAULT 'personal'",
          );
          await db.execute(
            "ALTER TABLE cards ADD COLUMN group_name TEXT DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE cards ADD COLUMN owner_name TEXT DEFAULT ''",
          );
        }
        if (oldVersion < 3) {
          await db.execute(
            "ALTER TABLE cards ADD COLUMN back_image_path TEXT DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE cards ADD COLUMN search_index TEXT DEFAULT ''",
          );
        }
        if (oldVersion < 4) {
          await db.execute(
            "ALTER TABLE cards ADD COLUMN country TEXT DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE cards ADD COLUMN tags TEXT DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE cards ADD COLUMN avatar_path TEXT DEFAULT ''",
          );
        }
        if (oldVersion < 6) {
          await db.execute(
            "ALTER TABLE cards ADD COLUMN plant_code TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE cards ADD COLUMN department TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE cards ADD COLUMN audit_log TEXT DEFAULT ''",
          );
        }

        // 重建結構化廠區代碼與全文索引
        final rows = await db.query('cards');
        for (final row in rows) {
          final card = BusinessCard.fromMap(row);
          await db.update(
            'cards',
            {
              'plant_code': card.plantBadge,
              'search_index': card.buildSearchIndex(),
            },
            where: 'id = ?',
            whereArgs: [card.id],
          );
        }
      },
    );
  }


  /// 取得資料庫中已使用過的標籤（依最近更新排序，優先提供給標籤選擇區）
  Future<List<String>> getAllUsedTags({int limit = 12}) async {
    final db = await database;
    final rows = await db.query(
      'cards',
      columns: ['tags'],
      where: "tags != ''",
      orderBy: 'updated_at DESC',
    );
    final seen = <String>{};
    for (final row in rows) {
      final raw = (row['tags'] ?? '') as String;
      for (final t in raw.split(',')) {
        final cleaned = t.trim();
        if (cleaned.isNotEmpty) {
          seen.add(cleaned);
          if (seen.length >= limit) return seen.toList();
        }
      }
    }
    return seen.toList();
  }

  Future<int> insertCard(BusinessCard card) async {
    final db = await database;
    return db.insert('cards', card.toMap());
  }

  Future<bool> insertIfNotDuplicate(BusinessCard card) async {
    final db = await database;
    final existing = await db.query(
      'cards',
      where:
          '(name = ? AND name != "") AND ((mobile = ? AND mobile != "") OR (email = ? AND email != ""))',
      whereArgs: [card.name, card.mobile, card.email],
    );
    if (existing.isNotEmpty) return false;
    await db.insert('cards', card.toMap());
    return true;
  }

  Future<int> updateCard(BusinessCard card) async {
    final db = await database;
    return db.update(
      'cards',
      card.copyWith(updatedAt: DateTime.now()).toMap(),
      where: 'id = ?',
      whereArgs: [card.id],
    );
  }

  Future<int> deleteCard(int id) async {
    final db = await database;
    return db.delete('cards', where: 'id = ?', whereArgs: [id]);
  }

  /// 離職交接：將指定人員名下所有公司共用名片批次移交給接任人員並寫入異動紀錄
  Future<int> reassignOwnerCards({
    required String fromOwner,
    required String toOwner,
    required String operatorName,
  }) async {
    final db = await database;
    final rows = await db.query(
      'cards',
      where: 'scope = ? AND owner_name = ?',
      whereArgs: [BusinessCard.scopeCompany, fromOwner],
    );
    if (rows.isEmpty) return 0;

    final now = DateTime.now();
    final ts =
        '${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    int updated = 0;
    for (final row in rows) {
      final card = BusinessCard.fromMap(row);
      final logLine = '[$ts $operatorName] 交接移轉：$fromOwner → $toOwner';
      final nextLog =
          card.auditLog.isEmpty ? logLine : '$logLine\n${card.auditLog}';
      await updateCard(
        card.copyWith(ownerName: toOwner, auditLog: nextLog),
      );
      updated++;
    }
    return updated;
  }

  Future<List<BusinessCard>> getAllCards({
    String query = '',
    String scopeFilter = 'all',
    String countryFilter = 'all',
    String plantFilter = 'all',
    int? limit,
    int? offset,
  }) async {
    final db = await database;
    final trimmed = query.trim();

    final whereClauses = <String>[];
    final whereArgs = <Object?>[];

    if (scopeFilter == BusinessCard.scopeCompany ||
        scopeFilter == BusinessCard.scopePersonal) {
      whereClauses.add('scope = ?');
      whereArgs.add(scopeFilter);
    }

    if (countryFilter != 'all' && countryFilter.isNotEmpty) {
      whereClauses.add('country = ?');
      whereArgs.add(countryFilter);
    }

    if (plantFilter != 'all' && plantFilter.isNotEmpty) {
      whereClauses.add('(plant_code = ? OR group_name LIKE ?)');
      whereArgs.addAll([plantFilter, '%$plantFilter%']);
    }

    // 多關鍵字空白切分 AND 搜尋，每個關鍵字各自相容繁簡與去聲調越文
    if (trimmed.isNotEmpty) {
      final tokens = trimmed
          .split(RegExp(r'\s+'))
          .where((t) => t.isNotEmpty)
          .toList();
      for (final token in tokens) {
        final lower = token.toLowerCase();
        final simp = ChineseConverter.toSimplified(lower);
        final trad = ChineseConverter.toTraditional(lower);
        final noAccent = BusinessCard.normalizeForSearch(lower);
        whereClauses.add(
          '(search_index LIKE ? OR search_index LIKE ? OR search_index LIKE ? OR search_index LIKE ?)',
        );
        whereArgs.addAll(['%$lower%', '%$simp%', '%$trad%', '%$noAccent%']);
      }
    }

    final rows = await db.query(
      'cards',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'updated_at DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(BusinessCard.fromMap).toList();
  }

  Future<List<BusinessCard>> getCompanyColleagues(
    BusinessCard card, {
    int limit = 10,
  }) async {
    final comp = card.company.trim().toLowerCase();
    if (comp.isEmpty) return [];
    final db = await database;
    final where = card.id != null
        ? 'LOWER(TRIM(company)) = ? AND id != ?'
        : 'LOWER(TRIM(company)) = ?';
    final args = card.id != null ? [comp, card.id] : [comp];
    final rows = await db.query(
      'cards',
      where: where,
      whereArgs: args,
      orderBy: 'name ASC',
      limit: limit,
    );
    return rows.map(BusinessCard.fromMap).toList();
  }
}
