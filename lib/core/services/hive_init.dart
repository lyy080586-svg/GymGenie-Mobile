/// GymGenie — Hive Initialization
///
/// Initializes the Hive local storage system for caching.
/// Call once in `main()` before `runApp()`.
library;

import 'package:hive_flutter/hive_flutter.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/utils/app_logger.dart';

/// Initializes Hive and opens required boxes.
Future<void> initializeHive() async {
  AppLogger.i('Initializing Hive...');
  await Hive.initFlutter();

  // Open cache boxes.
  await Hive.openBox<String>(AppConstants.exerciseCacheBox);
  await Hive.openBox<String>(AppConstants.authBox);

  AppLogger.i('Hive initialized — boxes opened.');
}
