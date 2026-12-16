import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/chat/data/chat_repository.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_conversation_page.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_page.dart';
import 'package:gym_genie/features/chat/presentation/widgets/chat_detail_view.dart';
import 'package:gym_genie/features/chat/presentation/widgets/chat_list_view.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 16, 15, 0);

  group('Chat responsive breakpoint & layout polish', () {
    testWidgets(
      'compact (<700px) shows full-width list only without empty detail pane, wide (>=700px) shows both',
      (tester) async {
        final repo = _ResponsiveFakeChatRepository(fixedNow);

        // 1. Compact phone width (390px)
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapWithAppBar(
            repository: repo,
            locale: const Locale('ar'),
            appBarTitle: 'المحادثات',
            child: ChatPage(role: 'trainee', nowOverride: fixedNow),
          ),
        );
        await tester.pumpAndSettle();

        // No duplicated "المحادثات" title: appears once in AppBar only.
        expect(find.text('المحادثات'), findsOneWidget);

        // Compact shows list only — NEVER shows the wide placeholder.
        expect(find.byType(ChatListView), findsOneWidget);
        expect(find.byKey(const ValueKey('chat-wide-empty')), findsNothing);
        expect(find.text('اختر محادثة لعرض الرسائل.'), findsNothing);

        // List fills full compact width (390px).
        final compactListBox = tester.getSize(find.byType(ChatListView));
        expect(compactListBox.width, closeTo(390, 1));

        // Deleted last message uses subdued italic text + block icon.
        expect(find.byIcon(Icons.block_rounded), findsOneWidget);
        expect(find.text('تم حذف هذه الرسالة'), findsOneWidget);

        // Smart timestamp: yesterday displays localized "أمس".
        expect(find.text('أمس'), findsOneWidget);

        // 2. Wide desktop width (1200px)
        tester.view.physicalSize = const Size(1200, 800);
        await tester.pumpAndSettle();

        expect(find.byType(ChatListView), findsOneWidget);
        expect(find.byKey(const ValueKey('chat-wide-empty')), findsOneWidget);
        expect(find.text('اختر محادثة لعرض الرسائل.'), findsOneWidget);

        // Wide list stays at a sensible fixed width (360px at 1200px).
        final wideListBox = tester.getSize(find.byType(ChatListView));
        expect(wideListBox.width, closeTo(360, 1));

        // Tapping a conversation opens it in the right pane side by side.
        await tester.tap(find.text('Coach Rami'));
        await tester.pumpAndSettle();
        expect(find.byType(ChatDetailView), findsOneWidget);
        expect(find.byType(ChatListView), findsOneWidget);
        expect(find.text('Great session today'), findsWidgets);

        await tester.pumpWidget(const SizedBox.shrink());
        await repo.dispose();
      },
    );

    testWidgets(
      'compact GoRouter push hides bottom nav, preserves scroll position on back, and supports deep link refresh',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repo = _ResponsiveFakeChatRepository(fixedNow, extraCount: 18);
        final router = GoRouter(
          initialLocation: AppRoutes.traineeChat,
          routes: [
            ShellRoute(
              builder: (_, __, child) => Scaffold(
                appBar: AppBar(title: const Text('Chat')),
                body: child,
                bottomNavigationBar: NavigationBar(
                  selectedIndex: 0,
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.chat_bubble_outline),
                      label: 'Chat',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      label: 'Home',
                    ),
                  ],
                ),
              ),
              routes: [
                GoRoute(
                  path: AppRoutes.traineeChat,
                  builder: (_, __) =>
                      ChatPage(role: 'trainee', nowOverride: fixedNow),
                ),
              ],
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
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              chatRepositoryProvider.overrideWithValue(repo),
              chatCurrentUserIdProvider.overrideWithValue('current-user'),
            ],
            child: MaterialApp.router(
              locale: const Locale('en'),
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Bottom nav is visible on the list screen.
        expect(find.byType(NavigationBar), findsOneWidget);

        // Scroll the conversation list down before opening a conversation.
        final scrollableFinder = find.byType(Scrollable).first;
        await tester.drag(scrollableFinder, const Offset(0, -320));
        await tester.pumpAndSettle();
        final scrollOffsetBeforePush =
            tester.state<ScrollableState>(scrollableFinder).position.pixels;
        expect(scrollOffsetBeforePush, greaterThan(100));

        // Tap a visible conversation -> pushes full-screen detail route.
        await tester.tap(find.text('Member 8'));
        await tester.pumpAndSettle();

        expect(find.byType(ChatConversationPage), findsOneWidget);
        // Bottom nav is hidden on full-screen detail route.
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byTooltip('Back to conversations'), findsOneWidget);

        // Tap back -> returns to list with scroll position preserved!
        await tester.tap(find.byTooltip('Back to conversations'));
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsOneWidget);
        final scrollOffsetAfterPop =
            tester.state<ScrollableState>(scrollableFinder).position.pixels;
        expect(scrollOffsetAfterPop, closeTo(scrollOffsetBeforePush, 2));

        // Deep link / browser refresh directly onto /trainee/chat/conv-1 (no extra).
        router.go(AppRoutes.chatDetailForRole('trainee', 'conv-1'));
        await tester.pumpAndSettle();

        expect(find.byType(ChatConversationPage), findsOneWidget);
        expect(find.text('Coach Rami'), findsOneWidget);
        expect(find.text('Great session today'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await repo.dispose();
      },
    );

    testWidgets(
      'renders cleanly at 320px with 1.3x text scale in Arabic RTL dark mode without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 680);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repo = _ResponsiveFakeChatRepository(fixedNow);
        await tester.pumpWidget(
          _wrapWithAppBar(
            repository: repo,
            locale: const Locale('ar'),
            themeMode: ThemeMode.dark,
            textScale: 1.3,
            appBarTitle: 'المحادثات',
            child: ChatPage(role: 'owner', nowOverride: fixedNow),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('المحادثات'), findsOneWidget);

        await tester.tap(find.text('Coach Rami'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(ChatConversationPage), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await repo.dispose();
      },
    );
  });
}

Widget _wrapWithAppBar({
  required ChatRepository repository,
  required Locale locale,
  required String appBarTitle,
  required Widget child,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      chatRepositoryProvider.overrideWithValue(repository),
      chatCurrentUserIdProvider.overrideWithValue('current-user'),
    ],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.lightThemeFor(locale),
      darkTheme: AppTheme.darkThemeFor(locale),
      themeMode: themeMode,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: inner!,
      ),
      home: Scaffold(
        appBar: AppBar(title: Text(appBarTitle)),
        body: child,
      ),
    ),
  );
}

class _ResponsiveFakeChatRepository implements ChatRepository {
  _ResponsiveFakeChatRepository(this.now, {int extraCount = 0}) {
    _conversations = [
      ChatConversation(
        id: 'conv-1',
        type: 'direct',
        createdAt: now.subtract(const Duration(days: 5)),
        updatedAt: now.subtract(const Duration(minutes: 15)),
        unreadCount: 2,
        lastMessage: ChatMessage(
          id: 'm-1',
          conversationId: 'conv-1',
          senderId: 'other-1',
          content: 'Great session today',
          createdAt: now.subtract(const Duration(minutes: 15)),
        ),
        members: const [
          ChatMember(userId: 'current-user'),
          ChatMember(
            userId: 'other-1',
            profile: ChatProfile(
              id: 'other-1',
              fullName: 'Coach Rami',
              role: 'trainer',
            ),
          ),
        ],
      ),
      ChatConversation(
        id: 'conv-2',
        type: 'direct',
        createdAt: now.subtract(const Duration(days: 10)),
        updatedAt: now.subtract(const Duration(days: 1)),
        lastMessage: ChatMessage(
          id: 'm-2',
          conversationId: 'conv-2',
          senderId: 'other-2',
          content: '',
          createdAt: now.subtract(const Duration(days: 1)),
          isDeletedForAll: true,
        ),
        members: const [
          ChatMember(userId: 'current-user'),
          ChatMember(
            userId: 'other-2',
            profile: ChatProfile(
              id: 'other-2',
              fullName: 'Sara Ali',
              role: 'trainee',
            ),
          ),
        ],
      ),
      for (var i = 3; i < 3 + extraCount; i++)
        ChatConversation(
          id: 'conv-$i',
          type: 'direct',
          createdAt: now.subtract(Duration(days: i + 2)),
          updatedAt: now.subtract(Duration(days: i + 2)),
          lastMessage: ChatMessage(
            id: 'm-$i',
            conversationId: 'conv-$i',
            senderId: 'other-$i',
            content: 'Preview message $i',
            createdAt: now.subtract(Duration(days: i + 2)),
          ),
          members: [
            const ChatMember(userId: 'current-user'),
            ChatMember(
              userId: 'other-$i',
              profile: ChatProfile(
                id: 'other-$i',
                fullName: 'Member $i',
                role: 'trainee',
              ),
            ),
          ],
        ),
    ];
  }

  final DateTime now;
  late final List<ChatConversation> _conversations;
  final _events = StreamController<ChatMessage>.broadcast();

  @override
  Future<List<ChatConversation>> loadConversations() async => _conversations;

  @override
  Future<List<ChatContact>> loadContacts() async => const [];

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    final conv = _conversations.firstWhere((c) => c.id == conversationId);
    if (conv.lastMessage != null) return [conv.lastMessage!];
    return const [];
  }

  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async =>
      _conversations.first;

  @override
  Future<ChatConversation> createGroupConversation(
    String name,
    List<String> memberIds,
  ) async =>
      _conversations.first;

  @override
  Future<ChatMessage> sendMessage(
    String conversationId,
    String content,
  ) async =>
      ChatMessage(
        id: 'sent-1',
        conversationId: conversationId,
        senderId: 'current-user',
        content: content,
        createdAt: now,
      );

  @override
  Future<void> deleteMessageForMe(String messageId) async {}
  @override
  Future<void> deleteMessageForEveryone(String messageId) async {}
  @override
  Future<void> deleteConversation(String conversationId) async {}
  @override
  Future<ChatBlockStatus> loadBlockStatus(String otherUserId) async =>
      const ChatBlockStatus();
  @override
  Future<void> blockUser(String otherUserId) async {}
  @override
  Future<void> unblockUser(String otherUserId) async {}
  @override
  Future<void> markRead(String conversationId) async {}
  @override
  Stream<ChatMessage> watchMessages(
    String conversationId, {
    void Function()? onResubscribed,
  }) =>
      _events.stream;
  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) =>
      const Stream.empty();

  Future<void> dispose() => _events.close();
}
