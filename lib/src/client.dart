import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../pulse_db.dart';

/// Opens a database at the application documents directory.
///
/// Convenience function that resolves the path via `getApplicationDocumentsDirectory()`
/// when [path] is not provided. Equivalent to creating a [PulseDb] and calling [open].
///
/// [databaseName] is only used when [path] is `null`.
/// [migrations] are applied in order of their [Migration.version].
/// [tables] are auto-created and kept in sync with the schema definitions.
Future<PulseDb> openAsync({
  String? path,
  String databaseName = 'default.db',
  List<Migration> migrations = const [],
  List<TableDef> tables = const [],
}) async {
  final db = PulseDb();
  db.open(
    path:
        path ??
        '${(await getApplicationDocumentsDirectory()).path}/$databaseName',
    migrations: migrations,
    tables: tables,
  );
  return db;
}

/// Mixin that manages a [PulseDb] lifecycle inside a [StatefulWidget].
///
/// Provides [initDb] for async database opening, [observe] and [autoObserve]
/// for reactive data binding, and automatic cleanup in [dispose].
///
/// ```dart
/// class HomePage extends StatefulWidget { ... }
/// class _HomePageState extends State<HomePage> with PulseDbMixin {
///   @override
///   void initState() {
///     super.initState();
///     initDb(databaseName: 'app.db', tables: [myTable]);
///   }
/// }
/// ```
mixin PulseDbMixin<T extends StatefulWidget> on State<T> {
  PulseDb? _db;
  final _subs = <StreamSubscription>[];
  final _pending = <void Function(PulseDb)>[];
  bool _dbReady = false;
  bool _ownsDb = false;
  Object? _initError;

  /// The managed [PulseDb] instance (available after [dbReady]).
  PulseDb get db => _db!;

  /// Whether the database has been fully opened and is ready for queries.
  bool get dbReady => _dbReady;

  /// The error that occurred during [initDb], or `null` if successful.
  ///
  /// Check this in [Widget.build] to render an error state:
  ///
  /// ```dart
  /// await initDb(databaseName: 'todos.db', tables: [todoTable]);
  /// if (initError != null) return Text('Error: $initError');
  /// ```
  Object? get initError => _initError;

  /// Attaches an externally-owned [PulseDb] instance.
  ///
  /// The database will not be closed by the mixin on dispose.
  /// Clears any previous [initError].
  void use(PulseDb db) {
    _initError = null;
    _db = db;
    _dbReady = true;
    _flushPending();
    if (mounted) setState(() {});
  }

  /// Opens (or creates) the database asynchronously.
  ///
  /// [databaseName] is used only when [path] is `null` — the path is then
  /// resolved via `getApplicationDocumentsDirectory()`.
  /// [migrations] and [tables] are forwarded to [PulseDb.open].
  ///
  /// If opening fails, the error is captured in [initError] and passed to
  /// [onError] if provided. [dbReady] stays `false` so pending observations
  /// are not connected.
  Future<void> initDb({
    String? path,
    String databaseName = 'default.db',
    List<Migration>? migrations,
    List<TableDef>? tables,
    void Function(Object error, StackTrace? stack)? onError,
  }) async {
    _ownsDb = true;
    _initError = null;
    _db = PulseDb();
    try {
      _db!.open(
        path:
            path ??
            '${(await getApplicationDocumentsDirectory()).path}/$databaseName',
        migrations: migrations ?? [],
        tables: tables ?? [],
      );
    } catch (e, s) {
      _initError = e;
      _db = null;
      _ownsDb = false;
      onError?.call(e, s);
      if (mounted) setState(() {});
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _dbReady = true;
      _flushPending();
      if (mounted) setState(() {});
    });
  }

  /// Subscribes to [repo.watch] and returns an [ObservableList] that triggers
  /// `setState` on every change.
  ///
  /// If the database is not yet ready, subscription is deferred until [initDb]
  /// completes.
  ObservableList<R> observe<R>(Repository<R> repo) {
    final list = ObservableList<R>(() => repo);
    list.addListener(_onNotifyChanged);

    void connect(PulseDb db) {
      final sub = repo.watch().listen((items) => list.value = items);
      _subs.add(sub);
    }

    if (_dbReady) {
      connect(_db!);
    } else {
      _pending.add(connect);
    }
    return list;
  }

  /// Like [observe] but takes a factory function that receives the [PulseDb]
  /// instance, allowing the repository to be created lazily.
  ///
  /// Useful when the repository depends on the database being open first.
  ObservableList<R> autoObserve<R>(Repository<R> Function(PulseDb db) factory) {
    Repository<R>? capturedRepo;
    final list = ObservableList<R>(() => capturedRepo);
    list.addListener(_onNotifyChanged);

    void connect(PulseDb db) {
      capturedRepo = factory(db);
      final sub = capturedRepo!.watch().listen((items) => list.value = items);
      _subs.add(sub);
    }

    if (_dbReady) {
      connect(_db!);
    } else {
      _pending.add(connect);
    }
    return list;
  }

  void _flushPending() {
    for (final fn in _pending) {
      fn(_db!);
    }
    _pending.clear();
  }

  void _onNotifyChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    if (_ownsDb) _db?.close();
    super.dispose();
  }
}
