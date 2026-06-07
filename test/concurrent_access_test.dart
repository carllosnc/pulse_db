import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_db/pulse_db.dart';

void main() {
  group('concurrent access guard', () {
    late String dbPath;

    setUp(() {
      dbPath = '${Directory.systemTemp.path}/lock_test_${DateTime.now().millisecondsSinceEpoch}.db';
    });

    tearDown(() {
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
      final lock = File('$dbPath.lock');
      if (lock.existsSync()) lock.deleteSync();
    });

    test('rejects second open of same file', () {
      final db1 = PulseDb();
      db1.open(path: dbPath);
      db1.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)');

      final db2 = PulseDb();
      expect(
        () => db2.open(path: dbPath),
        throwsA(isA<PulseDbException>()),
      );

      db1.close();
    });

    test('allows open after first instance is closed', () {
      final db1 = PulseDb();
      db1.open(path: dbPath);
      db1.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)');
      db1.close();

      final db2 = PulseDb();
      db2.open(path: dbPath);
      db2.execute('INSERT INTO t (id) VALUES (1)');
      final row = db2.query('SELECT * FROM t').first;
      expect(row['id'], 1);
      db2.close();
    });

    test('skips lock for in-memory database', () {
      final db1 = PulseDb();
      db1.open(path: ':memory:');
      db1.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)');

      final db2 = PulseDb();
      db2.open(path: ':memory:');
      db2.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)');

      db1.close();
      db2.close();
    });

    test('lock file is cleaned up on close', () {
      final db = PulseDb();
      db.open(path: dbPath);
      db.close();

      expect(File('$dbPath.lock').existsSync(), false);
    });

    test('stale lock file blocks open', () {
      File('$dbPath.lock').writeAsStringSync('99999\n');

      final db = PulseDb();
      expect(
        () => db.open(path: dbPath),
        throwsA(isA<PulseDbException>()),
      );

      File('$dbPath.lock').deleteSync();
    });
  });
}
