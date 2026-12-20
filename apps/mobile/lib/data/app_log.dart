/// Keys whose values must never reach a log or the audit trail.
const secretKeys = {'pin', 'pin_hash', 'salt', 'password', 'secret', 'db_key'};

/// Keys that hold personal or financial data.
const _personalKeys = {
  'username',
  'name',
  'amount',
  'amount_centavos',
  'balance',
  'opening_balance_centavos',
  'payee',
  'note',
  'tags',
};

/// Copy of [map] with secrets masked, at any depth.
Map<String, Object?> redact(Map<String, Object?> map) => {
  for (final MapEntry(:key, :value) in map.entries)
    key: secretKeys.contains(key)
        ? '***'
        : value is Map<String, Object?>
        ? redact(value)
        : value,
};

/// The app's only logger. It refuses personal and financial fields, so they
/// cannot reach system logs by accident.
class AppLog {
  const AppLog(this.sink);

  final void Function(String line) sink;

  void event(String name, [Map<String, Object?> fields = const {}]) {
    for (final key in fields.keys) {
      if (_personalKeys.contains(key) || secretKeys.contains(key)) {
        throw ArgumentError.value(key, 'fields', 'may not be logged');
      }
    }
    sink(fields.isEmpty ? name : '$name $fields');
  }
}
