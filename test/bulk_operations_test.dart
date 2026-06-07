import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_db/pulse_db.dart';

final _table = TableDef('bulk_test', [
  integer('id').primaryKey().autoIncrement(),
  text('name').required(),
  integer('count'),
]);

void main() {
  late PulseDb db;

  setUp(() {
    db = PulseDb();
    db.open(path: ':memory:', tables: [_table]);
  });

  tearDown(() {
    if (db.isOpen) db.close();
  });

  group('insertAll', () {
    test('inserts multiple rows', () {
      final count = db.insertAll('bulk_test', [
        {'name': 'Alice', 'count': 1},
        {'name': 'Bob', 'count': 2},
        {'name': 'Charlie', 'count': 3},
      ]);
      expect(count, 3);
      final rows = db.query('SELECT * FROM bulk_test ORDER BY id');
      expect(rows.length, 3);
      expect(rows[0]['name'], 'Alice');
      expect(rows[2]['name'], 'Charlie');
    });

    test('returns 0 for empty list', () {
      final count = db.insertAll('bulk_test', []);
      expect(count, 0);
    });

    test('is atomic — all or nothing on failure', () {
      expect(
        () => db.insertAll('bulk_test', [
          {'name': 'Alice', 'count': 1},
          {'name': 'Bob', 'count': 2},
          {'name': null, 'count': 3},
        ]),
        throwsA(isA<PulseDbException>()),
      );
      final rows = db.query('SELECT * FROM bulk_test');
      expect(rows, isEmpty);
    });

    test('watch emits once after bulk insert', () async {
      final emitted = <List<Map<String, dynamic>>>[];
      final sub = db.watch('bulk_test').listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      db.insertAll('bulk_test', [
        {'name': 'A', 'count': 1},
        {'name': 'B', 'count': 2},
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      await sub.cancel();
      expect(emitted.length, 2);
      expect(emitted[1].length, 2);
    });
  });

  group('updateAll', () {
    test('updates multiple rows by id', () {
      db.insertAll('bulk_test', [
        {'name': 'A', 'count': 0},
        {'name': 'B', 'count': 0},
        {'name': 'C', 'count': 0},
      ]);
      final count = db.updateAll('bulk_test', {'count': 99}, [1, 3]);
      expect(count, 2);
      final rows = db.query('SELECT * FROM bulk_test ORDER BY id');
      expect(rows[0]['count'], 99);
      expect(rows[1]['count'], 0);
      expect(rows[2]['count'], 99);
    });

    test('returns 0 for empty ids', () {
      final count = db.updateAll('bulk_test', {'count': 1}, []);
      expect(count, 0);
    });
  });

  group('upsert', () {
    test('inserts new row when conflict column does not match', () {
      db.upsert('bulk_test', {'id': 1, 'name': 'Alice', 'count': 10}, 'id');
      final rows = db.query('SELECT * FROM bulk_test');
      expect(rows.length, 1);
      expect(rows[0]['name'], 'Alice');
    });

    test('updates existing row on conflict', () {
      db.insert('bulk_test', {'name': 'Bob', 'count': 5});
      final rows = db.query('SELECT * FROM bulk_test');
      final id = rows.first['id'] as int;

      db.upsert('bulk_test', {'id': id, 'name': 'Bob', 'count': 99}, 'id');
      final updated = db.query('SELECT * FROM bulk_test');
      expect(updated.length, 1);
      expect(updated[0]['count'], 99);
    });
  });

  group('on Repository', () {
    late MapRepository repo;

    setUp(() {
      repo = MapRepository(db, _table);
    });

    test('insertAll on repo inserts multiple rows', () {
      final count = repo.insertAll([
        {'name': 'X', 'count': 1},
        {'name': 'Y', 'count': 2},
      ]);
      expect(count, 2);
      expect(db.query('SELECT * FROM bulk_test').length, 2);
    });

    test('updateAll on repo updates by ids', () {
      repo.insertAll([
        {'name': 'A', 'count': 1},
        {'name': 'B', 'count': 2},
      ]);
      repo.updateAll({'count': 100}, [1, 2]);
      final rows = db.query('SELECT * FROM bulk_test ORDER BY id');
      expect(rows[0]['count'], 100);
      expect(rows[1]['count'], 100);
    });

    test('upsert on repo inserts new row', () {
      repo.upsert({'id': 1, 'name': 'New', 'count': 7}, 'id');
      expect(db.query('SELECT * FROM bulk_test').length, 1);
    });
  });
}
