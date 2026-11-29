/// The API sends timestamps in UTC without a zone suffix. Adding the suffix lets
/// `DateTime.parse(value).toLocal()` show them in the user's time zone.
String asUtcTimestamp(String value) {
  if (value.isEmpty || RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(value)) {
    return value;
  }
  return '${value}Z';
}
