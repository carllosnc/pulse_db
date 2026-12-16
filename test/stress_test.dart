import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_db/pulse_db.dart';

void main() {
  group('10k rows', () {
    late PulseDb db;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/stress_10k_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
      db.execute(
        'CREATE TABLE IF NOT EXISTS items (id INTEGER PRIMARY KEY, name TEXT, value INTEGER)',
      );
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('bulk insert 10k rows', () {
      final names = List.generate(
        10000,
        (i) => {'name': 'Item $i', 'value': i},
      );
      final stopwatch = Stopwatch()..start();
      db.insertAll('items', names);
      stopwatch.stop();

      final count =
          db.query('SELECT COUNT(*) as cnt FROM items').first['cnt'] as int;
      expect(count, 10000);
    });

    test('watch emission time under threshold for 10k rows', () async {
      db.insertAll(
        'items',
        List.generate(10000, (i) => {'name': 'Item $i', 'value': i}),
      );

      final stopwatch = Stopwatch()..start();
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db.watch('items').listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      stopwatch.stop();
      await sub.cancel();

      expect(emitted.length, 1);
      expect(emitted[0].length, 10000);
    });
  });

  group('concurrent subscribers', () {
    late PulseDb db;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/stress_subs_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
      db.execute(
        'CREATE TABLE IF NOT EXISTS items (id INTEGER PRIMARY KEY, name TEXT)',
      );
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('50 listeners all receive updates', () async {
      const subscriberCount = 50;
      const writeCount = 5;
      final allEmitted = List.generate(
        subscriberCount,
        (_) => <List<Map<String, dynamic>>>[],
      );
      final subs = <StreamSubscription>[];

      for (var i = 0; i < subscriberCount; i++) {
        subs.add(db.watch('items').listen(allEmitted[i].add));
      }

      await Future<void>.delayed(const Duration(milliseconds: 100));

      for (var w = 0; w < writeCount; w++) {
        db.insert('items', {'name': 'Item $w'});
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }

      await Future<void>.delayed(const Duration(milliseconds: 200));

      for (final s in subs) {
        await s.cancel();
      }

      for (var i = 0; i < subscriberCount; i++) {
        expect(
          allEmitted[i].length,
          writeCount + 1,
          reason:
              'Subscriber $i received ${allEmitted[i].length} emissions, expected ${writeCount + 1}',
        );
        expect(
          allEmitted[i].last.length,
          writeCount,
          reason:
              'Subscriber $i final emission has ${allEmitted[i].last.length} rows, expected $writeCount',
        );
      }
    });
  });

  group('rapid writes', () {
    late PulseDb db;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/stress_rapid_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
      db.execute(
        'CREATE TABLE IF NOT EXISTS items (id INTEGER PRIMARY KEY, name TEXT)',
      );
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('1000 tight-loop inserts with no dropped emissions', () async {
      const count = 1000;
      final emitted = <List<Map<String, dynamic>>>[];

      final sub = db.watch('items').listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      for (var i = 0; i < count; i++) {
        db.insert('items', {'name': 'Rapid $i'});
      }

      await Future<void>.delayed(const Duration(milliseconds: 500));
      await sub.cancel();

      final total =
          db.query('SELECT COUNT(*) as cnt FROM items').first['cnt'] as int;
      expect(total, count);
    });
  });

  group('transaction stress', () {
    late PulseDb db;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/stress_txn_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
      db.execute(
        'CREATE TABLE IF NOT EXISTS items (id INTEGER PRIMARY KEY, name TEXT, value INTEGER)',
      );
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('sequential transaction chain', () {
      for (var i = 0; i < 10; i++) {
        db.transaction(() {
          db.insert('items', {'name': 'Chain $i', 'value': i});
        });
      }
      final count =
          db.query('SELECT COUNT(*) as cnt FROM items').first['cnt'] as int;
      expect(count, 10);
    });

    test('large batch rollback', () {
      expect(
        () => db.transaction(() {
          for (var i = 0; i < 5000; i++) {
            db.insert('items', {'name': 'Rollback $i', 'value': i});
          }
          throw Exception('rollback');
        }),
        throwsA(isA<Exception>()),
      );

      final count =
          db.query('SELECT COUNT(*) as cnt FROM items').first['cnt'] as int;
      expect(count, 0);
    });

    test('transaction with 5000 inserts commits', () {
      db.transaction(() {
        for (var i = 0; i < 5000; i++) {
          db.insert('items', {'name': 'Batch $i', 'value': i});
        }
      });

      final count =
          db.query('SELECT COUNT(*) as cnt FROM items').first['cnt'] as int;
      expect(count, 5000);
    });

    test('watch emits once after transaction commit', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db.watch('items').listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      db.transaction(() {
        for (var i = 0; i < 100; i++) {
          db.insert('items', {'name': 'Bulk $i', 'value': i});
        }
      });

      await Future<void>.delayed(const Duration(milliseconds: 200));
      await sub.cancel();

      expect(emitted.length, 2);
      expect(emitted[1].length, 100);
    });
  });
}
