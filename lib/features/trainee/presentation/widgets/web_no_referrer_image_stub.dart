import 'package:flutter/widgets.dart';

/// Non-web stub: native platforms use Flutter's `Image` widget directly.
const bool kSupportsWebNoReferrerImage = false;

Widget buildWebNoReferrerImage({
  Key? key,
  required String url,
  required BoxFit fit,
  required String semanticLabel,
  required Widget loadingPlaceholder,
  required VoidCallback onLoaded,
  required void Function(Object error) onError,
}) {
  throw UnsupportedError('buildWebNoReferrerImage is only supported on Web.');
}
