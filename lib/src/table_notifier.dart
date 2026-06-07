import 'dart:async';

/// Debounced broadcaster of table-change events.
///
/// Collects table names from write operations and emits them as a set after
/// a configurable debounce delay. Used internally by [PulseDb] to drive
/// reactive [watch] and [watchQuery] streams.
class TableNotifier {
  final StreamController<Set<String>> _controller =
      StreamController<Set<String>>.broadcast();
  final Set<String> _pending = {};
  Timer? _timer;
  final Duration _debounceDelay;

  TableNotifier({this._debounceDelay = const Duration(milliseconds: 50)});

  /// A broadcast stream that emits sets of changed table names.
  Stream<Set<String>> get changes => _controller.stream;

  /// Queues one or more table names for emission.
  void notify(Set<String> tables) {
    _pending.addAll(tables);
    _timer?.cancel();
    _timer = Timer(_debounceDelay, _flush);
  }

  /// Immediately flushes any queued table names without waiting for the
  /// debounce timer.
  void flush() {
    _timer?.cancel();
    _flush();
  }

  void _flush() {
    if (_pending.isNotEmpty) {
      _controller.add(Set.of(_pending));
      _pending.clear();
    }
  }

  /// Releases resources. No further emissions after calling this.
  void dispose() {
    _timer?.cancel();
    _controller.close();
  }
}
