/// Base exception for all PulseDb errors.
///
/// Wraps a [message] and an optional [cause] (typically a `SqliteException`
/// or the triggering error).
class PulseDbException implements Exception {
  final String message;
  final Object? cause;

  PulseDbException(this.message, [this.cause]);

  @override
  String toString() => 'PulseDbException: $message';
}

/// Thrown when attempting an operation on a closed database.
class PulseDbClosedException extends PulseDbException {
  PulseDbClosedException(super.message, [super.cause]);

  @override
  String toString() => 'PulseDbClosedException: $message';
}

/// Thrown when a `UNIQUE` or `PRIMARY KEY` constraint is violated.
class PulseDbConstraintException extends PulseDbException {
  PulseDbConstraintException(super.message, [super.cause]);

  @override
  String toString() => 'PulseDbConstraintException: $message';
}

/// Thrown when a query references a non-existent table or column.
class PulseDbSchemaException extends PulseDbException {
  PulseDbSchemaException(super.message, [super.cause]);

  @override
  String toString() => 'PulseDbSchemaException: $message';
}

/// Thrown on transaction errors (e.g. nested transactions, commit failures).
class PulseDbTransactionException extends PulseDbException {
  PulseDbTransactionException(super.message, [super.cause]);

  @override
  String toString() => 'PulseDbTransactionException: $message';
}
