import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_db/pulse_db.dart';

final _migrations = [
  Migration(
    version: 1,
    up: 'CREATE TABLE users (id INTEGER PRIMARY KEY, email TEXT)',
    down: 'DROP TABLE IF EXISTS users',
  ),
  Migration(
    version: 2,
    up: 'ALTER TABLE users ADD COLUMN name TEXT',
    down: 'ALTER TABLE users DROP COLUMN name',
  ),
  Migration(
    version: 3,
    up: 'ALTER TABLE users ADD COLUMN age INTEGER',
    down: 'ALTER TABLE users DROP COLUMN age',
  ),
];

void main() {
  group('migrateTo', () {
    late PulseDb db;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/migrate_to_test_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('migrates forward to a specific version', () {
      db.migrateTo(2, _migrations);
      db.insert('users', {'email': 'a@b.com', 'name': 'Alice'});
      final row = db.query('SELECT * FROM users').first;
      expect(row['email'], 'a@b.com');
      expect(row['name'], 'Alice');
    });

    test('migrates forward partially (not all)', () {
      db.migrateTo(1, _migrations);
      db.insert('users', {'email': 'a@b.com'});
      final row = db.query('SELECT * FROM users').first;
      expect(row['email'], 'a@b.com');
      expect(row.containsKey('name'), false);
    });

    test('migrateTo with already-applied version is a no-op', () {
      db.migrateTo(2, _migrations);
      db.migrateTo(2, _migrations);
      db.insert('users', {'email': 'a@b.com', 'name': 'Alice'});
      final row = db.query('SELECT * FROM users').first;
      expect(row['email'], 'a@b.com');
    });

    test('rolls back with down migration', () {
      db.migrateTo(2, _migrations);
      expect(db.query('PRAGMA table_info("users")').length, 3);

      db.migrateTo(1, _migrations);
      final columns = db.query('PRAGMA table_info("users")');
      expect(columns.length, 2);
      expect(columns.every((c) => c['name'] != 'name'), true);
    });

    test('rolls back multiple versions', () {
      db.migrateTo(3, _migrations);
      expect(db.query('PRAGMA table_info("users")').length, 4);

      db.migrateTo(1, _migrations);
      final columns = db.query('PRAGMA table_info("users")');
      expect(columns.length, 2);
      expect(columns.any((c) => c['name'] == 'name'), false);
      expect(columns.any((c) => c['name'] == 'age'), false);
    });

    test('rolls back to 0 (no migrations)', () {
      db.migrateTo(3, _migrations);
      expect(db.query('PRAGMA table_info("users")').length, 4);

      db.migrateTo(0, _migrations);
      expect(db.query('PRAGMA table_info("users")').length, 0);
    });

    test('throws when rolling back without down script', () {
      final noDown = [
        Migration(version: 1, up: 'CREATE TABLE t (id INTEGER PRIMARY KEY)'),
        Migration(version: 2, up: 'ALTER TABLE t ADD COLUMN x TEXT'),
      ];
      db.migrateTo(2, noDown);
      expect(() => db.migrateTo(1, noDown), throwsA(isA<PulseDbException>()));
    });

    test('migrateTo throws PulseDbClosedException after close', () {
      db.close();
      expect(
        () => db.migrateTo(1, _migrations),
        throwsA(isA<PulseDbClosedException>()),
      );
    });
  });

  group('previewMigrations', () {
    late PulseDb db;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/preview_test_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('returns all migrations when none applied', () {
      final pending = db.previewMigrations(_migrations);
      expect(pending.length, 3);
      expect(pending.map((m) => m.version), [1, 2, 3]);
    });

    test('returns partial after some applied', () {
      db.migrateTo(2, _migrations);
      final pending = db.previewMigrations(_migrations);
      expect(pending.length, 1);
      expect(pending[0].version, 3);
    });

    test('returns none when all applied', () {
      db.migrateTo(3, _migrations);
      final pending = db.previewMigrations(_migrations);
      expect(pending, isEmpty);
    });
  });

  group('open with migrations', () {
    test('migrateTo rolls back migration applied via open()', () {
      final p =
          '${Directory.systemTemp.path}/migrate_open_${DateTime.now().millisecondsSinceEpoch}.db';
      final db1 = PulseDb();
      db1.open(
        path: p,
        migrations: [
          Migration(
            version: 1,
            up: 'CREATE TABLE t (id INTEGER PRIMARY KEY, val TEXT)',
          ),
        ],
      );
      db1.execute("INSERT INTO t (val) VALUES ('x')");
      db1.close();

      final db2 = PulseDb();
      db2.open(
        path: p,
        migrations: [
          Migration(
            version: 1,
            up: 'CREATE TABLE t (id INTEGER PRIMARY KEY, val TEXT)',
          ),
        ],
      );

      db2.migrateTo(0, [
        Migration(
          version: 1,
          up: 'CREATE TABLE t (id INTEGER PRIMARY KEY, val TEXT)',
          down: 'DROP TABLE IF EXISTS t',
        ),
      ]);
      expect(
        () => db2.query('SELECT * FROM t'),
        throwsA(isA<PulseDbException>()),
      );
      db2.close();
      File(p).deleteSync();
    });
  });

  group('Migration.table', () {
    test('uses IF NOT EXISTS to avoid collision with schema tables', () {
      final p =
          '${Directory.systemTemp.path}/migration_table_test_${DateTime.now().millisecondsSinceEpoch}.db';
      final table = TableDef('items', [
        integer('id').primaryKey(),
        text('name'),
      ]);
      final db = PulseDb();
      db.open(
        path: p,
        tables: [table],
        migrations: [Migration.table(1, table)],
      );
      db.insert('items', {'name': 'test'});
      expect(db.query('SELECT * FROM items').length, 1);
      db.close();
      File(p).deleteSync();
    });
  });
}
