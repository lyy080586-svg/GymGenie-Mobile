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
  testWidgets('conversation load failure is visible and can be retried',
      (tester) async {
    final repository = _FailingChatRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chatRepositoryProvider.overrideWithValue(repository),
          chatCurrentUserIdProvider.overrideWithValue('user-1'),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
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
    expect(find.text('Chat could not be loaded.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    repository.fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No conversations yet.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _FailingChatRepository implements ChatRepository {
  bool fail = true;

  @override
  Future<List<ChatConversation>> loadConversations() async {
    if (fail) throw StateError('test offline');
    return const [];
  }

  @override
  Future<List<ChatContact>> loadContacts() async => const [];

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async =>
      const [];

  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async =>
      throw UnimplementedError();

  @override
  Future<ChatConversation> createGroupConversation(
          String name, List<String> memberIds) async =>
      throw UnimplementedError();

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
