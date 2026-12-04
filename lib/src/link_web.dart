import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;
import 'urls.dart';
import 'web.dart' show allowedUrl;

String _hrefFor(Uri uri) {
  final path = uri.toString();
  if (uri.hasScheme) return path;
  final route = path.startsWith('/') ? path : '/$path';
  return ui_web.urlStrategy?.prepareExternalUrl(route) ?? route;
}

Future<void> openLink(
  Uri uri, {
  required LaunchMode mode,
  required String window,
}) async {
  await launchUrlString(_hrefFor(uri), mode: mode, webOnlyWindowName: window);
}

bool get _modifierPressed {
  final keys = HardwareKeyboard.instance;
  return keys.isControlPressed ||
      keys.isMetaPressed ||
      keys.isAltPressed ||
      keys.isShiftPressed;
}

Widget link(
  Uri uri,
  String target,
  AsyncCallback follow,
  Widget Function(AsyncCallback) buildChild,
) {
  final href = _hrefFor(uri);
  if (!allowedUrl(href)) return buildChild(follow);
  return _BrowserLink(href, target, follow, buildChild);
}

class _BrowserLink extends StatefulWidget {
  const _BrowserLink(this.href, this.target, this.follow, this.buildChild);
  final String href;
  final String target;
  final AsyncCallback follow;
  final Widget Function(AsyncCallback) buildChild;

  @override
  State<_BrowserLink> createState() => _BrowserLinkState();
}

class _BrowserLinkState extends State<_BrowserLink> {
  static int _nextId = 0;
  static final _links = <String, _BrowserLinkState>{};
  final _id = 'com.abandoft.base_kit.link.${_nextId++}';
  bool _pointerActive = false;
  bool _followedPointer = false;
  web.MouseEvent? _pendingClick;

  // Flutter renders a separate anchor for assistive technology. Its click
  // must go through the same builder as a click on the platform view.
  static final _onSemanticClick = ((web.MouseEvent event) {
    for (final item in event.composedPath().toDart) {
      if (!item.isA<web.HTMLAnchorElement>()) continue;
      final anchor = item as web.HTMLAnchorElement;
      final link = _links[anchor.getAttribute('flt-semantics-identifier')];
      if (link != null) {
        anchor.target = link.widget.target;
        anchor.rel = 'noopener noreferrer';
        link._onClick(event);
      }
      break;
    }
  }).toJS;

  void _onClick(web.MouseEvent event) {
    final modified =
        event.ctrlKey || event.metaKey || event.shiftKey || event.altKey;
    if (modified && _followedPointer) {
      _followedPointer = false;
      return; // The builder approved this pointer gesture. Let the browser open it.
    }
    event.preventDefault();
    if (modified) {
      // A semantic tap can reach the builder after the DOM click.
      _pendingClick = event;
      Timer.run(() {
        if (identical(_pendingClick, event)) _pendingClick = null;
      });
    }
  }

  Future<void> _follow() async {
    final click = _pendingClick;
    if (click != null) {
      _pendingClick = null;
      final newWindow = click.ctrlKey || click.metaKey || click.shiftKey;
      await launchUrlString(
        widget.href,
        webOnlyWindowName: newWindow ? '_blank' : widget.target,
      );
    } else if (_pointerActive && _modifierPressed) {
      _followedPointer = true;
    } else {
      await widget.follow();
    }
  }

  @override
  void initState() {
    super.initState();
    if (_links.isEmpty) {
      web.document.addEventListener('click', _onSemanticClick, true.toJS);
    }
    _links[_id] = this;
  }

  @override
  void dispose() {
    _links.remove(_id);
    if (_links.isEmpty) {
      web.document.removeEventListener('click', _onSemanticClick, true.toJS);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final href = widget.href;
    final target = widget.target;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Listener(
          onPointerDown: (_) {
            _pointerActive = true;
            _followedPointer = false;
            _pendingClick = null;
          },
          onPointerUp: (_) {
            _pointerActive = true;
            scheduleMicrotask(() => _pointerActive = false);
          },
          onPointerCancel: (_) => _pointerActive = false,
          child: MergeSemantics(
            child: Semantics(
              container: true,
              identifier: _id,
              link: true,
              linkUrl: Uri.parse(href),
              child: widget.buildChild(_follow),
            ),
          ),
        ),
        Positioned.fill(
          child: ExcludeFocus(
            child: ExcludeSemantics(
              child: HtmlElementView.fromTagName(
                key: ValueKey((href, target)),
                tagName: 'a',
                isVisible: false,
                hitTestBehavior: PlatformViewHitTestBehavior.transparent,
                onElementCreated: (element) {
                  final anchor = element as web.HTMLAnchorElement;
                  anchor.href = href;
                  anchor.target = target;
                  anchor.rel = 'noopener noreferrer';
                  anchor.tabIndex = -1;
                  anchor.style.cssText =
                      'display:block;width:100%;height:100%;cursor:pointer';
                  anchor.onclick = _onClick.toJS;
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
