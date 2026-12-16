/// The set of supported SQLite column types.
enum ColumnType { integer, text, real, blob }

/// A single column definition in a [TableDef].
///
/// Use the builder functions ([integer], [text], [real], [blob]) to create
/// instances, then chain modifiers via [ColMod]:
///
/// ```dart
/// integer('id').primaryKey().autoIncrement()
/// ```
class Col {
  final String name;
  final ColumnType type;
  final bool isPrimaryKey;
  final bool isAutoIncrement;
  final bool isRequired;
  final String? defaultValue;

  const Col({
    required this.name,
    required this.type,
    this.isPrimaryKey = false,
    this.isAutoIncrement = false,
    this.isRequired = false,
    this.defaultValue,
  });

  /// Returns the full SQL column definition string.
  ///
  /// Example: `"id" INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL DEFAULT 0`
  String get definition {
    final buf = StringBuffer(name);
    buf.write(' ${type.name.toUpperCase()}');
    if (isPrimaryKey) buf.write(' PRIMARY KEY');
    if (isAutoIncrement) buf.write(' AUTOINCREMENT');
    if (isRequired) buf.write(' NOT NULL');
    if (defaultValue != null) buf.write(' DEFAULT $defaultValue');
    return buf.toString();
  }
}

/// Creates an `INTEGER` column definition.
Col integer(String name) => Col(name: name, type: ColumnType.integer);

/// Creates a `TEXT` column definition.
Col text(String name) => Col(name: name, type: ColumnType.text);

/// Creates a `REAL` column definition.
Col real(String name) => Col(name: name, type: ColumnType.real);

/// Creates a `BLOB` column definition.
Col blob(String name) => Col(name: name, type: ColumnType.blob);

/// Chainable modifiers for [Col].
extension ColMod on Col {
  /// Marks the column as `PRIMARY KEY`.
  Col primaryKey() => Col(
    name: name,
    type: type,
    isPrimaryKey: true,
    isAutoIncrement: isAutoIncrement,
    isRequired: isRequired,
    defaultValue: defaultValue,
  );

  /// Marks the column as `AUTOINCREMENT` (implies `INTEGER PRIMARY KEY`).
  Col autoIncrement() => Col(
    name: name,
    type: type,
    isPrimaryKey: isPrimaryKey,
    isAutoIncrement: true,
    isRequired: isRequired,
    defaultValue: defaultValue,
  );

  /// Marks the column as `NOT NULL`.
  Col required() => Col(
    name: name,
    type: type,
    isPrimaryKey: isPrimaryKey,
    isAutoIncrement: isAutoIncrement,
    isRequired: true,
    defaultValue: defaultValue,
  );

  /// Sets a `DEFAULT` value for the column.
  Col defaultTo(String value) => Col(
    name: name,
    type: type,
    isPrimaryKey: isPrimaryKey,
    isAutoIncrement: isAutoIncrement,
    isRequired: isRequired,
    defaultValue: value,
  );
}

/// A declarative table schema definition.
///
/// Used with [PulseDb.open] for auto-sync or with [Migration.table] for
/// migration-based setup.
///
/// ```dart
/// final usersTable = TableDef('users', [
///   integer('id').primaryKey().autoIncrement(),
///   text('name').required(),
/// ]);
/// ```
class TableDef {
  final String name;
  final List<Col> columns;

  const TableDef(this.name, this.columns);

  /// Generates a `CREATE TABLE` SQL string from the column definitions.
  String get createSql {
    final defs = columns.map((c) => c.definition).join(', ');
    return 'CREATE TABLE "$name" ($defs)';
  }

  /// Returns the name of the primary key column, or `'id'` if none found.
  String get pkName {
    try {
      return columns.firstWhere((c) => c.isPrimaryKey).name;
    } catch (_) {
      return 'id';
    }
  }
}
