import 'package:base_kit/base_kit.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

Future<String> _recordLaunch() async {
  final settings = PreferencesAsync();
  final count = (await settings.getInt('launchCount') ?? 0) + 1;
  await settings.setInt('launchCount', count);

  final lines = ['App launches: $count'];
  if (!kIsWeb) {
    final documents = await getApplicationDocumentsDirectory();
    lines.add('Documents: ${documents.path}');
  }
  return lines.join('\n');
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final details = _recordLaunch();
  runApp(
    WidgetsApp(
      color: const Color(0xFFFFFFFF),
      textStyle: const TextStyle(color: Color(0xFF202124), fontSize: 16),
      builder: (context, child) => ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FutureBuilder<String>(
                  future: details,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Text('Could not read app data: ${snapshot.error}');
                    }
                    return Text(snapshot.data ?? 'Reading app data…');
                  },
                ),
                const SizedBox(height: 16),
                Link(
                  uri: Uri.https('dart.dev', '/guides'),
                  target: LinkTarget.blank,
                  builder: (context, follow) => GestureDetector(
                    onTap: follow,
                    child: const Text(
                      'Open the Dart guides',
                      style: TextStyle(
                        color: Color(0xFF174EA6),
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
