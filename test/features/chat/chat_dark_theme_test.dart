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
  testWidgets('chat message history renders under the dark theme',
      (tester) async {
    final repository = _DarkChatRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chatRepositoryProvider.overrideWithValue(repository),
          chatCurrentUserIdProvider.overrideWithValue('owner-1'),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const Scaffold(body: ChatPage(role: 'owner')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Trainer Ada'), findsOneWidget);
    await tester.tap(find.text('Trainer Ada'));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(Theme.of(tester.element(find.text('Hello'))).brightness,
        Brightness.dark);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _DarkChatRepository implements ChatRepository {
  final _conversation = ChatConversation(
    id: 'conversation-1',
    type: 'direct',
    createdAt: DateTime.utc(2026, 11, 1),
    updatedAt: DateTime.utc(2026, 11, 2),
    members: const [
      ChatMember(userId: 'owner-1'),
      ChatMember(
        userId: 'trainer-1',
        profile: ChatProfile(
            id: 'trainer-1', fullName: 'Trainer Ada', role: 'trainer'),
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
          id: 'message-1',
          conversationId: conversationId,
          senderId: 'trainer-1',
          content: 'Hello',
          createdAt: DateTime.utc(2026, 11, 2),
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
  Future<ChatMessage> sendMessage(
          String conversationId, String content) async =>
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
      const Stream.empty();
  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) =>
      const Stream.empty();
}
