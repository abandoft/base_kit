part of 'preferences.dart';

class _PreferencesInspector {
  static final _stores = <String, PreferencesAsync>{};

  static void track(PreferencesAsync store) {
    if (_stores.isEmpty) {
      developer.registerExtension('ext.base_kit.preferences', _handle);
    }
    _stores[jsonEncode(store.options._arguments)] = store;
  }

  static Future<developer.ServiceExtensionResponse> _handle(
    String method,
    Map<String, String> params,
  ) async {
    try {
      final Map<String, Object?> data;
      if (params['action'] == 'stores') {
        data = {
          'stores': [
            for (final entry in _stores.entries)
              {'id': entry.key, 'options': entry.value.options._arguments},
          ],
        };
      } else {
        final store = _stores[params['store']];
        if (store == null) throw const FormatException('Unknown store');
        switch (params['action']) {
          case 'read':
            data = {'values': await store._readWire(null)};
          case 'write':
            final wire = params['value']!;
            // Validate the type and payload before passing either to native code.
            decodePreference(wire);
            await store._writeWire(params['key']!, wire);
            data = {};
          case 'remove':
            await store.remove(params['key']!);
            data = {};
          default:
            throw const FormatException('Unknown action');
        }
      }
      return developer.ServiceExtensionResponse.result(jsonEncode(data));
    } catch (error) {
      return developer.ServiceExtensionResponse.error(
        developer.ServiceExtensionResponse.extensionError,
        error.toString(),
      );
    }
  }
}
