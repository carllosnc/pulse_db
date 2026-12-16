/// Reactive SQLite database for Flutter — streams on every table change.
///
/// This library exports all public APIs: the core [PulseDb] class, schema
/// builder ([TableDef], [Col]), [Repository], migrations ([Migration]),
/// lifecycle mixin ([PulseDbMixin]), and typed exception hierarchy.
library;

export 'src/client.dart';
export 'src/database.dart';
export 'src/exceptions.dart';
export 'src/migration.dart';
export 'src/observable_list.dart';
export 'src/repository.dart';
export 'src/schema.dart';
