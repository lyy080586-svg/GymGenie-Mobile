import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/chat/data/chat_repository.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

void main() {
  testWidgets(
    'ChatPage renders conversation list and navigates cleanly on 360px phone screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repository = _CompactFakeChatRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chatRepositoryProvider.overrideWithValue(repository),
            chatCurrentUserIdProvider.overrideWithValue('current-user'),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: ThemeData.light().copyWith(
              extensions: const <ThemeExtension<dynamic>>[AppTheme.lightTokens],
            ),
            home: const Scaffold(body: ChatPage(role: 'owner')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Must render conversation list without infinite-width RenderFlex crash.
      expect(tester.takeException(), isNull);
      expect(find.text('Conversations'), findsOneWidget);
      expect(find.text('Trainer Ada'), findsOneWidget);

      // Tap conversation -> switches to thread pane with back button.
      await tester.tap(find.text('Trainer Ada'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Back to conversations'), findsOneWidget);
      expect(find.text('Hello from phone'), findsOneWidget);

      // Tap back -> returns to conversation list without layout crash.
      await tester.tap(find.byTooltip('Back to conversations'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Conversations'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await repository.dispose();
    },
  );
}

class _CompactFakeChatRepository implements ChatRepository {
  final _events = StreamController<ChatMessage>.broadcast();

  final _conversation = ChatConversation(
    id: 'conv-1',
    type: 'direct',
    createdAt: DateTime.utc(2026, 11, 1),
    updatedAt: DateTime.utc(2026, 11, 2),
    members: const [
      ChatMember(userId: 'current-user'),
      ChatMember(
        userId: 'other-user',
        profile: ChatProfile(
          id: 'other-user',
          fullName: 'Trainer Ada',
          role: 'trainer',
        ),
      ),
    ],
  );

  @override
  Future<List<ChatConversation>> loadConversations() async => [_conversation];

  @override
  Future<List<ChatContact>> loadContacts() async => const [];

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async => [
        ChatMessage(
          id: 'msg-1',
          conversationId: conversationId,
          senderId: 'other-user',
          content: 'Hello from phone',
          createdAt: DateTime.utc(2026, 11, 2, 10),
        ),
      ];

  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async =>
      _conversation;

  @override
  Future<ChatConversation> createGroupConversation(
          String name, List<String> memberIds) async =>
      _conversation;

  @override
  Future<ChatMessage> sendMessage(String conversationId, String content) async =>
      throw UnimplementedError();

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
  Stream<ChatMessage> watchMessages(String conversationId,
          {void Function()? onResubscribed}) =>
      _events.stream;

  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) =>
      const Stream.empty();

  Future<void> dispose() => _events.close();
}
