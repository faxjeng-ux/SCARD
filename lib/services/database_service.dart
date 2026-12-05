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
      version: 5,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE cards (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            scope TEXT NOT NULL DEFAULT 'personal',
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
        // v5: 使用修正後的繁簡 Map 重新建立所有既有資料的全文索引
        final rows = await db.query('cards');
        for (final row in rows) {
          final card = BusinessCard.fromMap(row);
          await db.update(
            'cards',
            {'search_index': card.buildSearchIndex()},
            where: 'id = ?',
            whereArgs: [card.id],
          );
        }
      },
    );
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

  Future<List<BusinessCard>> getAllCards({
    String query = '',
    String scopeFilter = 'all',
    String countryFilter = 'all',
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

    if (trimmed.isNotEmpty) {
      final lower = trimmed.toLowerCase();
      final simp = ChineseConverter.toSimplified(lower);
      final trad = ChineseConverter.toTraditional(lower);
      final noAccent = BusinessCard.normalizeForSearch(lower);
      whereClauses.add(
        '(search_index LIKE ? OR search_index LIKE ? OR search_index LIKE ? OR search_index LIKE ?)',
      );
      whereArgs.addAll(['%$lower%', '%$simp%', '%$trad%', '%$noAccent%']);
    }

    final rows = await db.query(
      'cards',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'updated_at DESC',
    );
    return rows.map(BusinessCard.fromMap).toList();
  }
}
