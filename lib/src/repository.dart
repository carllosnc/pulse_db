import 'dart:async';

import '../pulse_db.dart';

/// A typed repository wrapping a [PulseDb] instance for a single [TableDef].
///
/// Provides typed CRUD operations, reactive watches, and isolate-computed
/// queries — all scoped to [table].
///
/// Subclass or use [MapRepository] for map-based access.
class Repository<T> {
  final PulseDb _db;
  final TableDef table;
  final T Function(Map<String, dynamic>) fromRow;
  final Map<String, dynamic> Function(T) toRow;

  Repository(
    this._db, {
    required this.table,
    required this.fromRow,
    required this.toRow,
  });

  /// A broadcast stream that emits all rows of [table] on every change.
  Stream<List<T>> watch() =>
      _db.watch(table.name).map((rows) => rows.map(fromRow).toList());

  /// Like [watch] but with pagination via [limit] and [offset].
  ///
  /// Re-emits the paginated result set whenever the table changes.
  Stream<List<T>> watchCursor({int? limit, int? offset}) => _db
      .watchCursor(table.name, limit: limit, offset: offset)
      .map((rows) => rows.map(fromRow).toList());

  /// Like [watch] but filtered by [where] with bound [args].
  ///
  /// Example: `repo.watchWhere('age > ?', [18])`
  Stream<List<T>> watchWhere(String where, [List<Object?> args = const []]) =>
      _db
          .watchQuery('SELECT * FROM "${table.name}" WHERE $where', args)
          .map((rows) => rows.map(fromRow).toList());

  /// Inserts [value] and returns the new row id.
  int insert(T value) => _db.insert(table.name, toRow(value));

  /// Inserts multiple [values] in a single transaction.
  ///
  /// Returns the number of rows inserted.
  int insertAll(List<T> values) =>
      _db.insertAll(table.name, values.map(toRow).toList());

  /// Updates rows matched by [ids] on the `id` column.
  int updateAll(Map<String, dynamic> values, List<int> ids) =>
      _db.updateAll(table.name, values, ids);

  /// Inserts or updates [value] based on [conflictColumn].
  int upsert(T value, String conflictColumn) =>
      _db.upsert(table.name, toRow(value), conflictColumn);

  /// Updates rows matching [where] with the supplied [values].
  int update(
    Map<String, dynamic> values, {
    required String where,
    List<Object?> whereArgs = const [],
  }) => _db.update(table.name, values, where, whereArgs);

  /// Deletes the row identified by [id] (using [TableDef.pkName]).
  int delete(dynamic id) => _db.delete(table.name, '${table.pkName} = ?', [id]);

  /// Deletes rows matching [where] with bound [whereArgs].
  int deleteWhere(String where, [List<Object?> whereArgs = const []]) =>
      _db.delete(table.name, where, whereArgs);

  /// Offloads a computation to a separate isolate, passing a fresh [PulseDb]
  /// connection to the same database file.
  Future<R> compute<R>(FutureOr<R> Function(PulseDb db) fn) => _db.compute(fn);

  /// Fetches a single row by [id] (using [TableDef.pkName]), or `null`.
  T? get(dynamic id) {
    final rows = _db.query(
      'SELECT * FROM "${table.name}" WHERE ${table.pkName} = ?',
      [id],
    );
    return rows.isEmpty ? null : fromRow(rows.first);
  }
}

/// A [Repository] that works directly with `Map<String, dynamic>` rows.
///
/// No model class required. Ideal for quick prototyping or dynamic data.
class MapRepository extends Repository<Map<String, dynamic>> {
  // ignore: use_super_parameters
  MapRepository(PulseDb db, TableDef table)
    : super(db, table: table, fromRow: (m) => m, toRow: (m) => m);
}

/// Extension on [PulseDb] to quickly create a [MapRepository].
extension PulseDbRepo on PulseDb {
  /// Creates a [MapRepository] for [table] bound to this database.
  MapRepository repository(TableDef table) => MapRepository(this, table);
}
