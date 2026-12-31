import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'status.dart';

/// One logged sample. `ts` is epoch millis.
class Reading {
  final int ts;
  final int percent;
  final bool charging;
  final bool reachable;

  const Reading({
    required this.ts,
    required this.percent,
    required this.charging,
    required this.reachable,
  });

  DateTime get time => DateTime.fromMillisecondsSinceEpoch(ts);

  factory Reading.fromRow(Map<String, Object?> r) => Reading(
        ts: r['ts'] as int,
        percent: (r['percent'] as int),
        charging: (r['charging'] as int) == 1,
        reachable: (r['reachable'] as int) == 1,
      );
}

/// SQLite history of every poll (foreground 5 s + background 15 min, and the
/// native worker writes to the SAME db file — see RefreshLog.kt). Keeps ~30
/// days and prunes older rows. Shared file name/schema with Kotlin: keep them
/// in step.
class ReadingLog {
  ReadingLog._();
  static final ReadingLog instance = ReadingLog._();

  static const String dbFileName = 'mifi_readings.db';
  static const String table = 'readings';
  static const int retentionDays = 30;

  Database? _db;

  Future<Database> get _database async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    final path = p.join(dir, dbFileName);
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, v) async {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS $table (
            ts INTEGER PRIMARY KEY,
            percent INTEGER NOT NULL,
            charging INTEGER NOT NULL,
            reachable INTEGER NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX IF NOT EXISTS idx_ts ON $table(ts)');
      },
    );
    return _db!;
  }

  /// Insert a reading. Reachable=false rows are logged too (as a gap marker),
  /// but percent/charging carry the last-known values from the caller.
  Future<void> insert({
    required Status? status,
    required bool reachable,
    required int lastPercent,
    required bool lastCharging,
    int? atMillis,
  }) async {
    final db = await _database;
    final ts = atMillis ?? DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      table,
      {
        'ts': ts,
        'percent': status?.percent ?? lastPercent,
        'charging': (status?.charging ?? lastCharging) ? 1 : 0,
        'reachable': reachable ? 1 : 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// All readings newer than [since], oldest first.
  Future<List<Reading>> since(DateTime since) async {
    final db = await _database;
    final rows = await db.query(
      table,
      where: 'ts >= ?',
      whereArgs: [since.millisecondsSinceEpoch],
      orderBy: 'ts ASC',
    );
    return rows.map(Reading.fromRow).toList();
  }

  /// The most recent [limit] readings, oldest first.
  Future<List<Reading>> recent({int limit = 500}) async {
    final db = await _database;
    final rows = await db.query(table, orderBy: 'ts DESC', limit: limit);
    return rows.reversed.map(Reading.fromRow).toList();
  }

  Future<int> count() async {
    final db = await _database;
    final r = await db.rawQuery('SELECT COUNT(*) c FROM $table');
    return (r.first['c'] as int?) ?? 0;
  }

  Future<DateTime?> firstTimestamp() async {
    final db = await _database;
    final r = await db.rawQuery('SELECT MIN(ts) m FROM $table');
    final m = r.first['m'] as int?;
    return m == null ? null : DateTime.fromMillisecondsSinceEpoch(m);
  }

  /// All readings, newest first, capped at [limit] (for the Logs table).
  Future<List<Reading>> all({int limit = 5000}) async {
    final db = await _database;
    final rows = await db.query(table, orderBy: 'ts DESC', limit: limit);
    return rows.map(Reading.fromRow).toList();
  }

  /// Drop rows older than the retention window.
  Future<void> prune() async {
    final db = await _database;
    final cutoff = DateTime.now()
        .subtract(const Duration(days: retentionDays))
        .millisecondsSinceEpoch;
    await db.delete(table, where: 'ts < ?', whereArgs: [cutoff]);
  }
}
