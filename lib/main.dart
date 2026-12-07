/// GymGenie — Application Entry Point
///
/// Initializes all core services (dotenv, Hive, Supabase) and launches
/// the app wrapped in a [ProviderScope] for Riverpod DI.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/services/hive_init.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Lock to portrait mode for a consistent mobile experience.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  try {
    // 1. Load environment variables.
    await dotenv.load(fileName: '.env');
    AppLogger.i('Environment loaded.');

    // 2. Initialize Hive (local cache).
    await initializeHive();

    // 3. Initialize Supabase.
    await initializeSupabase();
  } catch (e, st) {
    AppLogger.f('Initialization failed', error: e, stackTrace: st);
    // In production, you'd show a fallback error screen here.
  }

  runApp(
    const ProviderScope(
      child: GymGenieApp(),
    ),
  );
}

/// Root widget for the GymGenie application.
class GymGenieApp extends ConsumerWidget {
  const GymGenieApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(appPreferencesProvider);
    return MaterialApp(
      title: 'GymGenie',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: preferences.themeMode,
      locale: Locale(preferences.language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      initialRoute: AppRoutes.splash,
      onGenerateRoute: AppRouter.generateRoute,
    );
  }
}
