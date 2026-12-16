import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_db/pulse_db.dart';

final _table = TableDef('items', [
  integer('id').primaryKey().autoIncrement(),
  text('name').required(),
]);

void main() {
  group('ObservableList', () {
    test('isLoading starts true', () {
      final list = ObservableList<Map<String, dynamic>>(() => null);
      expect(list.isLoading, isTrue);
    });

    test('isLoading flips to false on first value set', () {
      final list = ObservableList<Map<String, dynamic>>(() => null);
      list.value = [];
      expect(list.isLoading, isFalse);
    });

    test('isEmpty returns false while loading (even with empty list)', () {
      final list = ObservableList<Map<String, dynamic>>(() => null);
      expect(list.isEmpty, isFalse);
    });

    test('isEmpty returns true when loaded with empty list', () {
      final list = ObservableList<Map<String, dynamic>>(() => null);
      list.value = [];
      expect(list.isEmpty, isTrue);
    });

    test('isEmpty returns false when loaded with non-empty list', () {
      final list = ObservableList<Map<String, dynamic>>(() => null);
      list.value = [
        {'name': 'test'},
      ];
      expect(list.isEmpty, isFalse);
    });

    test('repo accessor returns null when no repository', () {
      final list = ObservableList<Map<String, dynamic>>(() => null);
      expect(list.repo, isNull);
    });

    test('repo accessor returns correct repository', () {
      final db = PulseDb();
      db.open(path: ':memory:', tables: [_table]);
      final repo = MapRepository(db, _table);
      final list = ObservableList<Map<String, dynamic>>(() => repo);
      expect(list.repo, same(repo));
      db.close();
    });

    test('extends ValueNotifier — listeners fire when value changes', () {
      final list = ObservableList<Map<String, dynamic>>(() => null);
      int callCount = 0;

      list.addListener(() {
        callCount++;
      });

      list.value = [
        {'name': 'a'},
      ];
      expect(callCount, 1);

      list.value = [
        {'name': 'a'},
        {'name': 'b'},
      ];
      expect(callCount, 2);
    });

    test('initial value is empty list', () {
      final list = ObservableList<Map<String, dynamic>>(() => null);
      expect(list.value, isEmpty);
    });

    test('setting value multiple times keeps loaded state', () {
      final list = ObservableList<Map<String, dynamic>>(() => null);
      list.value = [
        {'name': 'a'},
      ];
      expect(list.isLoading, isFalse);
      expect(list.isEmpty, isFalse);

      list.value = [];
      expect(list.isLoading, isFalse);
      expect(list.isEmpty, isTrue);
    });
  });
}
