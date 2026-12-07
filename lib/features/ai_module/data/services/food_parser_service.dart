library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:gym_genie/features/ai_module/local_fallback_parser.dart';
import 'package:gym_genie/features/ai_module/local_nutrition_reference.dart';

/// Result from a food parse operation, carrying items plus backend metadata.
class FoodParseResult {
  const FoodParseResult({
    required this.items,
    this.source = 'local',
    this.warnings = const [],
  });

  final List<ParsedFoodItem> items;

  /// Origin of the result: `"ai"`, `"fallback"`, `"cache"`, or `"local"`.
  final String source;

  /// Backend warnings (e.g. `["ai_unavailable"]`).
  final List<String> warnings;

  bool get usedFallback => source == 'fallback';
  bool get hasWarnings => warnings.isNotEmpty;
}

/// Data-layer service that sends user text to the GymGenie AI Backend
/// (deployed on Hugging Face Spaces) for structured food extraction.
///
/// The remote backend handles AI inference, caching, rate limiting, and
/// circuit breaking internally. This client sends `{"text": "..."}` to
/// the `/v1/parse` endpoint and reads the structured envelope response.
class FoodParserService {
  FoodParserService({
    required Uri endpoint,
    String? apiKey,
    LocalFallbackParser fallbackParser = const LocalFallbackParser(),
    HttpClient? httpClient,
    Duration timeout = const Duration(seconds: 8),
    this.maxRetries = 1,
  })  : _endpoint = endpoint,
        _apiKey = apiKey,
        _fallbackParser = fallbackParser,
        _httpClient = httpClient ?? HttpClient(),
        _timeout =
            timeout.inSeconds > 10 ? const Duration(seconds: 10) : timeout;

  final Uri _endpoint;
  final String? _apiKey;
  final LocalFallbackParser _fallbackParser;
  final HttpClient _httpClient;
  final Duration _timeout;
  final int maxRetries;

  /// Parses free-text meal descriptions into structured food items.
  ///
  /// Attempts the remote backend first. On failure, falls back to the
  /// local regex parser and flags the result with `source: "fallback"`.
  Future<FoodParseResult> parseFoodText(String text) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) {
      return const FoodParseResult(items: []);
    }

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        // Single unified timeout wrapping the entire HTTP round-trip.
        return await _parseWithBackend(trimmedText).timeout(_timeout);
      } catch (error) {
        final shouldRetry = attempt < maxRetries && _isRetryable(error);
        if (!shouldRetry) {
          return _localFallback(trimmedText);
        }

        await Future<void>.delayed(_retryDelay(attempt));
      }
    }

    return _localFallback(trimmedText);
  }

  /// Calls the GymGenie AI Backend's `/v1/parse` endpoint.
  Future<FoodParseResult> _parseWithBackend(String text) async {
    final request = await _httpClient.postUrl(_endpoint);
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.acceptHeader, ContentType.json.mimeType);

    // x-api-key header for backend authentication (B2 fix).
    final apiKey = _apiKey?.trim();
    if (apiKey != null && apiKey.isNotEmpty) {
      request.headers.set('x-api-key', apiKey);
    }

    // Simple payload matching the backend's ParseRequest schema (B1 fix).
    request.write(jsonEncode({'text': text}));

    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();

    if (response.statusCode == HttpStatus.tooManyRequests ||
        response.statusCode >= HttpStatus.internalServerError) {
      throw FoodParserRemoteException(
        statusCode: response.statusCode,
        body: body,
      );
    }

    if (response.statusCode < HttpStatus.ok ||
        response.statusCode >= HttpStatus.multipleChoices) {
      throw FoodParserRemoteException(
        statusCode: response.statusCode,
        body: body,
      );
    }

    final decoded = jsonDecode(body) as Map<String, dynamic>;
    return _parseBackendResponse(decoded);
  }

  /// Extracts items, source, and warnings from the backend's envelope.
  FoodParseResult _parseBackendResponse(Map<String, dynamic> response) {
    final source = response['source'] as String? ?? 'unknown';
    final warnings = (response['warnings'] as List<dynamic>?)
            ?.map((w) => w.toString())
            .toList(growable: false) ??
        const [];

    final rawItems = response['items'];
    if (rawItems is! List) {
      return FoodParseResult(
        source: source,
        warnings: warnings,
        items: const [],
      );
    }

    final items = rawItems
        .whereType<Map<String, dynamic>>()
        .map(_readItem)
        .whereType<ParsedFoodItem>()
        .toList(growable: false);

    return FoodParseResult(items: items, source: source, warnings: warnings);
  }

  FoodParseResult _localFallback(String text) {
    final fallbackItems = _fallbackParser.parse(text).items;
    return FoodParseResult(
      items: fallbackItems,
      source: 'fallback',
      warnings: const ['ai_unavailable'],
    );
  }

  ParsedFoodItem? _readItem(Map<String, dynamic> value) {
    final name = _readString(value, const ['name', 'food', 'food_name']);
    final quantity = _readDouble(value, const ['quantity', 'amount']);
    final unit = _readString(value, const ['unit', 'measure']);

    if (name == null || name.trim().isEmpty || quantity == null) {
      return null;
    }

    return ParsedFoodItem(
      name: name.trim().toLowerCase(),
      quantity: quantity,
      unit: unit?.trim().toLowerCase() ?? 'g',
    );
  }

  String? _readString(Map<dynamic, dynamic> value, List<String> keys) {
    for (final key in keys) {
      final rawValue = value[key];
      if (rawValue is String && rawValue.trim().isNotEmpty) {
        return rawValue;
      }
    }
    return null;
  }

  double? _readDouble(Map<dynamic, dynamic> value, List<String> keys) {
    for (final key in keys) {
      final rawValue = value[key];
      if (rawValue is num) {
        return rawValue.toDouble();
      }
      if (rawValue is String) {
        final parsed = double.tryParse(rawValue.trim());
        if (parsed != null) {
          return parsed;
        }
      }
    }
    return null;
  }

  bool _isRetryable(Object error) {
    if (error is TimeoutException || error is SocketException) {
      return true;
    }
    if (error is FoodParserRemoteException) {
      return error.statusCode == HttpStatus.tooManyRequests ||
          error.statusCode >= HttpStatus.internalServerError;
    }
    return false;
  }

  Duration _retryDelay(int failedAttemptIndex) =>
      Duration(milliseconds: 500 * (1 << failedAttemptIndex));
}

class FoodParserRemoteException implements Exception {
  const FoodParserRemoteException({
    required this.statusCode,
    required this.body,
  });

  final int statusCode;
  final String body;

  @override
  String toString() =>
      'FoodParserRemoteException(statusCode: $statusCode, body: $body)';
}
