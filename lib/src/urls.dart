import 'platform.dart';

enum LaunchMode {
  platformDefault,
  inAppWebView,
  inAppBrowserView,
  externalApplication,
  externalNonBrowserApplication,
}

class WebViewConfiguration {
  const WebViewConfiguration({
    this.enableJavaScript = true,
    this.enableDomStorage = true,
    this.headers = const {},
  });
  final bool enableJavaScript;
  final bool enableDomStorage;
  final Map<String, String> headers;
}

class BrowserConfiguration {
  const BrowserConfiguration({this.showTitle = false});
  final bool showTitle;
}

Future<bool> canLaunchUrl(Uri url) => canLaunchUrlString(url.toString());
Future<bool> canLaunchUrlString(String url) async =>
    await platformCall('canLaunch', {'url': url}) as bool;

Future<bool> launchUrl(
  Uri url, {
  LaunchMode mode = LaunchMode.platformDefault,
  WebViewConfiguration webViewConfiguration = const WebViewConfiguration(),
  BrowserConfiguration browserConfiguration = const BrowserConfiguration(),
  String? webOnlyWindowName,
}) => _launch(
  url,
  mode,
  webViewConfiguration,
  browserConfiguration,
  webOnlyWindowName,
);

Future<bool> launchUrlString(
  String urlString, {
  LaunchMode mode = LaunchMode.platformDefault,
  WebViewConfiguration webViewConfiguration = const WebViewConfiguration(),
  BrowserConfiguration browserConfiguration = const BrowserConfiguration(),
  String? webOnlyWindowName,
}) => _launch(
  urlString,
  mode,
  webViewConfiguration,
  browserConfiguration,
  webOnlyWindowName,
);

Future<bool> _launch(
  Object url,
  LaunchMode mode,
  WebViewConfiguration webViewConfiguration,
  BrowserConfiguration browserConfiguration,
  String? webOnlyWindowName,
) async {
  final text = url.toString();
  if ((mode == LaunchMode.inAppBrowserView ||
          mode == LaunchMode.inAppWebView) &&
      !RegExp(r'^https?:', caseSensitive: false).hasMatch(text)) {
    throw ArgumentError.value(
      url,
      url is Uri ? 'url' : 'urlString',
      'To use an in-app web view, you must provide an http(s) URL.',
    );
  }
  return await platformCall('launch', {
        'url': text,
        'mode': mode.name,
        'javaScript': webViewConfiguration.enableJavaScript,
        'domStorage': webViewConfiguration.enableDomStorage,
        'headers': webViewConfiguration.headers,
        'showTitle': browserConfiguration.showTitle,
        'target': webOnlyWindowName,
      })
      as bool;
}

Future<bool> supportsLaunchMode(LaunchMode mode) async =>
    await platformCall('supportsMode', {'mode': mode.name}) as bool;
Future<bool> supportsCloseForLaunchMode(LaunchMode mode) async =>
    await platformCall('supportsClose', {'mode': mode.name}) as bool;
Future<void> closeInAppWebView() async {
  await platformCall('closeWebView');
}
