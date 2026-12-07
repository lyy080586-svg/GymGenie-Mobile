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
  testWidgets('trainee can leave a group but cannot create or rename it',
      (tester) async {
    final repository = _TraineeGroupRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        chatRepositoryProvider.overrideWithValue(repository),
        chatCurrentUserIdProvider.overrideWithValue('trainee-id'),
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
        home: const Scaffold(body: ChatPage(role: 'trainee')),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byTooltip('New group conversation'), findsNothing);
    expect(find.text('Morning team'), findsOneWidget);
    await tester.tap(find.text('Morning team'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Chat options').last);
    await tester.pumpAndSettle();
    expect(find.text('Leave group'), findsOneWidget);
    expect(find.text('Rename group'), findsNothing);
    await tester.tap(find.text('Leave group'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Leave group'));
    await tester.pump();
    await tester.pump();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pumpAndSettle();

    expect(repository.memberPresent, isFalse);
    expect(repository.conversation.name, 'Morning team');
    expect(find.text('Morning team'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });
}

class _TraineeGroupRepository
    implements ChatRepository, ChatGroupManagementRepository {
  final _messages = StreamController<ChatMessage>.broadcast();
  final _changes = StreamController<void>.broadcast();
  bool memberPresent = true;

  final conversation = ChatConversation(
    id: 'group-1',
    type: 'group',
    name: 'Morning team',
    createdBy: 'owner-id',
    createdAt: DateTime.utc(2026, 11, 2),
    updatedAt: DateTime.utc(2026, 11, 2),
    members: const [
      ChatMember(userId: 'owner-id'),
      ChatMember(userId: 'trainee-id'),
    ],
  );

  @override
  Future<List<ChatConversation>> loadConversations() async =>
      memberPresent ? [conversation] : const [];

  @override
  Future<List<ChatContact>> loadContacts() async => const [];

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async => [];

  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async =>
      throw UnimplementedError();

  @override
  Future<ChatConversation> createGroupConversation(
          String name, List<String> memberIds) async =>
      throw UnimplementedError();

  @override
  Future<String> renameGroupConversation(
          ChatConversation conversation, String newName) async =>
      throw UnimplementedError();

  @override
  Future<void> leaveGroup(String conversationId) async {
    memberPresent = false;
    _changes.add(null);
  }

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
      _messages.stream;

  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) =>
      const Stream.empty();

  @override
  Stream<void> watchConversationChanges() => _changes.stream;

  Future<void> dispose() async {
    await _messages.close();
    await _changes.close();
  }
}
