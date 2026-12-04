import 'dart:convert';

// Method channels take tagged strings so each platform preserves the Dart type.
String encodePreference(Object value, {bool asDouble = false}) =>
    switch (value) {
      bool v => v ? 'b1' : 'b0',
      double v when asDouble || !v.isFinite || (v == 0 && v.isNegative) =>
        v == 0 && v.isNegative ? 'd-0.0' : 'd$v',
      int v => 'i$v',
      double v => 'd$v',
      String v => 's$v',
      List<String> v => 'l${jsonEncode(v)}',
      _ => throw ArgumentError.value(
        value,
        'value',
        'Unsupported preference type',
      ),
    };

Object decodePreference(String value) {
  final data = value.substring(1);
  return switch (value[0]) {
    's' => data,
    'b' when data == '1' || data == '0' => data == '1',
    'i' => int.parse(data),
    'd' => double.parse(data),
    'l' => List<String>.from(jsonDecode(data) as List),
    _ => throw const FormatException('Unknown preference encoding'),
  };
}

// JSON numbers have no representation for non-finite doubles.
const _doubleKey = 'com.abandoft.base_kit.double';

Object preferenceToJson(String wire) {
  final value = decodePreference(wire);
  return value is double && !value.isFinite
      ? {_doubleKey: value.toString()}
      : value;
}

String? preferenceFromJson(Object? value) {
  if (value is List) {
    return value.every((item) => item is String)
        ? encodePreference(value.cast<String>())
        : null;
  }
  if (value is Map && value.length == 1) {
    final number = value[_doubleKey];
    if (number == 'NaN' || number == 'Infinity' || number == '-Infinity') {
      return 'd$number';
    }
  }
  if (value is bool || value is num || value is String) {
    return encodePreference(value!);
  }
  return null;
}
