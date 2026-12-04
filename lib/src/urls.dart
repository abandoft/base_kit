import 'platform.dart';

/// Where [launchUrl] should open a link.
enum LaunchMode {
  /// Lets the platform choose how to handle the URL.
  platformDefault,

  /// Opens an HTTP or HTTPS page inside the app with [WebViewConfiguration].
  inAppWebView,

  /// Requests an in-app browser such as Android Custom Tabs or iOS Safari.
  inAppBrowserView,

  /// Opens the URL with its associated external application.
  externalApplication,

  /// Requests an external handler other than a web browser, where supported.
  externalNonBrowserApplication,
}

/// Options for loading a page in an in-app web view.
class WebViewConfiguration {
  /// Enables JavaScript and DOM storage by default and sends no extra headers.
  const WebViewConfiguration({
    this.enableJavaScript = true,
    this.enableDomStorage = true,
    this.headers = const {},
  });

  /// Whether scripts may run in the web view.
  final bool enableJavaScript;

  /// Whether the web view may use DOM storage such as `localStorage`.
  final bool enableDomStorage;

  /// Additional HTTP headers for the initial page request.
  final Map<String, String> headers;
}

/// Appearance options for an in-app browser.
class BrowserConfiguration {
  /// Creates a configuration with [showTitle] off by default.
  const BrowserConfiguration({this.showTitle = false});

  /// Whether to request the page title in the browser toolbar, where supported.
  final bool showTitle;
}

/// Whether the platform reports a handler for [url].
///
/// On mobile, results depend on which schemes the host app can query. On the
/// web, the check recognizes HTTP, HTTPS, mail, telephone, and SMS schemes.
Future<bool> canLaunchUrl(Uri url) => canLaunchUrlString(url.toString());

/// Checks for a handler like [canLaunchUrl], passing [url] as supplied.
Future<bool> canLaunchUrlString(String url) async =>
    await platformCall('canLaunch', {'url': url}) as bool;

/// Opens [url] using [mode]. Returns whether the platform accepted the request.
///
/// Both in-app modes require HTTP or HTTPS and throw [ArgumentError] for
/// other schemes. A native launch failure can also throw a platform exception.
/// On the web, [webOnlyWindowName] selects a target such as `_self` or
/// `_blank`. Call from a user gesture so the browser can open a window.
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

/// Opens [urlString] with the same modes and options as [launchUrl].
///
/// Use this form to pass the original URL text to the platform without
/// normalizing it through [Uri].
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

/// Whether the platform provides [mode] directly. A launch can use a fallback
/// when the requested mode is unavailable.
Future<bool> supportsLaunchMode(LaunchMode mode) async =>
    await platformCall('supportsMode', {'mode': mode.name}) as bool;

/// Whether [closeInAppWebView] can dismiss a view opened with [mode].
Future<bool> supportsCloseForLaunchMode(LaunchMode mode) async =>
    await platformCall('supportsClose', {'mode': mode.name}) as bool;

/// Dismisses the active in-app view on platforms that support closing it.
/// Check [supportsCloseForLaunchMode] for the mode used to open it.
Future<void> closeInAppWebView() async {
  await platformCall('closeWebView');
}
