import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'exceptions.dart';
import 'table_notifier.dart';
import 'migration.dart';
import 'table_tracker.dart' as tracker;
import 'schema.dart';

/// A lightweight reactive SQLite wrapper.
///
/// Provides synchronous CRUD operations, reactive [watch] streams, isolate-based
/// query offloading via [compute], automatic schema synchronization, and
/// versioned migrations.
class PulseDb {
  Database? _db;
  late TableNotifier _notifier;
  bool _isOpen = false;
  bool _inTransaction = false;
  final Set<String> _pendingTables = {};
  String? _path;
  File? _lockFile;

  /// Opens a database at the application documents directory.
  ///
  /// Convenience factory that resolves the path via `getApplicationDocumentsDirectory()`
  /// when [path] is not provided. Equivalent to creating a [PulseDb] and calling [open].
  ///
  /// [databaseName] is only used when [path] is `null`.
  /// [migrations] are applied in order of their [Migration.version].
  /// [tables] are auto-created and kept in sync with the schema definitions.
  static Future<PulseDb> openAsync({String? path, String databaseName = 'default.db', List<Migration> migrations = const [], List<TableDef> tables = const []}) async {
    final db = PulseDb();
    db.open(path: path ?? '${(await getApplicationDocumentsDirectory()).path}/$databaseName', migrations: migrations, tables: tables);
    return db;
  }

  /// The file path of the opened database, or `null` if not yet open.
  String? get path => _path;

  /// Opens or creates a SQLite database at [path].
  ///
  /// If [tables] is provided, missing tables are created via `CREATE TABLE IF NOT EXISTS`
  /// and new columns are added automatically when the [TableDef] changes (schema sync).
  ///
  /// If [migrations] is provided, unapplied migrations are executed in ascending
  /// [Migration.version] order.
  ///
  /// Throws [PulseDbException] if another `PulseDb` instance already holds an
  /// exclusive lock on the database file.
  void open({required String path, List<Migration> migrations = const [], List<TableDef> tables = const []}) {
    _open(path: path, migrations: migrations, tables: tables, acquireLock: true);
  }

  void _open({required String path, List<Migration> migrations = const [], List<TableDef> tables = const [], bool acquireLock = false}) {
    if (acquireLock && path != ':memory:') {
      _acquireLock(path);
    }
    _path = path;
    _db = sqlite3.open(path);
    _notifier = TableNotifier();
    _isOpen = true;
    if (tables.isNotEmpty) {
      _syncTables(tables);
    }
    if (migrations.isNotEmpty) {
      _runMigrations(migrations);
    }
  }

  void _acquireLock(String path) {
    _lockFile = File('$path.lock');
    if (_lockFile!.existsSync()) {
      _lockFile = null;
      throw PulseDbException('Database is already locked by another process');
    }
    _lockFile!.writeAsStringSync('$pid\n');
  }

  void _releaseLock() {
    try {
      _lockFile?.deleteSync();
    } catch (_) {}
    _lockFile = null;
  }

  /// Closes the database connection, releases the lock file, and disposes
  /// the table notifier. Safe to call even if already closed.
  void close() {
    _notifier.dispose();
    _db?.close();
    _db = null;
    _isOpen = false;
    _releaseLock();
  }

  /// Whether the database is currently open and ready for queries.
  bool get isOpen => _isOpen;

  void _ensureOpen() {
    if (!_isOpen || _db == null) {
      throw PulseDbClosedException('Database is not open');
    }
  }

  T _wrapExceptions<T>(T Function() block) {
    try {
      return block();
    } on SqliteException catch (e) {
      if (e.resultCode == 19) {
        throw PulseDbConstraintException(e.message, e);
      } else if (e.message.contains('no such table') || e.message.contains('no such column') || e.message.contains('has no column named')) {
        throw PulseDbSchemaException(e.message, e);
      }
      throw PulseDbException(e.message, e);
    } catch (e) {
      if (e is PulseDbException) rethrow;
      throw PulseDbException(e.toString(), e);
    }
  }

  /// Inserts multiple rows into [table] inside a single transaction.
  ///
  /// Returns the number of rows inserted. The transaction is rolled back on
  /// any error (all-or-nothing).
  int insertAll(String table, List<Map<String, dynamic>> data) {
    if (data.isEmpty) return 0;
    transaction(() {
      for (final row in data) {
        insert(table, row);
      }
    });
    return data.length;
  }

  /// Updates multiple rows in [table] matched by [ids] on the `id` column,
  /// inside a single transaction.
  ///
  /// Returns the number of rows updated.
  int updateAll(String table, Map<String, dynamic> data, List<int> ids) {
    if (ids.isEmpty) return 0;
    transaction(() {
      for (final id in ids) {
        update(table, data, 'id = ?', [id]);
      }
    });
    return ids.length;
  }

  /// Inserts a row or updates it if [conflictColumn] already exists.
  ///
  /// Uses `INSERT ... ON CONFLICT DO UPDATE`. Returns the number of affected
  /// rows via [execute].
  int upsert(String table, Map<String, dynamic> data, String conflictColumn) {
    _ensureOpen();
    final columns = data.keys.join(', ');
    final placeholders = data.keys.map((_) => '?').join(', ');
    final updates = data.keys.map((k) => '"$k" = EXCLUDED."$k"').join(', ');
    final values = data.values.toList();
    return execute(
      'INSERT INTO "$table" ($columns) VALUES ($placeholders) ON CONFLICT ($conflictColumn) DO UPDATE SET $updates',
      values,
    );
  }

  /// A broadcast stream of table-name sets that have been modified.
  ///
  /// Each event contains the set of table names that were changed since the
  /// last emission. Emissions are debounced (default 50ms).
  Stream<Set<String>> get changes => _notifier.changes;

  /// Runs a raw `SELECT` query and returns the result rows.
  ///
  /// [sql] may contain `?` placeholders that are bound to [params] in order.
  List<Map<String, dynamic>> query(String sql, [List<Object?> params = const []]) {
    _ensureOpen();
    return _wrapExceptions(() {
      final rows = _db!.select(sql, params);
      return rows.map((r) => Map<String, dynamic>.from(r)).toList();
    });
  }

  /// Runs an arbitrary SQL statement (INSERT, UPDATE, DELETE, DDL, etc.).
  ///
  /// Returns the number of affected rows. Table references in [sql] are
  /// extracted to trigger reactive [watch] / [watchQuery] streams.
  int execute(String sql, [List<Object?> params = const []]) {
    _ensureOpen();
    return _wrapExceptions(() {
      final tables = tracker.extractTables(sql);
      _db!.execute(sql, params);
      final affected = _db!.updatedRows;
      if (_inTransaction) {
        _pendingTables.addAll(tables);
      } else {
        _notifier.notify(tables);
      }
      return affected;
    });
  }

  /// Offloads a read-only (or isolated write) operation to a separate isolate.
  ///
  /// Opens a fresh connection to the same database file inside the isolate,
  /// runs [fn] with that connection, and returns the result. Changes made in
  /// the isolate are immediately visible to the main instance.
  ///
  /// Throws [PulseDbException] for `:memory:` databases (cannot share across
  /// isolates).
  Future<T> compute<T>(FutureOr<T> Function(PulseDb db) fn) async {
    _ensureOpen();
    final filePath = _path;
    if (filePath == ':memory:') {
      throw PulseDbException('compute() is not supported for in-memory databases');
    }
    return Isolate.run(() async {
      final db = PulseDb();
      db._open(path: filePath!, acquireLock: false);
      try {
        return await fn(db);
      } finally {
        db.close();
      }
    });
  }

  /// Inserts a single row into [table] and returns the new row id.
  ///
  /// Triggers reactive streams for [table].
  int insert(String table, Map<String, dynamic> data) {
    final columns = data.keys.join(', ');
    final placeholders = data.keys.map((_) => '?').join(', ');
    final values = data.values.toList();
    execute('INSERT INTO "$table" ($columns) VALUES ($placeholders)', values);
    return _db!.lastInsertRowId;
  }

  /// Updates rows in [table] matching [where] with the supplied [data].
  ///
  /// Returns the number of affected rows. Triggers reactive streams if the
  /// update is not inside a transaction.
  int update(String table, Map<String, dynamic> data, String where, [List<Object?> whereArgs = const []]) {
    final setClause = data.keys.map((k) => '$k = ?').join(', ');
    final values = [...data.values, ...whereArgs];
    return execute('UPDATE "$table" SET $setClause WHERE $where', values);
  }

  /// Deletes rows from [table] matching [where].
  ///
  /// Returns the number of deleted rows.
  int delete(String table, String where, [List<Object?> whereArgs = const []]) {
    return execute('DELETE FROM "$table" WHERE $where', whereArgs);
  }

  /// Runs [fn] inside a SQLite transaction.
  ///
  /// Commits automatically on success and rolls back on any exception.
  /// Nested transactions are not supported and throw [PulseDbTransactionException].
  /// Reactive streams are notified once after commit with all affected tables.
  void transaction(void Function() fn) {
    _ensureOpen();
    if (_inTransaction) {
      throw PulseDbTransactionException('Nested transactions are not supported');
    }
    _inTransaction = true;
    _pendingTables.clear();
    _wrapExceptions(() => _db!.execute('BEGIN'));
    try {
      fn();
      _wrapExceptions(() => _db!.execute('COMMIT'));
    } catch (e) {
      _wrapExceptions(() => _db!.execute('ROLLBACK'));
      _pendingTables.clear();
      _inTransaction = false;
      if (e is PulseDbException) rethrow;
      throw PulseDbTransactionException('Transaction failed: $e', e);
    }
    _inTransaction = false;
    if (_pendingTables.isNotEmpty) {
      _notifier.notify(Set.of(_pendingTables));
      _pendingTables.clear();
    }
  }

  /// Returns a broadcast stream that emits the full table contents on every
  /// insert, update, or delete affecting [table].
  ///
  /// The first emission happens immediately upon subscription.
  Stream<List<Map<String, dynamic>>> watch(String table) {
    _ensureOpen();
    return _watchQuery('SELECT * FROM "$table"', []);
  }

  /// Like [watch] but with pagination via [limit] and [offset].
  ///
  /// Re-emits the paginated result set whenever the table changes.
  /// When [offset] is provided without [limit], all rows from [offset]
  /// onward are returned (uses `LIMIT -1 OFFSET ?`).
  Stream<List<Map<String, dynamic>>> watchCursor(String table, {int? limit, int? offset}) {
    _ensureOpen();
    final buf = StringBuffer('SELECT * FROM "$table"');
    if (limit != null) {
      buf.write(' LIMIT $limit');
      if (offset != null) buf.write(' OFFSET $offset');
    } else if (offset != null) {
      buf.write(' LIMIT -1 OFFSET $offset');
    }
    return _watchQuery(buf.toString(), []);
  }

  /// Returns a broadcast stream that re-runs an arbitrary SQL query
  /// whenever any table referenced in the SQL changes.
  ///
  /// [sql] may contain `?` placeholders for [params]. Table names are
  /// extracted automatically via [extractTables].
  Stream<List<Map<String, dynamic>>> watchQuery(String sql, [List<Object?> params = const []]) {
    _ensureOpen();
    return _watchQuery(sql, params);
  }

  /// Like [watchQuery] but appends `LIMIT` / `OFFSET` clauses to the SQL.
  ///
  /// [limit] and [offset] are appended as literal integers (not bound params).
  /// When [offset] is provided without [limit], `LIMIT -1` is used.
  Stream<List<Map<String, dynamic>>> watchQueryCursor(
    String sql, {
    List<Object?> params = const [],
    int? limit,
    int? offset,
  }) {
    _ensureOpen();
    final buf = StringBuffer(sql);
    if (limit != null) {
      buf.write(' LIMIT $limit');
      if (offset != null) buf.write(' OFFSET $offset');
    } else if (offset != null) {
      buf.write(' LIMIT -1 OFFSET $offset');
    }
    return _watchQuery(buf.toString(), params);
  }

  Stream<List<Map<String, dynamic>>> _watchQuery(String sql, List<Object?> params) {
    final tables = tracker.extractTables(sql);
    late final StreamController<List<Map<String, dynamic>>> controller;
    StreamSubscription<Set<String>>? sub;
    var started = false;

    void emit() {
      if (!_isOpen) return;
      try {
        controller.add(query(sql, params));
      } catch (e) {
        controller.addError(e);
      }
    }

    controller = StreamController<List<Map<String, dynamic>>>.broadcast(
      onListen: () {
        if (started) return;
        started = true;
        emit();
        sub = _notifier.changes.where((changed) => changed.any((t) => tables.contains(t))).listen((_) => emit());
      },
      onCancel: () => sub?.cancel(),
    );

    return controller.stream;
  }

  void _syncTables(List<TableDef> tables) {
    _db!.execute('''CREATE TABLE IF NOT EXISTS _meta_schema (
      table_name TEXT PRIMARY KEY,
      columns_hash TEXT NOT NULL,
      updated_at TEXT NOT NULL DEFAULT (datetime('now'))
    )''');

    for (final table in tables) {
      _syncTable(table);
    }
  }

  void _syncTable(TableDef table) {
    final hash = _schemaHash(table);
    final rows = query('SELECT columns_hash FROM _meta_schema WHERE table_name = ?', [table.name]);

    if (rows.isEmpty) {
      _db!.execute(table.createSql.replaceFirst('CREATE TABLE', 'CREATE TABLE IF NOT EXISTS'));
    } else if (rows.first['columns_hash'] != hash) {
      _addMissingColumns(table);
    } else {
      return;
    }

    _db!.execute('INSERT OR REPLACE INTO _meta_schema (table_name, columns_hash) VALUES (?, ?)', [table.name, hash]);
  }

  void _addMissingColumns(TableDef table) {
    final existing = query('PRAGMA table_info("${table.name}")');
    final existingNames = existing.map((r) => r['name'] as String).toSet();
    for (final col in table.columns) {
      if (!existingNames.contains(col.name)) {
        _db!.execute('ALTER TABLE "${table.name}" ADD COLUMN ${col.definition}');
      }
    }
  }

  static String _schemaHash(TableDef table) => table.columns.map((c) => c.definition).join('||');

  void _ensureMetaMigrationsTable() {
    _db!.execute('''CREATE TABLE IF NOT EXISTS _meta_migrations (
      version INTEGER PRIMARY KEY,
      applied_at TEXT NOT NULL DEFAULT (datetime('now'))
    )''');
  }

  Set<int> _getAppliedVersions() {
    return _db!.select('SELECT version FROM _meta_migrations')
        .map((r) => r.columnAt(0) as int).toSet();
  }

  void _runMigrations(List<Migration> migrations) {
    _ensureMetaMigrationsTable();
    final applied = _getAppliedVersions();

    for (final m in migrations) {
      if (!applied.contains(m.version)) {
        _db!.execute(m.up);
        _db!.execute('INSERT INTO _meta_migrations (version) VALUES (?)', [m.version]);
      }
    }
  }

  /// Migrates the database up or down to [version].
  ///
  /// When [version] is higher than the current max applied version, unapplied
  /// migrations are run forward in order. When [version] is lower, migrations
  /// are rolled back in reverse order using their [Migration.down] scripts.
  ///
  /// Throws [PulseDbException] if a roll-back encounters a migration with no
  /// down script.
  void migrateTo(int version, List<Migration> migrations) {
    _ensureOpen();
    _ensureMetaMigrationsTable();
    final applied = _getAppliedVersions();
    final maxApplied = applied.isEmpty ? 0 : applied.reduce((a, b) => a > b ? a : b);

    if (version > maxApplied) {
      final toApply = migrations.where((m) => m.version > maxApplied && m.version <= version).toList()
        ..sort((a, b) => a.version.compareTo(b.version));
      for (final m in toApply) {
        if (applied.contains(m.version)) continue;
        _wrapExceptions(() => _db!.execute(m.up));
        _db!.execute('INSERT INTO _meta_migrations (version) VALUES (?)', [m.version]);
      }
    } else if (version < maxApplied) {
      final toRollback = migrations.where((m) => m.version > version && m.version <= maxApplied).toList()
        ..sort((a, b) => b.version.compareTo(a.version));
      for (final m in toRollback) {
        if (m.down == null) {
          throw PulseDbException('Migration ${m.version} has no down script, cannot roll back');
        }
        _wrapExceptions(() => _db!.execute(m.down!));
        _db!.execute('DELETE FROM _meta_migrations WHERE version = ?', [m.version]);
      }
    }
  }

  /// Returns the subset of [migrations] that have not yet been applied.
  ///
  /// This is a dry-run / preview — no database changes are made.
  List<Migration> previewMigrations(List<Migration> migrations) {
    _ensureOpen();
    _ensureMetaMigrationsTable();
    final applied = _getAppliedVersions();
    return migrations.where((m) => !applied.contains(m.version)).toList();
  }
}
