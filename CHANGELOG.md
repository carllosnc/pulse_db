# Changelog

## 1.0.0

### Core
- **Split Flutter from Dart core** — `PulseDb` class in `database.dart` is now pure Dart with no `path_provider` dependency. `PulseDb.open()` is usable from pure Dart projects.
- **`PulseDb.openAsync()` moved to top-level `openAsync()`** — the convenience factory now lives in `client.dart` alongside the mixin. Update imports from `PulseDb.openAsync(...)` to `openAsync(...)`.

### Publishing
- Added `homepage` and `repository` URLs to `pubspec.yaml`
- Added `LICENSE` (MIT)

## 0.0.3

### Core
- **Bulk operations** — Added `insertAll(table, data)`, `updateAll(table, data, ids)`, and `upsert(table, data, conflictColumn)` on `PulseDb` and `Repository<T>`.
- **Async query offloading** — `PulseDb.compute<T>(fn)` runs a callback in a separate isolate, returning the result as a `Future`. Useful for offloading large read queries off the main isolate. Also exposed on `Repository<T>`. Not supported for `:memory:` databases.
- **Watch pagination** — `PulseDb.watchCursor(table, {limit, offset})` and `watchQueryCursor(sql, {params, limit, offset})` return paginated reactive streams. Also exposed as `Repository<T>.watchCursor({limit, offset})`.
- **Migration improvements** — `migrateTo(version, migrations)` for up/down migration to a specific version, `previewMigrations(migrations)` for dry-run listing of pending migrations, and `Migration.table()` now uses `CREATE TABLE IF NOT EXISTS` to avoid collision with schema tables.
- **Stress tests** — 8 tests covering 10k-row bulk insert + watch, 50 concurrent subscribers, 1000 rapid tight-loop inserts, sequential transaction chains, large batch rollback, and 5000-row transaction commit.
- **Concurrent access guard** — `PulseDb` creates a `{db}.lock` file on `open()` and deletes it on `close()`. Rejects double-opening the same file with a `PulseDbException`. Skips locking for `:memory:` databases.
- **dartdoc on all public APIs** — every public class, method, parameter, and return type across all 8 source files now has descriptive `///` documentation. The barrel export (`pulse_db.dart`) has a library-level doc comment.
- **Error recovery in mixin** — `PulseDbMixin.initDb()` now accepts an optional `onError` callback and exposes `initError` for UI-level error handling. Errors during `open()` no longer crash the widget.

### Testing
- **ObservableList tests** — 10 dedicated tests for `isLoading`, `isEmpty`, `.repo` accessor, and `ValueNotifier` listener behavior.

## 0.0.2

### Core
- **Typed Exceptions** — Introduced `PulseDbException` hierarchy (`PulseDbClosedException`, `PulseDbConstraintException`, `PulseDbSchemaException`, `PulseDbTransactionException`) replacing raw `StateError` and `SqliteException`.

## 0.0.1

### Core

- **PulseDb** — thin wrapper around `sqlite3` with typed CRUD (`insert`, `update`, `delete`, `query`, `transaction`)
- **Reactive streams** — `watch(table)` and `watchQuery(sql)` emit fresh results on every insert/update/delete via a debounced `TableNotifier`
- **Auto schema sync** — pass `tables:` to `open()`: tables are auto-created on first run, new columns are added via `ALTER TABLE ADD COLUMN` when `TableDef` changes. Schema state tracked in `_meta_schema` table
- **Migrations** — versioned `Migration` list with `Migration.table()` factory shorthand that generates `CREATE TABLE` SQL from a `TableDef`
- **Convenience factory** — `PulseDb.openAsync()` resolves path via `getApplicationDocumentsDirectory()` automatically

### Schema builder

- **TableDef** — declarative table schema with typed column builders
- **Col** — chainable modifiers: `primaryKey()`, `required()`, `autoIncrement()`, `defaultTo()`
- **Column type helpers** — `integer()`, `text()`, `real()`, `blob()`
- **`TableDef.createSql`** — generates `CREATE TABLE` SQL from the definition
- **`TableDef.pkName`** — returns the primary key column name (defaults to `'id'`)

### Repository

- **Repository<T>** — typed CRUD base class with `insert`, `get`, `update`, `delete`, `deleteWhere`, `watch`, `watchWhere`
- **MapRepository** — zero-boilerplate map-based repository, no model class required
- **`PulseDb.repository()` extension** — shorthand for `MapRepository(db, table)`

### Lifecycle mixin

- **PulseDbMixin** — database lifecycle management in `StatefulWidget`
- **`initDb()`** — async DB open with auto path resolution, `tables:` param for schema sync
- **`observe(Repository<R>)`** — returns `ObservableList<R>` with reactive data binding and automatic `setState`
- **`autoObserve(Repository<R> Function(PulseDb) factory)`** — defers repo creation until DB is ready
- **`use(PulseDb db)`** — attach an externally-owned database instance
- **Automatic cleanup** — cancels subscriptions and closes the database in `dispose()`

### ObservableList

- **`ObservableList<R>`** — `ValueNotifier<List<R>>` subclass with:
  - `.isLoading` — `true` until first data arrives
  - `.isEmpty` — `true` only when loaded and list is empty
  - `.repo` — access to the underlying `Repository<R>` for writes

### Example app

- **Home page** — gallery of examples with navigation
- **Todo** — typed model (`Repository<Todo>`) with priority, filtering, checkboxes
- **Notes** — typed model (`Repository<Note>`) with inline editing
- **Counters** — `MapRepository` via `autoObserve`, no model class

### Documentation

- **README.md** — setup guide, feature overview, code samples
- **Wiki** — 10-page wiki: Architecture Overview, PulseDb Core, Schema Definition, Repository Pattern, Migration System, Lifecycle Mixin, TableNotifier, Table Tracker, Example Todo App, Testing Guide
- **Architecture SVG diagrams** — TableNotifier and overview charts
- **CI badge** — GitHub Actions workflow

### Testing

- **80 core tests** — schema builder (23), repository CRUD + watch (16), database edge cases (20), bulk operations (11), ObservableList (10)
- **4 widget tests** — home page rendering, loading/empty states for all 3 examples
- **Edge cases covered** — row ID accuracy, nested transaction rejection, operations after close, empty watch emissions, multiple subscribers
