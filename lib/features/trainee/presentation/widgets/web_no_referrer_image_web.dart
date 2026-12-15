import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

/// Web implementation backed by an HTML `<img>` element with
/// `referrerPolicy="no-referrer"` and no `crossOrigin` attribute.
///
/// This bypasses browser CORS redirect blocks (such as `drive.google.com`
/// `302` redirects lacking `Access-Control-Allow-Origin`) and prevents
/// `lh3.googleusercontent.com` from returning HTTP 429 when a third-party
/// `Referer` header is sent. Multi-frame animated GIFs also animate natively.
const bool kSupportsWebNoReferrerImage = true;

@JS('document')
external _JsDocument get _document;

extension type _JsDocument._(JSObject _) implements JSObject {
  external _JsHtmlImageElement createElement(String tagName);
}

extension type _JsHtmlImageElement._(JSObject _) implements JSObject {
  external set src(String value);
  external String get src;
  external set alt(String value);
  external set referrerPolicy(String value);
  external set decoding(String value);
  external set draggable(bool value);
  external _JsCssStyleDeclaration get style;
  external set onload(JSFunction? handler);
  external set onerror(JSFunction? handler);
}

extension type _JsCssStyleDeclaration._(JSObject _) implements JSObject {
  external set width(String value);
  external set height(String value);
  external set objectFit(String value);
  external set display(String value);
  external set pointerEvents(String value);
}

int _nextWebImageViewId = 0;

Widget buildWebNoReferrerImage({
  Key? key,
  required String url,
  required BoxFit fit,
  required String semanticLabel,
  required Widget loadingPlaceholder,
  required VoidCallback onLoaded,
  required void Function(Object error) onError,
}) {
  return _WebNoReferrerImage(
    key: key,
    url: url,
    fit: fit,
    semanticLabel: semanticLabel,
    loadingPlaceholder: loadingPlaceholder,
    onLoaded: onLoaded,
    onError: onError,
  );
}

class _WebNoReferrerImage extends StatefulWidget {
  const _WebNoReferrerImage({
    super.key,
    required this.url,
    required this.fit,
    required this.semanticLabel,
    required this.loadingPlaceholder,
    required this.onLoaded,
    required this.onError,
  });

  final String url;
  final BoxFit fit;
  final String semanticLabel;
  final Widget loadingPlaceholder;
  final VoidCallback onLoaded;
  final void Function(Object error) onError;

  @override
  State<_WebNoReferrerImage> createState() => _WebNoReferrerImageState();
}

class _WebNoReferrerImageState extends State<_WebNoReferrerImage> {
  late final String _viewType;
  _JsHtmlImageElement? _imgElement;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'gg-no-referrer-img-${++_nextWebImageViewId}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final img = _document.createElement('img');
      img.referrerPolicy = 'no-referrer';
      img.decoding = 'async';
      img.alt = widget.semanticLabel;
      img.draggable = false;
      img.style
        ..width = '100%'
        ..height = '100%'
        ..objectFit = _cssObjectFit(widget.fit)
        ..display = 'block'
        ..pointerEvents = 'none';

      img.onload = ((JSAny? _) {
        if (!mounted) return;
        if (!_isLoaded) {
          setState(() => _isLoaded = true);
        }
        widget.onLoaded();
      }).toJS;

      img.onerror = ((JSAny? _) {
        if (!mounted) return;
        widget.onError(
          StateError('Web HTML <img> failed to load: ${widget.url}'),
        );
      }).toJS;

      // Set src strictly after referrerPolicy and event handlers are wired.
      img.src = widget.url;
      _imgElement = img;
      return img;
    });
  }

  @override
  void didUpdateWidget(covariant _WebNoReferrerImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final img = _imgElement;
    if (img == null) return;
    if (oldWidget.fit != widget.fit) {
      img.style.objectFit = _cssObjectFit(widget.fit);
    }
    if (oldWidget.semanticLabel != widget.semanticLabel) {
      img.alt = widget.semanticLabel;
    }
    if (oldWidget.url != widget.url) {
      _isLoaded = false;
      img.referrerPolicy = 'no-referrer';
      img.src = widget.url;
    }
  }

  @override
  void dispose() {
    final img = _imgElement;
    if (img != null) {
      img.onload = null;
      img.onerror = null;
    }
    super.dispose();
  }

  static String _cssObjectFit(BoxFit fit) {
    return switch (fit) {
      BoxFit.cover => 'cover',
      BoxFit.fill => 'fill',
      BoxFit.scaleDown => 'scale-down',
      BoxFit.none => 'none',
      _ => 'contain',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        HtmlElementView(viewType: _viewType),
        if (!_isLoaded) Positioned.fill(child: widget.loadingPlaceholder),
      ],
    );
  }
}
