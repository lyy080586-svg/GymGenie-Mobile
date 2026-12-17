/// GymGenie — App Routes and Navigation Compatibility Layer.
///
/// Defines centralized route paths, legacy [AppRouter.generateRoute] fallback
/// for isolated widget tests, and [AppNavX] helpers that delegate to [GoRouter]
/// when present and fall back to [Navigator] otherwise.
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:gym_genie/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/login_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/reset_password_page.dart';
import 'package:gym_genie/features/exercises/presentation/pages/exercise_detail_page.dart';
import 'package:gym_genie/features/exercises/presentation/pages/exercise_list_page.dart';
import 'package:gym_genie/features/home/presentation/pages/home_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/change_password_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/profile_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/settings_page.dart';
import 'package:gym_genie/features/splash/presentation/pages/splash_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_performance_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_progress_photos_page.dart';

/// Centralized route path constants.
abstract final class AppRoutes {
  static const String splash = '/';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String resetPassword = '/reset-password';
  static const String home = '/home';
  static const String settings = '/settings';
  static const String profile = '/settings/profile';
  static const String changePassword = '/settings/change-password';

  /// Legacy path kept only to redirect to [profile].
  static const String editPersonalData = '/settings/personal-data';
  static const String exerciseList = '/exercises';
  static const String exerciseDetail = '/exercises/detail';

  // Owner stateful tabs
  static const String ownerOverview = '/owner/overview';
  static const String ownerPeople = '/owner/people';
  static const String ownerSubscriptions = '/owner/subscriptions';
  static const String ownerChat = '/owner/chat';
  static const String ownerChatDetail = '/owner/chat/:conversationId';

  // Trainer stateful tabs
  static const String trainerToday = '/trainer/today';
  static const String trainerTrainees = '/trainer/trainees';
  static const String trainerTraineeDetail = '/trainer/trainees/:traineeId';
  /// Legacy path kept only to redirect to [trainerTrainees].
  static const String trainerPlans = '/trainer/plans';
  static const String trainerReports = '/trainer/reports';
  static const String trainerProgressPhotos = '/trainer/progress-photos';
  static const String trainerChat = '/trainer/chat';
  static const String trainerChatDetail = '/trainer/chat/:conversationId';

  static String trainerTraineeDetailPath(String traineeId) =>
      '$trainerTrainees/${Uri.encodeComponent(traineeId)}';

  // Trainee stateful tabs
  static const String traineeHome = '/trainee/home';
  static const String traineeWorkout = '/trainee/workout';
  static const String traineeNutrition = '/trainee/nutrition';
  static const String traineeProgress = '/trainee/progress';
  static const String traineeChat = '/trainee/chat';
  static const String traineeChatDetail = '/trainee/chat/:conversationId';

  static String chatForRole(String role) => switch (role) {
        'owner' => ownerChat,
        'trainer' => trainerChat,
        _ => traineeChat,
      };

  static String chatDetailForRole(String role, String conversationId) =>
      '${chatForRole(role)}/${Uri.encodeComponent(conversationId)}';

  static String homeForRole(String? role) => switch (role) {
        'owner' => ownerOverview,
        'trainer' => trainerToday,
        'trainee' => traineeHome,
        _ => home,
      };
}

/// Safe navigation helpers that work inside both `MaterialApp.router`
/// ([GoRouter]) and standalone `MaterialApp` widget test harnesses.
extension AppNavX on BuildContext {
  void navGo(String location, {Object? extra}) {
    final router = GoRouter.maybeOf(this);
    if (router != null) {
      router.go(location, extra: extra);
      return;
    }
    Navigator.of(this).pushNamedAndRemoveUntil(
      location,
      (route) => false,
      arguments: extra,
    );
  }

  void navReplace(String location, {Object? extra}) {
    final router = GoRouter.maybeOf(this);
    if (router != null) {
      router.go(location, extra: extra);
      return;
    }
    Navigator.of(this).pushReplacementNamed(location, arguments: extra);
  }

  void navPush(String location, {Object? extra}) {
    final router = GoRouter.maybeOf(this);
    if (router != null) {
      router.push(location, extra: extra);
      return;
    }
    Navigator.of(this).pushNamed(location, arguments: extra);
  }
}

/// Legacy route generator kept for isolated widget tests that do not mount
/// [GoRouter].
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

      case AppRoutes.profile:
      case AppRoutes.editPersonalData:
        return _slide(const ProfilePage());

      case AppRoutes.changePassword:
        return _slide(const ChangePasswordPage());

      case AppRoutes.trainerReports:
        return _slide(const TrainerPerformancePage());

      case AppRoutes.trainerProgressPhotos:
        return _slide(const TrainerProgressPhotosPage());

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

  static PageRouteBuilder<T> _fade<T>(Widget page) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, animation, __, child) {
        return FadeTransition(opacity: animation, child: child);
      },
      transitionDuration: const Duration(milliseconds: 220),
    );
  }

  static PageRouteBuilder<T> _slide<T>(Widget page) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (context, animation, __, child) {
        final isRtl = Directionality.of(context) == TextDirection.rtl;
        final begin = Offset(isRtl ? -1.0 : 1.0, 0.0);
        final tween = Tween(begin: begin, end: Offset.zero)
            .chain(CurveTween(curve: Curves.easeOutCubic));
        return SlideTransition(
          position: animation.drive(tween),
          child: child,
        );
      },
      transitionDuration: const Duration(milliseconds: 240),
    );
  }
}
