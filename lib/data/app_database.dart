import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Single on-device SQLite database for the whole app.
///
/// Access it through [AppDatabase.instance]. The underlying [Database] is
/// opened lazily the first time it's needed and reused afterwards.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const _dbName = 'kleanbotics.db';
  static const _dbVersion = 1;

  Database? _db;

  Future<Database> get database async {
    return _db ??= await _open();
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _createSchema,
    );
  }

  Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE users (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        phone         TEXT,
        email         TEXT,
        created_at    INTEGER NOT NULL,
        last_login_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE robots (
        id           INTEGER PRIMARY KEY AUTOINCREMENT,
        badge        TEXT NOT NULL,
        name         TEXT NOT NULL,
        mac          TEXT NOT NULL UNIQUE,
        dbm          TEXT NOT NULL,
        last_seen_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE farm_setups (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        robot_name    TEXT NOT NULL,
        location      TEXT NOT NULL,
        capacity      REAL NOT NULL,
        capacity_unit TEXT NOT NULL,
        total_panels  INTEGER NOT NULL,
        row_count     INTEGER NOT NULL,
        created_at    INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE farm_rows (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        setup_id    INTEGER NOT NULL,
        row_index   INTEGER NOT NULL,
        panel_count INTEGER NOT NULL,
        FOREIGN KEY (setup_id) REFERENCES farm_setups (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE performance_sessions (
        id                INTEGER PRIMARY KEY AUTOINCREMENT,
        robot_name        TEXT NOT NULL,
        energy_kwh        REAL NOT NULL,
        battery_health    INTEGER NOT NULL,
        cleaning_cycles   INTEGER NOT NULL,
        panels_cleaned    INTEGER NOT NULL,
        uptime            REAL NOT NULL,
        runtime_hours     REAL NOT NULL,
        water_used        REAL NOT NULL,
        distance_km       REAL NOT NULL,
        obstacles_avoided INTEGER NOT NULL,
        rain_pauses       INTEGER NOT NULL,
        edge_stops        INTEGER NOT NULL,
        recorded_at       INTEGER NOT NULL
      )
    ''');
  }

  // ---- Users ----------------------------------------------------------------

  /// Records a login. Reuses the existing row for this phone/email if present,
  /// otherwise inserts a new user. Returns the user id.
  Future<int> saveLogin({String? phone, String? email}) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    final existing = await db.query(
      'users',
      where: 'phone IS ? AND email IS ?',
      whereArgs: [phone, email],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final id = existing.first['id'] as int;
      await db.update(
        'users',
        {'last_login_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      return id;
    }

    return db.insert('users', {
      'phone': phone,
      'email': email,
      'created_at': now,
      'last_login_at': now,
    });
  }

  Future<AppUser?> latestUser() async {
    final db = await database;
    final rows = await db.query(
      'users',
      orderBy: 'last_login_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AppUser.fromMap(rows.first);
  }

  // ---- Robots ---------------------------------------------------------------

  /// Upserts scanned robots, keyed by MAC address.
  Future<void> saveScannedRobots(List<ScannedRobot> robots) async {
    final db = await database;
    final batch = db.batch();
    for (final r in robots) {
      batch.insert(
        'robots',
        r.toMap()..remove('id'),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<ScannedRobot>> allRobots() async {
    final db = await database;
    final rows = await db.query('robots', orderBy: 'name ASC');
    return rows.map(ScannedRobot.fromMap).toList();
  }

  // ---- Farm setups ----------------------------------------------------------

  /// Inserts a farm setup plus one `farm_rows` row per entry in
  /// [FarmSetup.panelsPerRow], inside a transaction. Returns the setup id.
  Future<int> insertFarmSetup(FarmSetup setup) async {
    final db = await database;
    return db.transaction((txn) async {
      final setupId = await txn.insert('farm_setups', setup.toMap()..remove('id'));
      for (var i = 0; i < setup.panelsPerRow.length; i++) {
        await txn.insert('farm_rows', {
          'setup_id': setupId,
          'row_index': i,
          'panel_count': setup.panelsPerRow[i],
        });
      }
      return setupId;
    });
  }

  Future<List<FarmSetup>> allFarmSetups() async {
    final db = await database;
    final rows = await db.query('farm_setups', orderBy: 'created_at DESC');
    final setups = <FarmSetup>[];
    for (final row in rows) {
      final id = row['id'] as int;
      final rowCounts = await _panelsPerRow(db, id);
      setups.add(FarmSetup.fromMap(row, panelsPerRow: rowCounts));
    }
    return setups;
  }

  Future<FarmSetup?> latestFarmSetup() async {
    final db = await database;
    final rows = await db.query(
      'farm_setups',
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final id = rows.first['id'] as int;
    final rowCounts = await _panelsPerRow(db, id);
    return FarmSetup.fromMap(rows.first, panelsPerRow: rowCounts);
  }

  Future<List<int>> _panelsPerRow(Database db, int setupId) async {
    final rows = await db.query(
      'farm_rows',
      where: 'setup_id = ?',
      whereArgs: [setupId],
      orderBy: 'row_index ASC',
    );
    return rows.map((r) => r['panel_count'] as int).toList();
  }

  // ---- Performance ----------------------------------------------------------

  Future<int> insertPerformanceSession(PerformanceSession session) async {
    final db = await database;
    return db.insert('performance_sessions', session.toMap()..remove('id'));
  }

  Future<List<PerformanceSession>> allPerformanceSessions() async {
    final db = await database;
    final rows = await db.query(
      'performance_sessions',
      orderBy: 'recorded_at DESC',
    );
    return rows.map(PerformanceSession.fromMap).toList();
  }
}