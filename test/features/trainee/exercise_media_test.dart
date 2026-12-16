import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/domain/exercise_media_url.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_image_logger.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Valid 1x1 transparent PNG bytes for deterministic offline image tests.
final Uint8List _validTestPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Valid 2-frame animated GIF89a (1x1 canvas, red -> blue, 100ms per frame,
/// infinite Netscape 2.0 loop) for verifying multi-frame GIF playback.
final Uint8List _validAnimatedTestGif = Uint8List.fromList(const <int>[
  // Header: GIF89a
  0x47, 0x49, 0x46, 0x38, 0x39, 0x61,
  // Logical Screen Descriptor: 1x1, GCT flag=1, 2 colors (size=0)
  0x01, 0x00, 0x01, 0x00, 0x80, 0x00, 0x00,
  // Global Color Table: index 0 = red, index 1 = blue
  0xFF, 0x00, 0x00, 0x00, 0x00, 0xFF,
  // Netscape 2.0 Application Extension (infinite loop)
  0x21, 0xFF, 0x0B,
  0x4E, 0x45, 0x54, 0x53, 0x43, 0x41, 0x50, 0x45, 0x32, 0x2E, 0x30,
  0x03, 0x01, 0x00, 0x00, 0x00,
  // Frame 1: Graphic Control Extension (10cs = 100ms delay)
  0x21, 0xF9, 0x04, 0x04, 0x0A, 0x00, 0x00, 0x00,
  // Frame 1: Image Descriptor (1x1) + LZW data (color 0)
  0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
  0x02, 0x02, 0x44, 0x01, 0x00,
  // Frame 2: Graphic Control Extension (10cs = 100ms delay)
  0x21, 0xF9, 0x04, 0x04, 0x0A, 0x00, 0x00, 0x00,
  // Frame 2: Image Descriptor (1x1) + LZW data (color 1)
  0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
  0x02, 0x02, 0x4C, 0x01, 0x00,
  // GIF Trailer
  0x3B,
]);

/// Deterministic [ImageProvider] that immediately reports a load error inside
/// FakeAsync tests without touching network or native codecs.
class _FailingImageProvider extends ImageProvider<_FailingImageProvider> {
  const _FailingImageProvider(this.id);

  final String id;

  @override
  Future<_FailingImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_FailingImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _FailingImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      Future<ImageInfo>.error(Exception('Simulated image load error: $id')),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _FailingImageProvider && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockGoTrueClient extends Mock implements GoTrueClient {}

class _MockUser extends Mock implements User {}

class _CaptureQueryExecutor implements TraineePlanQueryExecutor {
  String? lastColumns;

  @override
  Future<List<Map<String, dynamic>>> fetchPlans({
    required String table,
    required String columns,
    required String traineeId,
  }) async {
    lastColumns = columns;
    return const [];
  }
}

Widget _wrapApp({
  required Widget home,
  List<Override> overrides = const [],
  Locale locale = const Locale('en'),
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: overrides,
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.lightThemeFor(locale),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: home,
    ),
  );
}

void main() {
  group('ExerciseImageUrls & Google Drive normalization', () {
    const driveId = '1AbCdEfGhIjKlMnOpQrStUvWxYz012345';

    test('converts all supported Google Drive URL forms and lh3 links', () {
      final inputs = [
        'https://drive.google.com/file/d/$driveId/view?usp=sharing',
        'https://drive.google.com/open?id=$driveId',
        'https://drive.google.com/uc?id=$driveId&export=view',
        'https://drive.google.com/thumbnail?id=$driveId&sz=w1000',
        'https://docs.google.com/file/d/$driveId/edit',
        'https://lh1.googleusercontent.com/d/$driveId',
        'https://lh2.googleusercontent.com/u/0/d/$driveId=w600',
        'https://lh3.googleusercontent.com/d/$driveId',
        'https://lh3.googleusercontent.com/d/$driveId=w800',
        driveId,
      ];

      for (final raw in inputs) {
        final resolved = ExerciseImageUrls.resolve(raw);
        expect(resolved, isNotNull, reason: 'Failed for $raw');
        expect(resolved!.isGoogleDrive, isTrue, reason: 'Failed for $raw');
        expect(
          resolved.detailPrimaryUrl,
          'https://lh3.googleusercontent.com/d/$driveId',
          reason: 'Primary mismatch for $raw',
        );
        expect(
          resolved.detailFallbackUrl,
          'https://drive.google.com/thumbnail?id=$driveId&sz=w1200',
          reason: 'Fallback mismatch for $raw',
        );
        expect(
          resolved.thumbnailUrl,
          'https://lh3.googleusercontent.com/d/$driveId=w240',
          reason: 'Thumbnail mismatch for $raw',
        );
        expect(
          resolved.thumbnailFallbackUrl,
          'https://drive.google.com/thumbnail?id=$driveId&sz=w240',
          reason: 'Thumbnail fallback mismatch for $raw',
        );
      }
    });

    test('accepts standard HTTPS image URLs and rejects unsafe schemes', () {
      final ok = ExerciseImageUrls.resolve('https://cdn.gymgenie.app/ex.gif');
      expect(ok, isNotNull);
      expect(ok!.isGoogleDrive, isFalse);
      expect(ok.detailPrimaryUrl, 'https://cdn.gymgenie.app/ex.gif');
      expect(ok.detailFallbackUrl, isNull);

      for (final unsafe in const [
        null,
        '',
        '   ',
        'http://drive.google.com/file/d/$driveId/view',
        'javascript:alert(1)',
        'data:image/png;base64,AAAA',
        'file:///etc/passwd',
        'https://user:pass@cdn.gymgenie.app/ex.png',
        'https://localhost/ex.png',
        'https://cdn.gymgenie.app/bad url.png',
      ]) {
        expect(
          ExerciseImageUrls.resolve(unsafe),
          isNull,
          reason: 'Expected rejection for "$unsafe"',
        );
      }
    });
  });

  group('ExerciseVideoTarget security validation', () {
    test('accepts validated YouTube URLs including embed with query params', () {
      const id = 'dQw4w9WgXcQ';
      final validYoutubeUrls = [
        'https://www.youtube.com/embed/$id?mute=1&rel=0&playsinline=1',
        'https://www.youtube-nocookie.com/embed/$id?mute=1',
        'https://www.youtube.com/watch?v=$id&t=30s',
        'https://m.youtube.com/watch?v=$id',
        'https://youtube.com/shorts/$id?feature=share',
        'https://youtu.be/$id?si=abc123',
      ];

      for (final raw in validYoutubeUrls) {
        final target = ExerciseVideoTarget.parse(raw);
        expect(target.kind, ExerciseVideoKind.youtube, reason: raw);
        expect(target.youtubeVideoId, id, reason: raw);
        expect(
          target.uri.toString(),
          'https://www.youtube.com/watch?v=$id',
          reason: raw,
        );
        expect(
          target.youtubeThumbnailUrl,
          'https://img.youtube.com/vi/$id/hqdefault.jpg',
          reason: raw,
        );
      }
    });

    test('classifies non-YouTube HTTPS URLs as externalHttps only', () {
      final vimeo = ExerciseVideoTarget.parse('https://vimeo.com/123456789');
      expect(vimeo.kind, ExerciseVideoKind.externalHttps);
      expect(vimeo.youtubeVideoId, isNull);
      expect(vimeo.youtubeThumbnailUrl, isNull);
      expect(vimeo.uri?.host, 'vimeo.com');

      // YouTube URL with malformed/non-11-char ID is NOT embedded in-app.
      final badId = ExerciseVideoTarget.parse(
        'https://www.youtube.com/embed/shortid?mute=1',
      );
      expect(badId.kind, ExerciseVideoKind.externalHttps);
      expect(badId.youtubeVideoId, isNull);
    });

    test('rejects all non-HTTPS, credentialed, and malformed video URLs', () {
      expect(ExerciseVideoTarget.parse(null).kind, ExerciseVideoKind.none);
      expect(ExerciseVideoTarget.parse('   ').kind, ExerciseVideoKind.none);

      for (final unsafe in const [
        'http://www.youtube.com/watch?v=dQw4w9WgXcQ',
        'javascript:alert(1)',
        'data:text/html,<script>alert(1)</script>',
        'file:///tmp/video.mp4',
        'https://evil:pass@www.youtube.com/watch?v=dQw4w9WgXcQ',
        'https://www.youtube.com/embed/dQw4w9WgXcQ bad',
      ]) {
        expect(
          ExerciseVideoTarget.parse(unsafe).kind,
          ExerciseVideoKind.invalid,
          reason: 'Expected invalid for "$unsafe"',
        );
      }
    });
  });

  group('TraineePlanService exercise media projection', () {
    test('selects image_url and video_url in workoutPlans query', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final user = _MockUser();
      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentUser).thenReturn(user);
      when(() => user.id).thenReturn('trainee-1');
      when(() => user.isAnonymous).thenReturn(false);

      final executor = _CaptureQueryExecutor();
      final service = TraineePlanService(client, queryExecutor: executor);
      await service.workoutPlans();

      expect(
        executor.lastColumns,
        contains('exercise:exercises(id,name,description,image_url,video_url)'),
      );
    });

    test('WorkoutExercisePrescription maps description, imageUrl, videoUrl', () {
      final p = WorkoutExercisePrescription.fromPlanRow({
        'id': 'wpe-1',
        'exercise_id': 'ex-1',
        'sets': 4,
        'repetitions': 10,
        'sort_order': 0,
        'notes': 'Slow eccentric',
        'exercise': {
          'id': 'ex-1',
          'name': 'Bench Press',
          'description': 'Press barbell cleanly.',
          'image_url': 'https://lh3.googleusercontent.com/d/1AbCdEfGhIjKlMnOpQrStUvWxYz',
          'video_url': 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
        },
      });
      expect(p.description, 'Press barbell cleanly.');
      expect(p.imageUrl, contains('lh3.googleusercontent.com'));
      expect(p.videoUrl, contains('youtube.com/embed/dQw4w9WgXcQ'));
    });
  });

  group('ExerciseThumbnail & TraineeExerciseDetailPage widget tests', () {
    testWidgets('shows placeholder when image URL is missing or fails to load',
        (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          home: const Scaffold(
            body: ExerciseThumbnail(imageUrl: null),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('exercise-thumbnail-placeholder')),
        findsOneWidget,
      );

      // Failed image load triggers errorBuilder placeholder cleanly.
      await tester.pumpWidget(
        _wrapApp(
          overrides: [
            exerciseImageProviderOverrideProvider.overrideWithValue(
              (url, {required isThumbnail}) => _FailingImageProvider(url),
            ),
          ],
          home: const Scaffold(
            body: ExerciseThumbnail(
              imageUrl: 'https://lh3.googleusercontent.com/d/1AbCdEfGhIjKlMnOpQr',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('exercise-thumbnail-placeholder')),
        findsOneWidget,
      );
    });

    testWidgets(
      'detail view plays validated YouTube muted and falls back to Drive thumbnail on primary image error',
      (tester) async {
        String? capturedVideoId;
        bool? capturedMuted;
        final requestedUrls = <String>[];

        const prescription = WorkoutExercisePrescription(
          planExerciseId: 'wpe-1',
          exerciseId: 'ex-1',
          name: 'Barbell Squat',
          order: 0,
          sets: 4,
          repetitions: 8,
          notes: 'Brace core before descent.',
          description: 'Keep chest tall and drive through mid-foot.',
          imageUrl:
              'https://drive.google.com/file/d/1AbCdEfGhIjKlMnOpQrStUvWxYz/view',
          videoUrl: 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1&rel=0',
        );

        await tester.pumpWidget(
          _wrapApp(
            overrides: [
              exerciseImageProviderOverrideProvider.overrideWithValue(
                (url, {required isThumbnail}) {
                  requestedUrls.add(url);
                  if (url.contains('lh3.googleusercontent.com')) {
                    return _FailingImageProvider(url);
                  }
                  return MemoryImage(_validTestPng);
                },
              ),
              exerciseYoutubePlayerBuilderProvider.overrideWithValue(
                (context, videoId, {required startMuted}) {
                  capturedVideoId = videoId;
                  capturedMuted = startMuted;
                  return Container(
                    key: const ValueKey('mock-youtube-player'),
                    height: 180,
                    alignment: Alignment.center,
                    child: Text('YT:$videoId:muted=$startMuted'),
                  );
                },
              ),
            ],
            home: const TraineeExerciseDetailPage(prescription: prescription),
          ),
        );
        await tester.pumpAndSettle();

        expect(capturedVideoId, 'dQw4w9WgXcQ');
        expect(capturedMuted, isTrue);
        expect(find.byKey(const ValueKey('mock-youtube-player')), findsOneWidget);
        expect(find.text('Starts muted'), findsOneWidget);
        expect(
          requestedUrls.any((u) => u.contains('lh3.googleusercontent.com/d/')),
          isTrue,
        );
        expect(
          requestedUrls.any((u) => u.contains('drive.google.com/thumbnail') && u.contains('sz=w1200')),
          isTrue,
        );
      },
    );

    testWidgets(
      'detail view opens non-YouTube HTTPS video externally and blocks unsafe URLs',
      (tester) async {
        Uri? launchedUri;
        const externalPrescription = WorkoutExercisePrescription(
          planExerciseId: 'wpe-2',
          exerciseId: 'ex-2',
          name: 'Romanian Deadlift',
          order: 1,
          sets: 3,
          repetitions: 10,
          videoUrl: 'https://vimeo.com/987654321',
        );

        await tester.pumpWidget(
          _wrapApp(
            overrides: [
              exerciseExternalUrlLauncherProvider.overrideWithValue((uri) async {
                launchedUri = uri;
                return true;
              }),
            ],
            home: const TraineeExerciseDetailPage(
              prescription: externalPrescription,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('vimeo.com'), findsOneWidget);
        expect(find.text('Open video'), findsOneWidget);
        await tester.ensureVisible(find.text('Open video'));
        await tester.tap(find.text('Open video'));
        await tester.pumpAndSettle();
        expect(launchedUri.toString(), 'https://vimeo.com/987654321');

        // Unsafe URL shows honest unsupported state with no launch button.
        const unsafePrescription = WorkoutExercisePrescription(
          planExerciseId: 'wpe-3',
          exerciseId: 'ex-3',
          name: 'Plank',
          order: 2,
          sets: 3,
          repetitions: 60,
          videoUrl: 'javascript:alert(1)',
        );
        await tester.pumpWidget(
          _wrapApp(
            home: const TraineeExerciseDetailPage(
              prescription: unsafePrescription,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('exercise-video-invalid')), findsOneWidget);
        expect(find.text('Open video'), findsNothing);
      },
    );

    testWidgets(
      'uses static downsized Drive thumbnails with ResizeImage cap across 50 exercises',
      (tester) async {
        final seenThumbUrls = <String>[];
        await tester.pumpWidget(
          _wrapApp(
            overrides: [
              exerciseImageProviderOverrideProvider.overrideWithValue(
                (url, {required isThumbnail}) {
                  expect(isThumbnail, isTrue);
                  seenThumbUrls.add(url);
                  return MemoryImage(_validTestPng);
                },
              ),
            ],
            home: Scaffold(
              body: ListView.builder(
                itemCount: 50,
                itemBuilder: (_, index) => ListTile(
                  leading: ExerciseThumbnail(
                    imageUrl:
                        'https://lh3.googleusercontent.com/d/1DriveFileIdForExercise${index.toString().padLeft(3, '0')}',
                  ),
                  title: Text('Exercise $index'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(seenThumbUrls, isNotEmpty);
        expect(
          seenThumbUrls.every(
            (u) =>
                u.contains('lh3.googleusercontent.com/d/') &&
                u.endsWith('=w240'),
          ),
          isTrue,
        );
        final firstImage = tester.widget<Image>(find.byType(Image).first);
        expect(firstImage.image, isA<ResizeImage>());
        final resized = firstImage.image as ResizeImage;
        expect(resized.width, lessThanOrEqualTo(168));
        expect(resized.height, lessThanOrEqualTo(168));
      },
    );

    testWidgets(
      'thumbnail retries Drive thumbnail fallback and logs errors in debug mode',
      (tester) async {
        final loggedEvents = <({String surface, String url, bool retry})>[];
        debugExerciseImageErrorSink = ({
          required surface,
          required url,
          required error,
          required willRetryFallback,
        }) {
          loggedEvents.add((
            surface: surface,
            url: url,
            retry: willRetryFallback,
          ));
        };
        addTearDown(() => debugExerciseImageErrorSink = null);

        final requestedUrls = <String>[];
        await tester.pumpWidget(
          _wrapApp(
            overrides: [
              exerciseImageProviderOverrideProvider.overrideWithValue(
                (url, {required isThumbnail}) {
                  requestedUrls.add(url);
                  if (url.contains('lh3.googleusercontent.com')) {
                    return _FailingImageProvider(url);
                  }
                  return MemoryImage(_validTestPng);
                },
              ),
            ],
            home: const Scaffold(
              body: ExerciseThumbnail(
                imageUrl:
                    'https://lh3.googleusercontent.com/d/1AbCdEfGhIjKlMnOpQrStUvWx',
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        expect(
          requestedUrls,
          contains(
            'https://lh3.googleusercontent.com/d/1AbCdEfGhIjKlMnOpQrStUvWx=w240',
          ),
        );
        expect(
          requestedUrls,
          contains(
            'https://drive.google.com/thumbnail?id=1AbCdEfGhIjKlMnOpQrStUvWx&sz=w240',
          ),
        );
        expect(
          loggedEvents.any(
            (e) =>
                e.surface == 'ExerciseThumbnail' &&
                e.url.endsWith('=w240') &&
                e.retry,
          ),
          isTrue,
        );
        expect(
          find.byKey(const ValueKey('exercise-thumbnail-placeholder')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'renders a multi-frame animated GIF in ExerciseMediaStage without ResizeImage',
      (tester) async {
        final codec = await tester.runAsync(
          () => ui.instantiateImageCodec(_validAnimatedTestGif),
        );
        expect(codec, isNotNull);
        expect(codec!.frameCount, 2);
        codec.dispose();

        final requestedUrls = <String>[];
        await tester.pumpWidget(
          _wrapApp(
            overrides: [
              exerciseImageProviderOverrideProvider.overrideWithValue(
                (url, {required isThumbnail}) {
                  requestedUrls.add(url);
                  return MemoryImage(_validAnimatedTestGif);
                },
              ),
            ],
            home: const Scaffold(
              body: ExerciseMediaStage(
                imageUrl:
                    'https://lh3.googleusercontent.com/d/1AnimatedGifExercise00001',
                semanticLabel: 'Jumping Jacks GIF',
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          requestedUrls,
          ['https://lh3.googleusercontent.com/d/1AnimatedGifExercise00001'],
        );
        final imageWidget = tester.widget<Image>(find.byType(Image));
        // Must NOT wrap animated GIFs in ResizeImage (which breaks multi-frame playback).
        expect(imageWidget.image, isA<MemoryImage>());
        expect(imageWidget.image, isNot(isA<ResizeImage>()));

        // Advance past the 100ms frame delay to verify animation ticks cleanly.
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('exercise-detail-image-placeholder')),
          findsNothing,
        );
      },
    );
  });
}
