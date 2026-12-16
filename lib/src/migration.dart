import 'schema.dart';

/// A single versioned migration.
///
/// Each migration has a unique [version] number and an [up] SQL script.
/// An optional [down] script enables rollback via [PulseDb.migrateTo].
class Migration {
  final int version;
  final String up;
  final String? down;

  const Migration({required this.version, required this.up, this.down});

  /// Creates a migration from a [TableDef].
  ///
  /// The generated `CREATE TABLE` uses `IF NOT EXISTS` to avoid collision
  /// when the table already exists (e.g. from schema sync).
  factory Migration.table(int version, TableDef table) => Migration(
    version: version,
    up: table.createSql.replaceFirst(
      'CREATE TABLE',
      'CREATE TABLE IF NOT EXISTS',
    ),
  );
}
