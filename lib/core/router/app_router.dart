/// GymGenie — App Router
///
/// Defines all named routes and the navigation logic.
/// Uses a simple custom router with [MaterialPageRoute].
library;

import 'package:flutter/material.dart';

import 'package:gym_genie/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/login_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/reset_password_page.dart';
import 'package:gym_genie/features/exercises/presentation/pages/exercise_detail_page.dart';
import 'package:gym_genie/features/exercises/presentation/pages/exercise_list_page.dart';
import 'package:gym_genie/features/home/presentation/pages/home_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/settings_page.dart';
import 'package:gym_genie/features/splash/presentation/pages/splash_page.dart';

/// Centralized route name constants.
abstract final class AppRoutes {
  static const String splash = '/';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String resetPassword = '/reset-password';
  static const String home = '/home';
  static const String settings = '/settings';
  static const String exerciseList = '/exercises';
  static const String exerciseDetail = '/exercises/detail';
}

/// Generates [Route] objects for named navigation.
abstract final class AppRouter {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.splash:
        return _fade(const SplashPage());

      case AppRoutes.login:
        return _slide(const LoginPage());

      case AppRoutes.forgotPassword:
        return _slide(const ForgotPasswordPage());

      case AppRoutes.resetPassword:
        final args = settings.arguments as Map<String, dynamic>?;
        final isMandatory = args?['isMandatory'] as bool? ?? false;
        return _slide(ResetPasswordPage(isMandatory: isMandatory));

      case AppRoutes.home:
        return _fade(const HomePage());

      case AppRoutes.settings:
        return _slide(const SettingsPage());

      case AppRoutes.exerciseList:
        final muscleGroup = settings.arguments as String?;
        return _slide(ExerciseListPage(muscleGroup: muscleGroup));

      case AppRoutes.exerciseDetail:
        final exerciseId = settings.arguments;
        if (exerciseId is! String || exerciseId.isEmpty) {
          return _fade(
            const Scaffold(
              body: Center(
                child: Text('Route not found: /exercises/detail'),
              ),
            ),
          );
        }
        return _slide(ExerciseDetailPage(exerciseId: exerciseId));

      default:
        return _fade(
          Scaffold(
            body: Center(
              child: Text('Route not found: ${settings.name}'),
            ),
          ),
        );
    }
  }

  /// Fade transition for top-level screens.
  static PageRouteBuilder<T> _fade<T>(Widget page) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, animation, __, child) {
        return FadeTransition(opacity: animation, child: child);
      },
      transitionDuration: const Duration(milliseconds: 300),
    );
  }

  /// Slide-from-right transition for push navigation.
  static PageRouteBuilder<T> _slide<T>(Widget page) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, animation, __, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          )),
          child: child,
        );
      },
      transitionDuration: const Duration(milliseconds: 300),
    );
  }
}
