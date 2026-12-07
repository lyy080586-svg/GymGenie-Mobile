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
  test('message serialization preserves backend IDs and UTC timestamp', () {
    final original = ChatMessage(
      id: 'message-1',
      conversationId: 'conversation-1',
      senderId: 'sender-1',
      content: 'Hello',
      createdAt: DateTime.utc(2026, 11, 2, 12),
    );
    final decoded = ChatMessage.fromJson(original.toJson());
    expect(decoded.id, 'message-1');
    expect(decoded.conversationId, 'conversation-1');
    expect(decoded.senderId, 'sender-1');
    expect(decoded.content, 'Hello');
    expect(decoded.createdAt.toUtc(), DateTime.utc(2026, 11, 2, 12));
  });

  test('deleted messages never deserialize their original content', () {
    final message = ChatMessage.fromJson({
      'id': 'message-1',
      'conversation_id': 'conversation-1',
      'sender_id': 'sender-1',
      'content': 'private original text',
      'created_at': '2026-11-02T12:00:00Z',
      'is_deleted_for_all': true,
    });
    expect(message.content, isEmpty);
    expect(message.isDeletedForAll, isTrue);
    expect(message.toJson()['content'], isEmpty);
  });

  testWidgets('Owner chat loads a member conversation and history',
      (tester) async {
    final repository = _FakeChatRepository();
    await tester.pumpWidget(_harness(repository, const Locale('en'), 'owner'));
    await tester.pumpAndSettle();
    expect(find.text('Trainer Ada'), findsOneWidget);
    await tester.tap(find.text('Trainer Ada').first);
    await tester.pumpAndSettle();
    expect(find.text('Earlier message'), findsOneWidget);
    expect(repository.loadedConversationId, 'conversation-1');
    repository.emitDeleteForMe('message-1');
    await tester.pumpAndSettle();
    expect(find.text('Earlier message'), findsNothing);
    expect(find.text('My message'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(repository.cancelledStreams, 1);
    await repository.dispose();
  });

  testWidgets(
      'Trainer chat sends once, deduplicates realtime, and supports Arabic RTL',
      (tester) async {
    final repository = _FakeChatRepository();
    await tester
        .pumpWidget(_harness(repository, const Locale('ar'), 'trainer'));
    await tester.pumpAndSettle();
    expect(Directionality.of(tester.element(find.text('Trainer Ada'))),
        TextDirection.rtl);
    await tester.tap(find.text('Trainer Ada').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'New reply');
    await tester.tap(find.byTooltip('إرسال الرسالة'));
    await tester.pumpAndSettle();
    expect(repository.sentContent, 'New reply');
    expect(repository.sentConversationId, 'conversation-1');
    expect(repository.sentMessage!.senderId, 'current-user');
    expect(find.text('New reply'), findsNWidgets(2));
    repository.emit(repository.sentMessage!);
    await tester.pumpAndSettle();
    expect(find.text('New reply'), findsNWidgets(2));
    final incoming = ChatMessage(
      id: 'message-3',
      conversationId: 'conversation-1',
      senderId: 'other-user',
      content: 'Realtime reply',
      createdAt: DateTime.utc(2026, 11, 2, 13),
    );
    repository.emit(incoming);
    await tester.pumpAndSettle();
    repository.emit(incoming);
    await tester.pumpAndSettle();
    expect(find.text('Realtime reply'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });

}

Widget _harness(_FakeChatRepository repository, Locale locale, String role) =>
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        chatRepositoryProvider.overrideWithValue(repository),
        chatCurrentUserIdProvider.overrideWithValue('current-user'),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.light,
        home: Scaffold(body: ChatPage(role: role)),
      ),
    );

class _FakeChatRepository implements ChatRepository {
  final conversation = ChatConversation(
    id: 'conversation-1',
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
  final earlier = ChatMessage(
    id: 'message-1',
    conversationId: 'conversation-1',
    senderId: 'other-user',
    content: 'Earlier message',
    createdAt: DateTime.utc(2026, 11, 2, 10),
  );
  final mine = ChatMessage(
    id: 'message-own',
    conversationId: 'conversation-1',
    senderId: 'current-user',
    content: 'My message',
    createdAt: DateTime.utc(2026, 11, 2, 11),
  );
  late final StreamController<ChatMessage> _events =
      StreamController<ChatMessage>.broadcast(
          onCancel: () => cancelledStreams++);
  final _deleteForMeEvents = StreamController<String>.broadcast();
  bool failConversationLoad = false;
  int cancelledStreams = 0;
  String? loadedConversationId;
  String? sentContent;
  String? sentConversationId;
  ChatMessage? sentMessage;
  String? deletedForEveryone;

  void emit(ChatMessage message) => _events.add(message);
  void emitDeleteForMe(String messageId) => _deleteForMeEvents.add(messageId);

  @override
  Future<List<ChatConversation>> loadConversations() async {
    if (failConversationLoad) throw StateError('offline');
    return [conversation];
  }

  @override
  Future<List<ChatContact>> loadContacts() async => const [
        ChatContact(
          profile: ChatProfile(
              id: 'other-user', fullName: 'Trainer Ada', role: 'trainer'),
        ),
      ];

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    loadedConversationId = conversationId;
    return [earlier, mine];
  }

  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async =>
      conversation;

  @override
  Future<ChatConversation> createGroupConversation(
          String name, List<String> memberIds) async =>
      conversation;

  @override
  Future<ChatMessage> sendMessage(String conversationId, String content) async {
    sentContent = content;
    sentConversationId = conversationId;
    sentMessage = ChatMessage(
      id: 'message-2',
      conversationId: conversationId,
      senderId: 'current-user',
      content: content,
      createdAt: DateTime.utc(2026, 11, 2, 12),
    );
    return sentMessage!;
  }

  @override
  Future<void> deleteMessageForMe(String messageId) async {}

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
      _events.stream;

  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) =>
      _deleteForMeEvents.stream;

  Future<void> dispose() async {
    await _events.close();
    await _deleteForMeEvents.close();
  }
}
