import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'link_native.dart' if (dart.library.js_interop) 'link_web.dart' as host;
import 'urls.dart';

/// Where a [Link] opens its destination.
enum LinkTarget {
  /// Keeps web links in the current tab and uses an external app for native URLs.
  defaultTarget,

  /// Uses the current browser tab or requests an in-app browser for native web links.
  self,

  /// Opens a new browser tab or window on the web and an external app for native URLs.
  blank;

  /// The name of this target for diagnostic output.
  String get debugLabel => name;
}

/// Follows a [Link] using its current destination and target.
typedef FollowLink = Future<void> Function();

/// Builds a link control. Bind its activation gesture to `followLink`,
/// which is `null` when the link is disabled.
typedef LinkWidgetBuilder =
    Widget Function(BuildContext context, FollowLink? followLink);

Future<void> _followRoute(Uri uri) {
  // History updates may go unacknowledged. Only wait for Flutter to handle the route.
  unawaited(SystemNavigator.routeInformationUpdated(uri: uri));
  const navigation = SystemChannels.navigation;
  final request = MethodCall('pushRouteInformation', {
    'location': uri.toString(),
  });
  final handled = Completer<void>();
  ServicesBinding.instance.channelBuffers.push(
    navigation.name,
    navigation.codec.encodeMethodCall(request),
    (_) => handled.complete(),
  );
  return handled.future;
}

/// A link to a Flutter route or a URL, rendered by [builder].
///
/// A relative URI navigates within Flutter unless [LinkTarget.blank] requests
/// a new browser tab. If a native external launch returns `false` or throws a
/// [PlatformException], [FollowLink] reports it with [FlutterError.reportError]
/// and completes normally.
class Link extends StatelessWidget {
  /// Creates a link to [uri]. Pass `null` to build a disabled control.
  const Link({
    super.key,
    required this.uri,
    required this.builder,
    this.target = LinkTarget.defaultTarget,
  });

  /// The route or external URL opened when the link is followed.
  final Uri? uri;

  /// Builds the control and receives the callback for following the link.
  final LinkWidgetBuilder builder;

  /// The browser window or native launch behavior requested for [uri].
  final LinkTarget target;

  /// Whether [builder] receives a null follow callback because [uri] is absent.
  bool get isDisabled => uri == null;

  /// Builds the control with link semantics when a destination is available.
  @override
  Widget build(BuildContext context) {
    final destination = uri;
    if (destination == null) return builder(context, null);
    final window = target == LinkTarget.blank ? '_blank' : '_self';
    Future<void> follow() async {
      if (!destination.hasScheme && !(kIsWeb && target == LinkTarget.blank)) {
        return _followRoute(destination);
      }
      final isWebPage =
          destination.isScheme('http') || destination.isScheme('https');
      final mode = target == LinkTarget.self && isWebPage
          ? LaunchMode.inAppBrowserView
          : LaunchMode.externalApplication;
      await host.openLink(destination, mode: mode, window: window);
    }

    return host.link(
      destination,
      window,
      follow,
      (open) => builder(context, open),
    );
  }
}
