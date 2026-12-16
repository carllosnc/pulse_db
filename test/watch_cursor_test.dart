import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_db/pulse_db.dart';

void main() {
  group('PulseDb.watchCursor', () {
    late PulseDb db;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/watch_cursor_test_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
      db.execute(
        'CREATE TABLE IF NOT EXISTS test (id INTEGER PRIMARY KEY, name TEXT)',
      );
      for (var i = 1; i <= 10; i++) {
        db.insert('test', {'name': 'Item $i'});
      }
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('emits first page with limit', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db.watchCursor('test', limit: 3).listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(emitted.length, 1);
      expect(emitted[0].length, 3);
      expect(emitted[0][0]['name'], 'Item 1');
      expect(emitted[0][2]['name'], 'Item 3');
    });

    test('emits second page with limit and offset', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db
          .watchCursor('test', limit: 3, offset: 3)
          .listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(emitted.length, 1);
      expect(emitted[0].length, 3);
      expect(emitted[0][0]['name'], 'Item 4');
      expect(emitted[0][2]['name'], 'Item 6');
    });

    test('emits remaining rows when offset is near end', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db
          .watchCursor('test', limit: 5, offset: 8)
          .listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(emitted[0].length, 2);
      expect(emitted[0][0]['name'], 'Item 9');
      expect(emitted[0][1]['name'], 'Item 10');
    });

    test('emits empty list when offset past end', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db
          .watchCursor('test', limit: 5, offset: 99)
          .listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(emitted[0], isEmpty);
    });

    test('re-emits on insert with same pagination', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db.watchCursor('test', limit: 3).listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      db.insert('test', {'name': 'Item 11'});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(emitted.length, 2);
      expect(emitted[0].length, 3);
      expect(emitted[1].length, 3);
      expect(emitted[1][0]['name'], 'Item 1');
    });

    test('re-emits on update with same pagination', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db.watchCursor('test', limit: 3).listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      db.update('test', {'name': 'Changed'}, 'id = ?', [1]);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(emitted.length, 2);
      expect(emitted[1][0]['name'], 'Changed');
    });

    test('re-emits on delete with same pagination', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db.watchCursor('test', limit: 3).listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      db.delete('test', 'id = ?', [1]);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(emitted.length, 2);
      expect(emitted[1].length, 3);
      expect(emitted[1][0]['name'], 'Item 2');
    });

    test('watchCursor with only offset and no limit', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db.watchCursor('test', offset: 7).listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(emitted[0].length, 3);
      expect(emitted[0][0]['name'], 'Item 8');
    });
  });

  group('PulseDb.watchQueryCursor', () {
    late PulseDb db;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/watch_qcursor_test_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
      db.execute(
        'CREATE TABLE IF NOT EXISTS test (id INTEGER PRIMARY KEY, name TEXT)',
      );
      for (var i = 1; i <= 10; i++) {
        db.insert('test', {'name': 'Item $i'});
      }
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('paginates arbitrary query', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db
          .watchQueryCursor(
            'SELECT * FROM test WHERE id > ?',
            params: [3],
            limit: 3,
          )
          .listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(emitted[0].length, 3);
      expect(emitted[0][0]['name'], 'Item 4');
      expect(emitted[0][2]['name'], 'Item 6');
    });

    test('re-emits on change', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db
          .watchQueryCursor(
            'SELECT * FROM test ORDER BY id',
            params: [],
            limit: 2,
          )
          .listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      db.insert('test', {'name': 'New'});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(emitted.length, 2);
      expect(emitted[0].length, 2);
      expect(emitted[1].length, 2);
    });
  });

  group('Repository.watchCursor', () {
    late PulseDb db;
    late MapRepository repo;
    late String dbPath;

    setUp(() {
      dbPath =
          '${Directory.systemTemp.path}/repo_wcursor_test_${DateTime.now().millisecondsSinceEpoch}.db';
      db = PulseDb();
      db.open(path: dbPath);
      db.execute(
        'CREATE TABLE IF NOT EXISTS items (id INTEGER PRIMARY KEY, label TEXT)',
      );
      for (var i = 1; i <= 5; i++) {
        db.insert('items', {'label': 'Label $i'});
      }
      repo = MapRepository(
        db,
        TableDef('items', [
          integer('id').primaryKey().autoIncrement(),
          text('label'),
        ]),
      );
    });

    tearDown(() {
      if (db.isOpen) db.close();
      final f = File(dbPath);
      if (f.existsSync()) f.deleteSync();
    });

    test('emits paginated results', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = repo.watchCursor(limit: 2).listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(emitted[0].length, 2);
      expect(emitted[0][0]['label'], 'Label 1');
      expect(emitted[0][1]['label'], 'Label 2');
    });

    test('emits second page', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = repo.watchCursor(limit: 2, offset: 2).listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(emitted[0].length, 2);
      expect(emitted[0][0]['label'], 'Label 3');
      expect(emitted[0][1]['label'], 'Label 4');
    });

    test('re-emits on insert', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = repo.watchCursor(limit: 2).listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      repo.insert({'label': 'New'});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(emitted.length, 2);
      expect(emitted[1].length, 2);
    });
  });
}
