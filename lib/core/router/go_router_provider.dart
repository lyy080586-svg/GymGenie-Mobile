import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/login_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/reset_password_page.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_conversation_page.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_page.dart';
import 'package:gym_genie/features/exercises/presentation/pages/exercise_detail_page.dart';
import 'package:gym_genie/features/exercises/presentation/pages/exercise_list_page.dart';
import 'package:gym_genie/features/home/presentation/widgets/role_app_shell.dart';
import 'package:gym_genie/features/owner/presentation/pages/owner_overview_page.dart';
import 'package:gym_genie/features/people/presentation/pages/people_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/change_password_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/profile_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/settings_page.dart';
import 'package:gym_genie/features/splash/presentation/pages/splash_page.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_progress_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_performance_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_plans_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_progress_photos_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_today_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Listens to auth and profile state changes so [GoRouter] re-evaluates
/// redirects immediately on sign-out, session expiry, mandatory password
/// changes, and profile resolution.
class RouterRefreshNotifier extends ChangeNotifier {
  RouterRefreshNotifier(this._ref) {
    _authSub = _ref.listenManual<AppAuthState>(
      authNotifierProvider,
      (previous, next) {
        if (previous?.status == AuthStatus.authenticated &&
            next.status == AuthStatus.unauthenticated) {
          _signedOutFromSession = true;
        } else if (next.status == AuthStatus.authenticated) {
          _signedOutFromSession = false;
        }
        notifyListeners();
      },
    );
    _profileSub = _ref.listenManual<AsyncValue<Map<String, dynamic>>>(
      currentProfileProvider,
      (_, __) => notifyListeners(),
    );
  }

  final WidgetRef _ref;
  late final ProviderSubscription<AppAuthState> _authSub;
  late final ProviderSubscription<AsyncValue<Map<String, dynamic>>> _profileSub;

  bool _signedOutFromSession = false;
  bool get signedOutFromSession => _signedOutFromSession;

  @override
  void dispose() {
    _authSub.close();
    _profileSub.close();
    super.dispose();
  }
}

const List<RoleTabSpec> ownerTabs = [
  RoleTabSpec(
    labelKey: 'Overview',
    icon: Icons.space_dashboard_outlined,
    selectedIcon: Icons.space_dashboard_rounded,
  ),
  RoleTabSpec(
    labelKey: 'People',
    icon: Icons.groups_outlined,
    selectedIcon: Icons.groups_rounded,
  ),
  RoleTabSpec(
    labelKey: 'Subscriptions',
    icon: Icons.card_membership_outlined,
    selectedIcon: Icons.card_membership_rounded,
  ),
  RoleTabSpec(
    labelKey: 'Chat',
    icon: Icons.chat_bubble_outline_rounded,
    selectedIcon: Icons.chat_bubble_rounded,
  ),
];

const List<RoleTabSpec> trainerTabs = [
  RoleTabSpec(
    labelKey: 'Today',
    icon: Icons.today_outlined,
    selectedIcon: Icons.today_rounded,
  ),
  RoleTabSpec(
    labelKey: 'Trainees',
    icon: Icons.groups_outlined,
    selectedIcon: Icons.groups_rounded,
  ),
  RoleTabSpec(
    labelKey: 'Reports',
    icon: Icons.bar_chart_outlined,
    selectedIcon: Icons.bar_chart_rounded,
  ),
  RoleTabSpec(
    labelKey: 'Chat',
    icon: Icons.chat_bubble_outline_rounded,
    selectedIcon: Icons.chat_bubble_rounded,
  ),
];

const List<RoleTabSpec> traineeTabs = [
  RoleTabSpec(
    labelKey: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
  ),
  RoleTabSpec(
    labelKey: 'Workout',
    icon: Icons.fitness_center_outlined,
    selectedIcon: Icons.fitness_center_rounded,
  ),
  RoleTabSpec(
    labelKey: 'Nutrition',
    icon: Icons.restaurant_outlined,
    selectedIcon: Icons.restaurant_rounded,
  ),
  RoleTabSpec(
    labelKey: 'Progress',
    icon: Icons.trending_up_outlined,
    selectedIcon: Icons.trending_up_rounded,
  ),
  RoleTabSpec(
    labelKey: 'Chat',
    icon: Icons.chat_bubble_outline_rounded,
    selectedIcon: Icons.chat_bubble_rounded,
  ),
];

/// Builds the application [GoRouter] with auth guards, mandatory password
/// change lock-in, role guards, and stateful role shells.
GoRouter createAppGoRouter({
  required WidgetRef ref,
  required RouterRefreshNotifier refreshListenable,
  String initialLocation = AppRoutes.splash,
}) {
  // Ensure imperative `router.push(...)` calls (e.g. pushing `/settings` or
  // `/settings/profile` from a shell tab) update the browser URL bar.
  GoRouter.optionURLReflectsImperativeAPIs = true;

  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final authState = ref.read(authNotifierProvider);
      final profileAsync = ref.read(currentProfileProvider);
      final location = state.uri.path;

      final isPublicAuthRoute = location == AppRoutes.login ||
          location == AppRoutes.forgotPassword ||
          location == AppRoutes.resetPassword;

      // 2. Unauthenticated guard.
      if (authState.status == AuthStatus.unauthenticated) {
        if (location == AppRoutes.splash &&
            !refreshListenable.signedOutFromSession) {
          return null;
        }
        if (isPublicAuthRoute) return null;
        return AppRoutes.login;
      }

      // 3. Initial/loading auth state — stay on splash or public routes.
      if (authState.status != AuthStatus.authenticated) {
        return null;
      }

      // 4. Mandatory password change lock-in.
      if (authState.mustChangePassword) {
        if (location == AppRoutes.resetPassword &&
            state.uri.queryParameters['mandatory'] == 'true') {
          return null;
        }
        return '${AppRoutes.resetPassword}?mandatory=true';
      }

      // 4b. Password recovery deep-link guard.
      if (authState.isPasswordRecovery) {
        if (location == AppRoutes.resetPassword) {
          return null;
        }
        return AppRoutes.resetPassword;
      }

      // 5. Authenticated without mandatory password change: resolve role.
      final role = profileAsync.valueOrNull?['role'] as String?;
      final roleHome = AppRoutes.homeForRole(role);

      if (location == AppRoutes.login || location == AppRoutes.forgotPassword) {
        return roleHome;
      }

      // Wait on /home while profile is loading or errored (shows access gate).
      if (role == null) {
        return null;
      }

      if (location == AppRoutes.home) {
        return roleHome;
      }

      // 6. Strict role guards across role shells.
      if (location.startsWith('/owner') && role != 'owner') {
        return roleHome;
      }
      if (location.startsWith('/trainer') && role != 'trainer') {
        return roleHome;
      }
      if (location == AppRoutes.trainerPlans) {
        return AppRoutes.trainerTrainees;
      }
      if (location.startsWith('/trainee') && role != 'trainee') {
        return roleHome;
      }
      if (location == AppRoutes.editPersonalData) {
        return AppRoutes.profile;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (_, __) => const SplashPage(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (_, __) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, __) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (context, state) {
          final authState = ref.read(authNotifierProvider);
          final extra = state.extra;
          final extraMandatory =
              extra is Map<String, dynamic> && extra['isMandatory'] == true;
          final queryMandatory =
              state.uri.queryParameters['mandatory'] == 'true';
          return ResetPasswordPage(
            isMandatory: authState.mustChangePassword ||
                queryMandatory ||
                extraMandatory,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (_, __) => const HomeRoleGatePage(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, __) => const SettingsPage(),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (_, __) => const ProfilePage(),
      ),
      GoRoute(
        path: AppRoutes.changePassword,
        builder: (_, __) => const ChangePasswordPage(),
      ),
      GoRoute(
        path: AppRoutes.editPersonalData,
        redirect: (_, __) => AppRoutes.profile,
      ),
      GoRoute(
        path: AppRoutes.ownerChatDetail,
        builder: (_, state) => ChatConversationPage(
          role: 'owner',
          conversationId: state.pathParameters['conversationId'] ?? '',
          initialConversation: state.extra is ChatConversation
              ? state.extra as ChatConversation
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.trainerChatDetail,
        builder: (_, state) => ChatConversationPage(
          role: 'trainer',
          conversationId: state.pathParameters['conversationId'] ?? '',
          initialConversation: state.extra is ChatConversation
              ? state.extra as ChatConversation
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.traineeChatDetail,
        builder: (_, state) => ChatConversationPage(
          role: 'trainee',
          conversationId: state.pathParameters['conversationId'] ?? '',
          initialConversation: state.extra is ChatConversation
              ? state.extra as ChatConversation
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.exerciseList,
        builder: (_, state) => ExerciseListPage(
          muscleGroup: state.extra as String?,
        ),
      ),
      GoRoute(
        path: AppRoutes.exerciseDetail,
        builder: (_, state) {
          final id = state.extra;
          if (id is! String || id.isEmpty) {
            return const Scaffold(
              body: Center(
                child: Text('Route not found: /exercises/detail'),
              ),
            );
          }
          return ExerciseDetailPage(exerciseId: id);
        },
      ),

      // ── Owner Stateful Shell (4 tabs: Overview, People, Subscriptions, Chat)
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => RoleAppShell(
          navigationShell: navigationShell,
          tabs: ownerTabs,
          currentPath: state.uri.path,
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.ownerOverview,
                builder: (context, _) => Consumer(
                  builder: (context, ref, _) {
                    final profile = ref.watch(currentProfileProvider).valueOrNull;
                    final displayName =
                        displayNameFromProfile(profile, context.l10n);
                    return OwnerOverviewPage(
                      displayName: displayName,
                      onReviewSubscriptions: () =>
                          context.go(AppRoutes.ownerSubscriptions),
                      onSelect: (index) {
                        if (index == 1) {
                          ref.read(ownerPeopleSegmentProvider.notifier).state =
                              'trainer';
                          context.go(AppRoutes.ownerPeople);
                        } else if (index == 2) {
                          ref.read(ownerPeopleSegmentProvider.notifier).state =
                              'trainee';
                          context.go(AppRoutes.ownerPeople);
                        } else if (index == 3) {
                          context.go(AppRoutes.ownerChat);
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.ownerPeople,
                builder: (_, __) => const OwnerPeopleShellTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.ownerSubscriptions,
                builder: (_, __) => const OwnerSubscriptionsShellTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.ownerChat,
                builder: (_, __) => const ChatPage(role: 'owner'),
              ),
            ],
          ),
        ],
      ),

      GoRoute(
        path: AppRoutes.trainerPlans,
        redirect: (_, __) => AppRoutes.trainerTrainees,
      ),
      // ── Trainer Stateful Shell (4 tabs: Today, Trainees, Reports, Chat)
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => RoleAppShell(
          navigationShell: navigationShell,
          tabs: trainerTabs,
          currentPath: state.uri.path,
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.trainerToday,
                builder: (context, _) => Consumer(
                  builder: (context, ref, _) {
                    final profile = ref.watch(currentProfileProvider).valueOrNull;
                    final displayName =
                        displayNameFromProfile(profile, context.l10n);
                    return TrainerTodayPage(
                      displayName: displayName,
                      onOpenTrainees: () =>
                          context.go(AppRoutes.trainerTrainees),
                      onOpenChat: () => context.go(AppRoutes.trainerChat),
                    );
                  },
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.trainerTrainees,
                builder: (_, __) => const RoleBranchRootScaffold(
                  titleKey: 'Trainees',
                  body: PeoplePage(
                    viewerRole: 'trainer',
                    personRole: 'trainee',
                  ),
                ),
                routes: [
                  GoRoute(
                    path: ':traineeId',
                    builder: (_, state) {
                      final traineeId = Uri.decodeComponent(
                        state.pathParameters['traineeId'] ?? '',
                      );
                      final extra = state.extra;
                      return TrainerTraineeRoutePage(
                        traineeId: traineeId,
                        initialTrainee:
                            extra is Map<String, dynamic> ? extra : null,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.trainerReports,
                builder: (_, __) => const TrainerPerformancePage(),
              ),
              GoRoute(
                path: AppRoutes.trainerProgressPhotos,
                builder: (_, __) => const TrainerProgressPhotosPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.trainerChat,
                builder: (_, __) => const ChatPage(role: 'trainer'),
              ),
            ],
          ),
        ],
      ),

      // ── Trainee Stateful Shell (5 tabs: Home, Workout, Nutrition, Progress, Chat)
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => RoleAppShell(
          navigationShell: navigationShell,
          tabs: traineeTabs,
          currentPath: state.uri.path,
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.traineeHome,
                builder: (_, __) => const TraineeFoundationPage(section: 0),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.traineeWorkout,
                builder: (_, __) => const TraineeFoundationPage(section: 1),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.traineeNutrition,
                builder: (_, __) => const TraineeFoundationPage(section: 2),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.traineeProgress,
                builder: (_, __) => const TraineeProgressPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.traineeChat,
                builder: (_, __) => const ChatPage(role: 'trainee'),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
