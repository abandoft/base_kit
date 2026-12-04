import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show Semantics, Widget;

import 'urls.dart';

Future<void> openLink(
  Uri uri, {
  required LaunchMode mode,
  required String window,
}) async {
  PlatformException? platformError;
  StackTrace? stack;
  try {
    if (await launchUrl(uri, mode: mode, webOnlyWindowName: window)) return;
  } on PlatformException catch (error, trace) {
    platformError = error;
    stack = trace;
  }
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: 'Could not launch link $uri',
      stack: stack ?? StackTrace.current,
      library: 'base_kit',
      context: ErrorDescription('while opening a link'),
      informationCollector: platformError == null
          ? null
          : () => [
              DiagnosticsProperty<PlatformException>(
                'Platform error',
                platformError,
              ),
            ],
    ),
  );
}

Widget link(
  Uri uri,
  String target,
  AsyncCallback follow,
  Widget Function(AsyncCallback) buildChild,
) => Semantics(link: true, linkUrl: uri, child: buildChild(follow));
