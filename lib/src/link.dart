import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'link_native.dart' if (dart.library.js_interop) 'link_web.dart' as host;
import 'urls.dart';

enum LinkTarget {
  defaultTarget,
  self,
  blank;

  String get debugLabel => name;
}

typedef FollowLink = Future<void> Function();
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

/// If a native external launch returns false or throws a `PlatformException`,
/// [FollowLink] calls [FlutterError.reportError] and completes normally.
class Link extends StatelessWidget {
  const Link({
    super.key,
    required this.uri,
    required this.builder,
    this.target = LinkTarget.defaultTarget,
  });
  final Uri? uri;
  final LinkWidgetBuilder builder;
  final LinkTarget target;
  bool get isDisabled => uri == null;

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
