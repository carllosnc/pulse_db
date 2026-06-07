# v1.0 Backlog

**Current version:** `1.0.0` | **Target:** `1.0.0` 🎉

---

## ~~1. Typed error handling~~ _(done in v0.0.2)_
**Priority:** Critical | **Area:** Core | **Effort:** Medium

Wrap raw `SqliteException` and `StateError` into a typed exception hierarchy.

---

## ~~2. Async query offloading~~ _(done)_
**Priority:** High | **Area:** Performance | **Effort:** Large

All `PulseDb` queries currently run synchronously on the main isolate. For large datasets this blocks the UI thread, especially during `watch()` emissions (every insert triggers a full `SELECT *`).

Provide an `Isolate`-based offloading mechanism:

```dart
// Read-only queries on a separate isolate
final result = await db.compute((db) => db.query('SELECT * FROM large_table'));
```

Or make the primary API async by default, with `querySync()` for known-hot paths.

**Files:** `lib/src/database.dart` (modify)

---

## ~~3. Watch pagination & streaming~~ _(done)_
**Priority:** High | **Area:** API | **Effort:** Medium

`watch()` currently does `SELECT * FROM table` on every change with no limit/offset. A single insert re-queries the entire table.

Add:
- `watchCursor(table, {int? limit, int? offset})` — paginated reactive stream
- Document the `watchQuery` pattern for arbitrary filtered/paginated queries
- Consider incremental diff: emit only the changed row instead of full table

**Files:** `lib/src/database.dart` (modify)

---

## ~~4. Bulk operations~~ _(done)_
**Priority:** Medium | **Area:** API | **Effort:** Small

Add to `PulseDb` and `Repository<T>`: `insertAll`, `updateAll`, `upsert`.

---

## ~~5. Migration improvements~~ _(done)_
**Priority:** Medium | **Area:** API | **Effort:** Medium

- **Down migrations** — optional `Migration.down` for rollback
- **`Migration.table()` collision handling** — currently generates `CREATE TABLE` but doesn't integrate with `_syncTables` when the table already exists
- **`migrateTo(version)`** — migrate up/down to a specific version
- **Dry-run** — `db.previewMigrations()` — list pending migrations without applying

**Files:** `lib/src/migration.dart`, `lib/src/database.dart` (modify)

---

## ~~6. dartdoc on all public APIs~~ _(done)_
**Priority:** High | **Area:** Documentation | **Effort:** Large

Every public class, method, parameter, and return type needs a dartdoc comment. Currently zero public APIs are documented. This blocks `pub publish` without warnings.

**Files:** `lib/src/*.dart` (all)

---

## ~~7. ObservableList tests~~ _(done)_
**Priority:** High | **Area:** Testing | **Effort:** Small

10 dedicated tests for `isLoading`, `isEmpty`, `.repo`, and `ValueNotifier` behavior.

---

## ~~8. Stress & large-dataset tests~~ _(done)_
**Priority:** Medium | **Area:** Testing | **Effort:** Medium

- **10k rows** — bulk insert, verify `watch()` emission time under threshold
- **Concurrent subscribers** — 50 listeners on same table, all receive updates
- **Rapid writes** — 1000 tight-loop inserts, no dropped emissions
- **Transaction stress** — nested chains, large batch rollback

**Files:** `test/stress_test.dart` (new)

---

## ~~9. Error recovery in mixin~~ _(done)_
**Priority:** Medium | **Area:** Lifecycle | **Effort:** Small

The mixin's `initDb()` and `use()` have no error handling — a failed DB open crashes the widget. Add:

- Optional `onError` callback to `initDb`
- `initError` state property for pages to check in `build()`

```dart
await initDb(databaseName: 'todos.db', tables: [todoTable]);
if (initError != null) return Text('Error: $initError');
```

**Files:** `lib/src/client.dart` (modify)

---

## ~~10. Concurrent access guard~~ _(done)_
**Priority:** Low | **Area:** Core | **Effort:** Small

SQLite doesn't support concurrent writes from multiple processes on the same file. Use an advisory lock file (`.db.lock`) to detect and reject double-opening cleanly.

**Files:** `lib/src/database.dart` (modify)

---

## ~~11. Split Flutter vs Dart core~~ _(done)_
**Priority:** Low | **Area:** Packaging | **Effort:** Medium

`PulseDb` currently imports `path_provider` (Flutter-only), making it unusable from pure Dart projects. Move `path_provider` out of the core — only `PulseDbMixin` and `PulseDb.openAsync()` should depend on it. `PulseDb.open()` should be pure Dart.

**Files:** `lib/src/database.dart`, `lib/src/client.dart` (modify), `pubspec.yaml` (restructure deps)

---

## ~~12. pub.dev release checklist~~ _(done)_
**Priority:** Medium | **Area:** Publishing | **Effort:** Small

- [x] Clean `dart analyze` (passing)
- [x] Add `homepage` URL to `pubspec.yaml`
- [x] Add `repository` URL to `pubspec.yaml`
- [x] Add `CHANGELOG.md`
- [x] Add `LICENSE` file (MIT)
- [x] Bump version to `1.0.0`
- [ ] ~~`dart doc` — no warnings~~ **Blocked:** dartdoc 9.0.4 crashes with `RangeError` in `_stripDocImports` when processing `@docImport` directives from Flutter SDK source. Known tool bug — does not affect code quality. Re-test on next Flutter stable.
- [x] `dart pub publish --dry-run` — passes (1 warning for dirty git, expected)

**Files:** `pubspec.yaml`, `CHANGELOG.md`, `LICENSE`

---

## Quick reference

| # | Item | Priority | Effort | Quick win? | Status |
|---|------|----------|--------|------------|--------|
| 1 | Typed error handling | Critical | Medium | | ✅ v0.0.2 |
| 2 | Async query offloading | High | Large | | ✅ v0.0.3 |
| 3 | Watch pagination / streaming | High | Medium | | ✅ v0.0.3 |
| 4 | Bulk operations | Medium | Small | ✓ | ✅ |
| 5 | Migration improvements | Medium | Medium | | ✅ v0.0.3 |
| 6 | dartdoc on all public APIs | High | Large | | ✅ v0.0.3 |
| 7 | ObservableList tests | High | Small | ✓ | ✅ |
| 8 | Stress & large-dataset tests | Medium | Medium | | ✅ v0.0.3 |
| 9 | Error recovery in mixin | Medium | Small | ✓ | ✅ v0.0.3 |
| 10 | Concurrent access guard | Low | Small | ✓ | ✅ v0.0.3 |
| 11 | Split Flutter vs Dart core | Low | Medium | | ✅ v1.0.0 |
| 12 | pub.dev release checklist | Medium | Small | ✓ | ✅ 1.0.0 |
