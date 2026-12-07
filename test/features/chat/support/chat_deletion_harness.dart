import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/chat/data/chat_repository.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

Widget buildChatDeletionApp(ChatDeletionRepository repository, String role) =>
    ProviderScope(
      key: UniqueKey(),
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
        home: Scaffold(body: ChatPage(role: role)),
      ),
    );

class ChatDeletionRepository implements ChatRepository {
  ChatDeletionRepository({this.callerRole = 'owner'});

  final String callerRole;
  late final conversation = ChatConversation(
    id: 'conversation-1',
    type: 'direct',
    createdAt: DateTime.utc(2026, 11, 1),
    updatedAt: DateTime.utc(2026, 11, 2),
    members: [
      ChatMember(userId: 'current-user'),
      ChatMember(
        userId: 'other-user',
        profile: ChatProfile(
          id: 'other-user',
          fullName: callerRole == 'trainer' ? 'Gym Owner' : 'Trainer Ada',
          role: callerRole == 'trainer' ? 'owner' : 'trainer',
          avatarUrl: 'https://example.test/contact.png',
        ),
      ),
    ],
  );
  final message = ChatMessage(
    id: 'message-own',
    conversationId: 'conversation-1',
    senderId: 'current-user',
    content: 'My message',
    createdAt: DateTime.utc(2026, 11, 2, 11),
  );
  final otherMessage = ChatMessage(
    id: 'message-other',
    conversationId: 'conversation-1',
    senderId: 'other-user',
    content: 'Their message',
    createdAt: DateTime.utc(2026, 11, 2, 10),
  );
  final events = StreamController<ChatMessage>.broadcast();
  final deletedForMe = <String>{};
  String? deletedForEveryone;

  @override
  Future<List<ChatConversation>> loadConversations() async => [conversation];
  @override
  Future<List<ChatContact>> loadContacts() async => const [];
  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async => [
        otherMessage,
        if (!deletedForMe.contains(message.id)) message,
      ];
  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async =>
      conversation;
  @override
  Future<ChatConversation> createGroupConversation(
          String name, List<String> memberIds) async =>
      conversation;
  @override
  Future<ChatMessage> sendMessage(
          String conversationId, String content) async =>
      throw UnimplementedError();
  @override
  Future<void> deleteMessageForMe(String messageId) async {
    deletedForMe.add(messageId);
  }

  @override
  Future<void> deleteMessageForEveryone(String messageId) async {
    deletedForEveryone = messageId;
  }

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
      events.stream;
  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) =>
      const Stream.empty();

  Future<void> dispose() => events.close();
}
