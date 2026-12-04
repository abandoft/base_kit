import 'dart:convert';

import 'package:web/web.dart' as web;

import 'preference_value.dart';

String _storagePrefix(Map<String, Object?> args) {
  final name = args['storeName'] as String?;
  if (name != null) {
    return 'com.abandoft.base_kit[${Uri.encodeComponent(name)}].';
  }
  return args['keyPrefix'] == null ? 'com.abandoft.base_kit.' : '';
}

String _storageValue(String wire) {
  final value = preferenceToJson(wire);
  // Browsers otherwise serialize an integral double as an integer.
  if (wire.startsWith('d') && value is num) {
    final text = wire.substring(1);
    return text.contains(RegExp('[.eE]')) ? text : '$text.0';
  }
  return jsonEncode(value);
}

String? _readStorageValue(String text) {
  try {
    final value = jsonDecode(text);
    if (value is num && text.contains(RegExp('[.eE]'))) {
      return encodePreference(value.toDouble(), asDouble: true);
    }
    return preferenceFromJson(value);
  } on FormatException {
    return null;
  }
}

String browserTarget(String url, String agent, String? target) {
  if (target != null) return target;
  final safari =
      agent.contains('Safari/') &&
      !RegExp(
        r'Chrome/|Chromium/|CriOS/|FxiOS/|Edg[iA]?/|OPiOS/|Android',
      ).hasMatch(agent);
  final scheme = Uri.tryParse(url)?.scheme;
  return safari && const {'mailto', 'sms', 'tel'}.contains(scheme)
      ? '_top'
      : '';
}

bool allowedUrl(String url) {
  try {
    final scheme = web.URL(url, web.document.baseURI).protocol.toLowerCase();
    return !const {'javascript:', 'vbscript:'}.contains(scheme);
  } catch (_) {
    return false;
  }
}

Future<Object?> platformCall(
  String method, [
  Map<String, Object?> args = const {},
]) async {
  switch (method) {
    case 'canLaunch':
      final scheme = Uri.tryParse(args['url'] as String)?.scheme;
      return const {'http', 'https', 'mailto', 'tel', 'sms'}.contains(scheme);
    case 'launch':
      final url = args['url'] as String;
      if (!allowedUrl(url)) return false;
      web.window.open(
        url,
        browserTarget(
          url,
          web.window.navigator.userAgent,
          args['target'] as String?,
        ),
        'noopener,noreferrer',
      );
      return true;
    case 'supportsMode':
      return args['mode'] == 'platformDefault';
    case 'supportsClose':
      return false;
    case 'closeWebView':
      return null;
    case 'preferences.write':
      web.window.localStorage.setItem(
        '${_storagePrefix(args)}${args['key']}',
        _storageValue(args['value'] as String),
      );
      return null;
    case 'preferences.read':
    case 'preferences.clear':
      final storage = web.window.localStorage;
      final base = _storagePrefix(args);
      final scope = '$base${args['keyPrefix'] ?? ''}';
      final keys =
          args['keys'] as List<String>? ??
          [
            for (var i = 0; i < storage.length; i++)
              if (storage.key(i) case final String key
                  when key.startsWith(scope))
                key.substring(base.length),
          ];
      final values = <String, String>{};
      for (final key in keys) {
        final physical = '$base$key';
        final raw = storage.getItem(physical);
        if (raw == null) continue;
        final value = _readStorageValue(raw);
        if (value == null) continue;
        if (method == 'preferences.clear') {
          storage.removeItem(physical);
        } else {
          values[key] = value;
        }
      }
      return method == 'preferences.clear' ? null : values;
    default:
      throw UnsupportedError(method);
  }
}
