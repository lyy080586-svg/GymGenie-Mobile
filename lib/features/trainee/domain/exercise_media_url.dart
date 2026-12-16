/// Strict URL parsing and validation for trainee exercise images and videos.
///
/// Security rules:
/// - Only `https://` URLs with a non-empty host, no credentials (`userInfo`),
///   and no whitespace/control characters are accepted.
/// - In-app playback is allowed ONLY for validated YouTube URLs whose video ID
///   matches `^[A-Za-z0-9_-]{11}$` on an explicit YouTube host allowlist.
/// - All other valid `https://` video URLs are classified as external links to
///   be launched outside the app (never in an in-app WebView).
library;

final RegExp _controlOrWhitespace = RegExp(r'[\s\x00-\x1F\x7F]');
final RegExp _driveIdPattern = RegExp(r'^[A-Za-z0-9_-]{10,128}$');
final RegExp _bareDriveIdPattern = RegExp(r'^[A-Za-z0-9_-]{25,60}$');
final RegExp _youtubeIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

const Set<String> _googleDriveHosts = {
  'drive.google.com',
  'docs.google.com',
  'drive.usercontent.google.com',
};

const Set<String> _googleUserContentHosts = {
  'lh1.googleusercontent.com',
  'lh2.googleusercontent.com',
  'lh3.googleusercontent.com',
  'lh4.googleusercontent.com',
  'lh5.googleusercontent.com',
  'lh6.googleusercontent.com',
};

const Set<String> _youtubeHosts = {
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'youtube-nocookie.com',
  'www.youtube-nocookie.com',
};

const Set<String> _youtubeShortHosts = {
  'youtu.be',
  'www.youtu.be',
};

/// Returns a validated HTTPS [Uri], or `null` if [raw] is empty, malformed,
/// non-HTTPS, contains credentials, or contains control/whitespace characters.
Uri? parseSafeHttpsUri(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty || _controlOrWhitespace.hasMatch(trimmed)) return null;

  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  if (uri.scheme.toLowerCase() != 'https') return null;
  if (!uri.hasAuthority || uri.host.isEmpty) return null;
  if (uri.userInfo.isNotEmpty) return null;
  if (!uri.host.contains('.')) return null;

  return uri;
}

/// Extracts a Google Drive file ID from allowlisted Google Drive or
/// `lh*.googleusercontent.com/d/<id>` HTTPS URLs (or bare 25–60 char Drive IDs),
/// mirroring GymGenie-Web's `googleDriveImage.ts` behavior while enforcing
/// HTTPS-only safety for all URLs.
String? extractGoogleDriveFileId(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty || _controlOrWhitespace.hasMatch(trimmed)) return null;

  // Bare Google Drive file IDs (no scheme, slash, or dot).
  if (!trimmed.contains(':') &&
      !trimmed.contains('/') &&
      !trimmed.contains('.') &&
      _bareDriveIdPattern.hasMatch(trimmed)) {
    return trimmed;
  }

  final uri = parseSafeHttpsUri(trimmed);
  if (uri == null) return null;

  final host = uri.host.toLowerCase();
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();

  if (_googleUserContentHosts.contains(host)) {
    // Formats: /d/<id>[=w800...] or /u/0/d/<id>[=w800...]
    for (var i = 0; i < segments.length - 1; i++) {
      if (segments[i] == 'd') {
        final candidate = segments[i + 1].split('=').first;
        if (_driveIdPattern.hasMatch(candidate)) return candidate;
      }
    }
    return null;
  }

  if (_googleDriveHosts.contains(host)) {
    // Format: /file/d/<id>/... or /d/<id>/...
    for (var i = 0; i < segments.length - 1; i++) {
      if (segments[i] == 'd') {
        final candidate = segments[i + 1];
        if (_driveIdPattern.hasMatch(candidate)) return candidate;
      }
    }
    // Format: /open?id=<id>, /uc?id=<id>, /thumbnail?id=<id>, /download?id=<id>
    final queryId = uri.queryParameters['id']?.trim();
    if (queryId != null && _driveIdPattern.hasMatch(queryId)) {
      return queryId;
    }
  }

  return null;
}

/// Resolved HTTPS image URLs for list thumbnails and full exercise details.
class ExerciseImageUrls {
  const ExerciseImageUrls({
    required this.detailPrimaryUrl,
    required this.thumbnailUrl,
    required this.isGoogleDrive,
    this.detailFallbackUrl,
    this.thumbnailFallbackUrl,
  });

  /// Primary URL for the detail view (`lh3.googleusercontent.com/d/<id>` for
  /// Drive links so animated GIFs play smoothly).
  final String detailPrimaryUrl;

  /// Secondary fallback URL for Drive images (`drive.google.com/thumbnail?sz=w1200`).
  final String? detailFallbackUrl;

  /// Lightweight URL for scrolling lists (`lh3.googleusercontent.com/d/<id>=w240`
  /// for Drive links — direct 200 OK without a 302 redirect hop).
  final String thumbnailUrl;

  /// Fallback URL for Drive list thumbnails (`drive.google.com/thumbnail?sz=w240`).
  final String? thumbnailFallbackUrl;

  /// Whether the source resolved as a Google Drive image/GIF.
  final bool isGoogleDrive;

  /// Resolves [raw] into safe HTTPS image URLs, or `null` if missing/unsafe.
  static ExerciseImageUrls? resolve(String? raw) {
    final driveId = extractGoogleDriveFileId(raw);
    if (driveId != null) {
      return ExerciseImageUrls(
        detailPrimaryUrl: 'https://lh3.googleusercontent.com/d/$driveId',
        detailFallbackUrl:
            'https://drive.google.com/thumbnail?id=$driveId&sz=w1200',
        thumbnailUrl: 'https://lh3.googleusercontent.com/d/$driveId=w240',
        thumbnailFallbackUrl:
            'https://drive.google.com/thumbnail?id=$driveId&sz=w240',
        isGoogleDrive: true,
      );
    }

    final uri = parseSafeHttpsUri(raw);
    if (uri == null) return null;

    final safeUrl = uri.toString();
    return ExerciseImageUrls(
      detailPrimaryUrl: safeUrl,
      thumbnailUrl: safeUrl,
      isGoogleDrive: false,
    );
  }
}

enum ExerciseVideoKind {
  none,
  youtube,
  externalHttps,
  invalid,
}

/// Classified video target enforcing strict HTTPS + YouTube allowlisting.
class ExerciseVideoTarget {
  const ExerciseVideoTarget._({
    required this.kind,
    this.youtubeVideoId,
    this.uri,
  });

  const ExerciseVideoTarget.none() : this._(kind: ExerciseVideoKind.none);

  const ExerciseVideoTarget.invalid() : this._(kind: ExerciseVideoKind.invalid);

  const ExerciseVideoTarget.youtube({
    required String videoId,
    required Uri uri,
  }) : this._(
          kind: ExerciseVideoKind.youtube,
          youtubeVideoId: videoId,
          uri: uri,
        );

  const ExerciseVideoTarget.externalHttps(Uri uri)
      : this._(kind: ExerciseVideoKind.externalHttps, uri: uri);

  final ExerciseVideoKind kind;
  final String? youtubeVideoId;
  final Uri? uri;

  /// Validated HTTPS YouTube thumbnail URL derived strictly from the
  /// allowlisted 11-character [youtubeVideoId], or `null` for non-YouTube targets.
  String? get youtubeThumbnailUrl =>
      kind == ExerciseVideoKind.youtube && youtubeVideoId != null
          ? 'https://img.youtube.com/vi/$youtubeVideoId/hqdefault.jpg'
          : null;

  /// Parses [raw] into a safe video playback target.
  ///
  /// - Empty / `null` -> [ExerciseVideoKind.none]
  /// - Non-HTTPS or malformed -> [ExerciseVideoKind.invalid]
  /// - Validated YouTube watch/embed/shorts/live/youtu.be URL with 11-char ID
  ///   (including query strings like `?mute=1&rel=0`) -> [ExerciseVideoKind.youtube]
  /// - Any other valid `https://` URL -> [ExerciseVideoKind.externalHttps]
  static ExerciseVideoTarget parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const ExerciseVideoTarget.none();
    }
    final uri = parseSafeHttpsUri(raw);
    if (uri == null) {
      return const ExerciseVideoTarget.invalid();
    }

    final videoId = _extractValidatedYoutubeId(uri);
    if (videoId != null) {
      return ExerciseVideoTarget.youtube(
        videoId: videoId,
        uri: Uri.https('www.youtube.com', '/watch', {'v': videoId}),
      );
    }

    return ExerciseVideoTarget.externalHttps(uri);
  }

  static String? _extractValidatedYoutubeId(Uri uri) {
    final host = uri.host.toLowerCase();
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();

    if (_youtubeShortHosts.contains(host)) {
      if (segments.length == 1 && _youtubeIdPattern.hasMatch(segments.first)) {
        return segments.first;
      }
      return null;
    }

    if (_youtubeHosts.contains(host)) {
      if (segments.isEmpty) return null;
      final first = segments.first.toLowerCase();
      if (first == 'watch') {
        final v = uri.queryParameters['v']?.trim();
        if (v != null && _youtubeIdPattern.hasMatch(v)) return v;
        return null;
      }
      if ((first == 'embed' ||
              first == 'shorts' ||
              first == 'live' ||
              first == 'v') &&
          segments.length >= 2) {
        final candidate = segments[1].trim();
        if (_youtubeIdPattern.hasMatch(candidate)) return candidate;
        return null;
      }
    }

    return null;
  }
}
