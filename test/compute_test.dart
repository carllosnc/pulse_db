import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_db/pulse_db.dart';

void main() {
  group('PulseDb.compute', () {
    late PulseDb db;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/compute_test_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
      db.execute(
        'CREATE TABLE IF NOT EXISTS test (id INTEGER PRIMARY KEY, name TEXT, value INTEGER)',
      );
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('compute runs query on separate isolate', () async {
      db.insert('test', {'name': 'Alice', 'value': 42});
      db.insert('test', {'name': 'Bob', 'value': 99});

      final result = await db.compute(
        (d) => d.query('SELECT * FROM test ORDER BY id'),
      );

      expect(result.length, 2);
      expect(result[0]['name'], 'Alice');
      expect(result[1]['name'], 'Bob');
      expect(result[0]['value'], 42);
    });

    test('compute returns a single value', () async {
      db.insert('test', {'name': 'Count', 'value': 7});

      final count = await db.compute<int>((d) {
        final rows = d.query('SELECT COUNT(*) as cnt FROM test');
        return rows.first['cnt'] as int;
      });

      expect(count, 1);
    });

    test('compute with where clause', () async {
      db.insert('test', {'name': 'A', 'value': 1});
      db.insert('test', {'name': 'B', 'value': 2});
      db.insert('test', {'name': 'C', 'value': 1});

      final result = await db.compute(
        (d) => d.query('SELECT * FROM test WHERE value = ?', [1]),
      );

      expect(result.length, 2);
      expect(result.every((r) => r['value'] == 1), true);
    });

    test('compute can perform writes', () async {
      await db.compute((d) {
        d.execute('INSERT INTO test (name, value) VALUES (?, ?)', [
          'Isolate',
          100,
        ]);
        return null;
      });

      final rows = db.query('SELECT * FROM test');
      expect(rows.length, 1);
      expect(rows[0]['name'], 'Isolate');
    });

    test('compute changes are visible to main instance', () async {
      db.insert('test', {'name': 'Before', 'value': 0});

      await db.compute((d) {
        d.execute('UPDATE test SET value = 99 WHERE name = ?', ['Before']);
        return null;
      });

      final row = db.query('SELECT * FROM test WHERE name = ?', [
        'Before',
      ]).first;
      expect(row['value'], 99);
    });

    test('compute throws for in-memory database', () async {
      final memDb = PulseDb();
      memDb.open(path: ':memory:');

      expect(
        () => memDb.compute((d) => d.query('SELECT 1')),
        throwsA(isA<PulseDbException>()),
      );

      memDb.close();
    });

    test('compute throws PulseDbClosedException after close', () async {
      db.close();

      expect(
        () => db.compute((d) => d.query('SELECT 1')),
        throwsA(isA<PulseDbClosedException>()),
      );
    });

    test('compute propagates exceptions from callback', () async {
      expect(
        () => db.compute<int>((d) => throw StateError('isolate error')),
        throwsA(isA<StateError>()),
      );
    });

    test('compute with async callback', () async {
      db.insert('test', {'name': 'Async', 'value': 1});

      final result = await db.compute((d) async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        return d.query('SELECT * FROM test WHERE name = ?', ['Async']);
      });

      expect(result.length, 1);
      expect(result[0]['name'], 'Async');
    });
  });

  group('Repository.compute', () {
    late PulseDb db;
    late Repository<Map<String, dynamic>> repo;
    late String dbPath;

    final itemsTable = TableDef('items', [
      integer('id').primaryKey().autoIncrement(),
      text('label').required(),
      real('price'),
    ]);

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/repo_compute_test_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath, tables: [itemsTable]);
      repo = MapRepository(db, itemsTable);
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('compute via repository', () async {
      repo.insert({'label': 'Item A', 'price': 10.0});
      repo.insert({'label': 'Item B', 'price': 20.0});

      final result = await repo.compute(
        (d) => d.query('SELECT * FROM items ORDER BY id'),
      );

      expect(result.length, 2);
      expect(result[0]['label'], 'Item A');
      expect(result[1]['price'], 20.0);
    });
  });
}
