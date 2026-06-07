import 'package:flutter/foundation.dart';

import '../pulse_db.dart';

/// A [ValueNotifier] that tracks loading state and provides access to the
/// underlying [Repository].
///
/// Used by [PulseDbMixin.observe] and [PulseDbMixin.autoObserve] to expose
/// reactive data with loading / empty state for the UI.
class ObservableList<R> extends ValueNotifier<List<R>> {
  final Repository<R>? Function() _repoAccessor;
  bool _loaded = false;

  ObservableList(this._repoAccessor) : super([]);

  /// `true` until the first data emission from the repository stream.
  bool get isLoading => !_loaded;

  /// `true` only when data has been received and the list is empty.
  bool get isEmpty => _loaded && value.isEmpty;

  /// The underlying [Repository] for performing writes.
  Repository<R>? get repo => _repoAccessor();

  @override
  set value(List<R> v) {
    _loaded = true;
    super.value = v;
  }
}
