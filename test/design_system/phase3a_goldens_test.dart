import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/auth/presentation/pages/login_page.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

bool _fontsLoaded = false;

Future<void> _loadRealFonts() async {
  if (_fontsLoaded) return;
  await initializeDateFormatting('en');
  await initializeDateFormatting('ar');

  Future<void> loadFamily(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await loadFamily('Inter', const [
    'assets/fonts/Inter-Regular.ttf',
    'assets/fonts/Inter-Medium.ttf',
    'assets/fonts/Inter-SemiBold.ttf',
    'assets/fonts/Inter-Bold.ttf',
  ]);
  await loadFamily('NotoSansArabic', const [
    'assets/fonts/NotoSansArabic-Regular.ttf',
    'assets/fonts/NotoSansArabic-Medium.ttf',
    'assets/fonts/NotoSansArabic-SemiBold.ttf',
    'assets/fonts/NotoSansArabic-Bold.ttf',
  ]);

  final materialIconsFile = _findMaterialIconsFont();
  if (materialIconsFile != null) {
    final loader = FontLoader('MaterialIcons');
    final bytes = materialIconsFile.readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
  _fontsLoaded = true;
}

File? _findMaterialIconsFont() {
  final envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && envRoot.isNotEmpty) {
    for (final candidate in [
      '$envRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      '$envRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]) {
      final file = File(candidate);
      if (file.existsSync()) return file;
    }
  }
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    for (final rel in const [
      'artifacts/material_fonts/materialicons-regular.otf',
      'artifacts/material_fonts/MaterialIcons-Regular.otf',
      'bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    ]) {
      final file = File('${dir.path}${Platform.pathSeparator}$rel');
      if (file.existsSync()) return file;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

/// Generates a deterministic in-memory PNG depicting a styled barbell silhouette
/// on a soft brand-colored background so goldens never require network access.
Uint8List _generateExerciseDemoPng({
  int width = 160,
  int height = 100,
}) {
  final raw = BytesBuilder(copy: false);
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // PNG filter type 0 (None)
    for (var x = 0; x < width; x++) {
      // Soft slate-blue gradient background
      final bgR = 30 + ((x * 24) ~/ width);
      final bgG = 64 + ((y * 36) ~/ height);
      final bgB = 175 + ((x * 45) ~/ width);

      // Draw a crisp centered barbell graphic in white/orange
      final inBar = y >= 47 && y <= 53 && x >= 30 && x <= 130;
      final inLeftOuterPlate = y >= 30 && y <= 70 && x >= 34 && x <= 44;
      final inLeftInnerPlate = y >= 36 && y <= 64 && x >= 46 && x <= 53;
      final inRightOuterPlate = y >= 30 && y <= 70 && x >= 116 && x <= 126;
      final inRightInnerPlate = y >= 36 && y <= 64 && x >= 107 && x <= 114;

      if (inLeftOuterPlate || inRightOuterPlate) {
        // Brand energy orange plates
        raw.add(const [0xF9, 0x73, 0x16, 0xFF]);
      } else if (inLeftInnerPlate || inRightInnerPlate || inBar) {
        // Crisp white bar & inner plates
        raw.add(const [0xF8, 0xFA, 0xFC, 0xFF]);
      } else {
        raw.add([bgR.clamp(0, 255), bgG.clamp(0, 255), bgB.clamp(0, 255), 0xFF]);
      }
    }
  }

  final compressed = zlib.encode(raw.toBytes());
  final out = BytesBuilder(copy: false);
  out.add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

  void addChunk(String type, List<int> data) {
    final len = ByteData(4)..setUint32(0, data.length);
    out.add(len.buffer.asUint8List());
    final typeBytes = type.codeUnits;
    out.add(typeBytes);
    out.add(data);
    final crcInput = Uint8List(typeBytes.length + data.length)
      ..setAll(0, typeBytes)
      ..setAll(typeBytes.length, data);
    final crc = _crc32(crcInput);
    final crcBytes = ByteData(4)..setUint32(0, crc);
    out.add(crcBytes.buffer.asUint8List());
  }

  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 6) // RGBA
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);
  addChunk('IHDR', ihdr.buffer.asUint8List());
  addChunk('IDAT', compressed);
  addChunk('IEND', const []);
  return out.toBytes();
}

int _crc32(Uint8List bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      final mask = -(crc & 1);
      crc = (crc >>> 1) ^ (0xEDB88320 & mask);
    }
  }
  return (~crc) & 0xFFFFFFFF;
}

class _MockAuthService extends Mock implements AuthService {}

class _GoldenTraineePlansReader implements TraineePlansReader {
  const _GoldenTraineePlansReader({required this.isArabic});
  final bool isArabic;

  @override
  Future<List<Map<String, dynamic>>> workoutPlans() async => [
        {
          'id': 'plan-1',
          'name': isArabic ? 'خطة القوة الأساسية' : 'Strength Foundation',
          'duration_type': 'weekly',
          'workout_days': [
            {
              'id': 'day-1',
              'name': isArabic ? 'الصدر والترايسبس' : 'Chest & Triceps',
              'day_of_week': 1,
              'sort_order': 0,
              'workout_plan_exercises': [
                {
                  'id': 'wpe-1',
                  'exercise_id': 'ex-1',
                  'sets': 4,
                  'repetitions': 8,
                  'sort_order': 0,
                  'notes': isArabic ? 'نزول بطيء مع ثبات' : 'Controlled tempo',
                  'exercise': {
                    'id': 'ex-1',
                    'name': isArabic ? 'ضغط صدر بالبار' : 'Barbell Bench Press',
                    'description': isArabic
                        ? 'اخفض البار ببطء نحو منتصف الصدر ثم ادفع للأعلى بثبات.'
                        : 'Lower the barbell with control to mid-chest and press up cleanly.',
                    'image_url':
                        'https://lh3.googleusercontent.com/d/1DemoBenchPressImage0001',
                    'video_url':
                        'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
                  },
                },
                {
                  'id': 'wpe-2',
                  'exercise_id': 'ex-2',
                  'sets': 3,
                  'repetitions': 12,
                  'sort_order': 1,
                  'exercise': {
                    'id': 'ex-2',
                    'name': isArabic ? 'ترايسبس بالحبل' : 'Cable Tricep Pushdown',
                    'description': null,
                    'image_url': null,
                    'video_url': null,
                  },
                },
              ],
            },
          ],
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() async => const [];
}

Widget _goldenApp({
  required Locale locale,
  required ThemeMode themeMode,
  required Widget home,
  List<Override> overrides = const [],
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: overrides,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      theme: AppTheme.lightThemeFor(locale),
      darkTheme: AppTheme.darkThemeFor(locale),
      themeMode: themeMode,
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
  late Uint8List demoImageBytes;
  late StreamController<sb.AuthState> authStream;
  late _MockAuthService authService;

  setUpAll(() async {
    await _loadRealFonts();
    demoImageBytes = _generateExerciseDemoPng();
  });

  setUp(() {
    authStream = StreamController<sb.AuthState>.broadcast();
    authService = _MockAuthService();
    when(() => authService.currentSession).thenReturn(null);
    when(() => authService.currentUser).thenReturn(null);
    when(() => authService.authStateChanges)
        .thenAnswer((_) => authStream.stream);
  });

  tearDown(() async {
    await authStream.close();
  });

  group('Phase 3a visual goldens (real fonts + in-memory test image bytes)', () {
    const variants = <(String, ThemeMode, Locale)>[
      ('light_en', ThemeMode.light, Locale('en')),
      ('dark_ar', ThemeMode.dark, Locale('ar')),
    ];

    for (final (suffix, themeMode, locale) in variants) {
      final isArabic = locale.languageCode == 'ar';

      testWidgets('login_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            overrides: [
              authServiceProvider.overrideWithValue(authService),
            ],
            home: const LoginPage(),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/login_$suffix.png'),
        );
      });

      testWidgets('trainee_workout_media_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            overrides: [
              traineePlansReaderProvider.overrideWithValue(
                _GoldenTraineePlansReader(isArabic: isArabic),
              ),
              exerciseImageProviderOverrideProvider.overrideWithValue(
                (url, {required isThumbnail}) => MemoryImage(demoImageBytes),
              ),
            ],
            home: Scaffold(
              appBar: AppBar(title: Text(isArabic ? 'التمرين' : 'Workout')),
              body: const TraineeFoundationPage(section: 1),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.text(isArabic ? 'خطة القوة الأساسية' : 'Strength Foundation'),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(isArabic ? 'الصدر والترايسبس' : 'Chest & Triceps'),
        );
        await tester.pumpAndSettle();

        // Ensure the in-memory test PNG finishes native codec decoding before snapshot.
        final imageWidgets = tester.widgetList<Image>(find.byType(Image)).toList();
        await tester.runAsync(() async {
          final ctx = tester.element(find.byType(TraineeFoundationPage));
          for (final img in imageWidgets) {
            await precacheImage(img.image, ctx);
          }
        });
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/trainee_workout_media_$suffix.png'),
        );
      });

      testWidgets('exercise_detail_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final prescription = WorkoutExercisePrescription(
          planExerciseId: 'wpe-1',
          exerciseId: 'ex-1',
          name: isArabic ? 'ضغط صدر بالبار' : 'Barbell Bench Press',
          order: 0,
          sets: 4,
          repetitions: 8,
          notes: isArabic
              ? 'نزول بطيء لمدة 3 ثوانٍ مع ثبات الكتفين.'
              : '3-second eccentric with shoulder blades retracted.',
          description: isArabic
              ? 'اخفض البار ببطء نحو منتصف الصدر ثم ادفع للأعلى مع الحفاظ على ثبات الجذع.'
              : 'Lower the barbell with control to mid-chest, pause briefly, and press up with a braced core.',
          imageUrl:
              'https://lh3.googleusercontent.com/d/1DemoBenchPressImage0001',
          videoUrl: 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
        );

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            overrides: [
              exerciseImageProviderOverrideProvider.overrideWithValue(
                (url, {required isThumbnail}) => MemoryImage(demoImageBytes),
              ),
              exerciseYoutubePlayerBuilderProvider.overrideWithValue(
                (context, videoId, {required startMuted}) => AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Container(
                    color: const Color(0xFF0F172A),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2563EB),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'YouTube · $videoId',
                          style: const TextStyle(
                            color: Color(0xFFE2E8F0),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            home: TraineeExerciseDetailPage(prescription: prescription),
          ),
        );
        await tester.pumpAndSettle();

        final detailImages = tester.widgetList<Image>(find.byType(Image)).toList();
        await tester.runAsync(() async {
          final ctx = tester.element(find.byType(TraineeExerciseDetailPage));
          for (final img in detailImages) {
            await precacheImage(img.image, ctx);
          }
        });
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/exercise_detail_$suffix.png'),
        );
      });
    }
  });
}
