import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local persistence (spec §9). SQLite on Android/iOS; in memory on the web demo.
/// Rows are JSON documents keyed by id: transactions, accounts, planning records
/// (goals, contributions, budgets, debts, tagged by `entity`), the sync queue and key/value meta.
abstract class LocalDb {
  static Future<LocalDb> open() async => kIsWeb ? _MemoryDb() : await _SqliteDb.open();

  Future<List<Map<String, dynamic>>> all(String table);
  Future<void> put(String table, String id, Map<String, dynamic> doc);
  Future<void> remove(String table, String id);
  Future<void> clear(String table);
  Future<String?> meta(String key);
  Future<void> setMeta(String key, String? value);
}

const tables = ['transactions', 'accounts', 'planning', 'sync_queue'];

class _SqliteDb implements LocalDb {
  _SqliteDb(this.db);
  final Database db;

  static Future<_SqliteDb> open() async {
    final path = p.join(await getDatabasesPath(), 'eparnio.db');
    Future<void> create(Database db) async {
      for (final t in tables) {
        await db.execute('CREATE TABLE IF NOT EXISTS $t (id TEXT PRIMARY KEY, doc TEXT NOT NULL, updated_at INTEGER NOT NULL)');
      }
      await db.execute('CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT)');
    }

    // v2 adds the planning table; creating "if not exists" upgrades v1 in place.
    final db = await openDatabase(path, version: 2, onCreate: (db, _) => create(db), onUpgrade: (db, from, to) => create(db));
    return _SqliteDb(db);
  }

  @override
  Future<List<Map<String, dynamic>>> all(String table) async => [
        for (final r in await db.query(table, orderBy: 'updated_at')) jsonDecode(r['doc'] as String) as Map<String, dynamic>
      ];

  @override
  Future<void> put(String table, String id, Map<String, dynamic> doc) => db.insert(
        table,
        {'id': id, 'doc': jsonEncode(doc), 'updated_at': DateTime.now().microsecondsSinceEpoch},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<void> remove(String table, String id) => db.delete(table, where: 'id = ?', whereArgs: [id]);

  @override
  Future<void> clear(String table) => db.delete(table);

  @override
  Future<String?> meta(String key) async =>
      (await db.query('meta', where: 'key = ?', whereArgs: [key])).firstOrNull?['value'] as String?;

  @override
  Future<void> setMeta(String key, String? value) =>
      db.insert('meta', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
}

class _MemoryDb implements LocalDb {
  final _t = {for (final t in tables) t: <String, Map<String, dynamic>>{}};
  final _meta = <String, String?>{};
  @override
  Future<List<Map<String, dynamic>>> all(String table) async => _t[table]!.values.toList();
  @override
  Future<void> put(String table, String id, Map<String, dynamic> doc) async => _t[table]![id] = doc;
  @override
  Future<void> remove(String table, String id) async => _t[table]!.remove(id);
  @override
  Future<void> clear(String table) async => _t[table]!.clear();
  @override
  Future<String?> meta(String key) async => _meta[key];
  @override
  Future<void> setMeta(String key, String? value) async => _meta[key] = value;
}
