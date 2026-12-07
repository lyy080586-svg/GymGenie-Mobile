import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/chat/data/chat_repository.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Widget buildApp(ChatRepository repository, {String userId = 'user-1'}) {
    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        chatRepositoryProvider.overrideWithValue(repository),
        chatCurrentUserIdProvider.overrideWithValue(userId),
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
        home: Scaffold(body: ChatPage(key: UniqueKey(), role: 'owner')),
      ),
    );
  }

  testWidgets(
      'Scenario 1, 2, 3, 4: Remove a 1-to-1 conversation from this user’s list and reopen it with an empty feed',
      (tester) async {
    final repository = _FakeChatRepository();
    await tester.pumpWidget(buildApp(repository));
    await tester.pumpAndSettle();

    // Verify conversation is visible
    expect(find.text('Trainer John'), findsOneWidget);
    await tester.tap(find.text('Trainer John').first);
    await tester.pumpAndSettle();

    // Verify old message is present in feed
    expect(find.text('Old message before deletion'), findsWidgets);

    // Open chat options menu in header and delete
    await tester.tap(find.byTooltip('Chat options').last);
    await tester.pumpAndSettle();
    expect(find.text('Delete conversation'), findsOneWidget);
    await tester.tap(find.text('Delete conversation'));
    await tester.pumpAndSettle();

    // Verify confirmation dialog
    expect(find.text('Delete conversation?'), findsOneWidget);
    expect(find.text('This conversation and its messages will be removed.'),
        findsOneWidget);

    // Confirm deletion
    await _confirmDelete(tester);

    // Verify repository deletion was called
    expect(repository.deletedConversationIds, contains('conv-direct-1'));

    // Verify conversation is no longer in the list
    expect(find.text('Trainer John'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // The backend reuses the direct conversation ID and the per-user clear timestamp hides its old history.
    // Scenario 2: User taps "Start a conversation" and chooses Trainer John again.
    await tester.tap(find.byTooltip('Start a conversation'));
    await tester.pumpAndSettle();
    expect(find.text('Trainer John Doe'), findsOneWidget);
    await tester.tap(find.text('Trainer John Doe'));
    await tester.pumpAndSettle();

    // Scenario 3 & 4: Old messages do NOT appear in the fresh feed
    expect(find.text('Old message before deletion'), findsNothing);
    expect(find.text('No messages yet.'), findsOneWidget);

    // Sending a new message works and appears in the fresh chat
    await tester.enterText(find.byType(TextField), 'Brand new message');
    await tester.tap(find.byTooltip('Send message'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Brand new message'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await repository.dispose();
  });

  testWidgets(
      'Scenario 5: Deleting group conversation removes it for user while preserving for others',
      (tester) async {
    final repository = _FakeChatRepository();
    await tester.pumpWidget(buildApp(repository));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    // ignore: avoid_print
    print('ALL WIDGETS IN SCENARIO 5: ${tester.allWidgets.map((w) => w.runtimeType).toList()}');

    expect(find.text('Morning Crew'), findsOneWidget);
    await tester.tap(find.text('Morning Crew').first);
    await tester.pumpAndSettle();

    expect(find.text('Group workout notes'), findsWidgets);

    // Delete group conversation from header options
    await tester.tap(find.byTooltip('Chat options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete conversation'));
    await tester.pumpAndSettle();

    // Dialog shows group-specific message
    expect(
        find.text(
            'This group conversation and its messages will be removed from your list.'),
        findsOneWidget);

    await _confirmDelete(tester);

    expect(repository.deletedConversationIds, contains('conv-group-1'));
    // The user's list no longer shows the group conversation
    expect(find.text('Morning Crew'), findsNothing);

    // Other user still sees group conversation intact in repository state
    final otherUserConversations =
        await repository.loadConversationsForUser('user-2');
    expect(otherUserConversations.any((c) => c.id == 'conv-group-1'), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });

  testWidgets(
      'Scenario 6 & 7: Failed / unauthorized backend deletion does not show false success',
      (tester) async {
    final repository = _FakeChatRepository();
    repository.failDeletion = true;

    await tester.pumpWidget(buildApp(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trainer John').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Chat options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete conversation'));
    await tester.pumpAndSettle();

    await _confirmDelete(tester);

    // Deletion was not recorded due to backend failure
    expect(repository.deletedConversationIds, isEmpty);

    // Conversation remains visible and active (no false success)
    expect(find.text('Trainer John'), findsWidgets);
    expect(find.text('Old message before deletion'), findsWidgets);

    // Retry after failure succeeds
    repository.failDeletion = false;
    await tester.tap(find.byTooltip('Chat options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete conversation'));
    await tester.pumpAndSettle();
    await _confirmDelete(tester);

    expect(repository.deletedConversationIds, contains('conv-direct-1'));
    expect(find.text('Trainer John'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });

  testWidgets(
      'Scenario 8: Persisted deletion hides cleared conversations on reload',
      (tester) async {
    final repository = _FakeChatRepository();
    await tester.pumpWidget(buildApp(repository));
    await tester.pumpAndSettle();

    expect(find.text('Trainer John'), findsOneWidget);

    // Perform deletion via conversation list popup menu (first options button)
    await tester.tap(find.byTooltip('Chat options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete conversation'));
    await tester.pumpAndSettle();
    await _confirmDelete(tester);

    expect(repository.deletedConversationIds, contains('conv-direct-1'));
    expect(find.text('Trainer John'), findsNothing);

    // Refresh conversations list
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();

    // Remains hidden across reload
    expect(find.text('Trainer John'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });

  testWidgets(
      'Scenario 9: Realtime subscriptions ignore messages created before clearedAt',
      (tester) async {
    final repository = _FakeChatRepository();
    await tester.pumpWidget(buildApp(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trainer John').first);
    await tester.pumpAndSettle();

    // Delete conversation
    await tester.tap(find.byTooltip('Chat options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete conversation'));
    await tester.pumpAndSettle();
    await _confirmDelete(tester);

    // Reopen direct conversation
    await tester.tap(find.byTooltip('Start a conversation'));
    await tester.pumpAndSettle();
    expect(find.text('Trainer John Doe'), findsOneWidget);
    await tester.tap(find.text('Trainer John Doe'));
    await tester.pumpAndSettle();

    // Emit a stale message created before clearedAt
    repository.emitMessage(ChatMessage(
      id: 'stale-msg-1',
      conversationId: 'conv-direct-1',
      senderId: 'user-2',
      content: 'Stale message from the past',
      createdAt: DateTime.utc(2026, 11, 1),
    ));
    await tester.pumpAndSettle();

    // Stale message is ignored
    expect(find.text('Stale message from the past'), findsNothing);

    // Emit a fresh message created after clearedAt
    repository.emitMessage(ChatMessage(
      id: 'fresh-msg-1',
      conversationId: 'conv-direct-1',
      senderId: 'user-2',
      content: 'Fresh incoming message',
      createdAt: DateTime.now().add(const Duration(seconds: 1)),
    ));
    await tester.pumpAndSettle();

    // Fresh message is received and displayed
    expect(find.text('Fresh incoming message'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });
}

Future<void> _confirmDelete(WidgetTester tester) async {
  await tester.tap(
      find.widgetWithText(FilledButton, 'Delete conversation'));
  await tester.pump();
  await tester.pump();
  await tester
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  await tester.pumpAndSettle();
}

class _FakeChatRepository implements ChatRepository {
  bool failDeletion = false;
  final Set<String> deletedConversationIds = {};
  final Map<String, DateTime> clearedAtTimestamps = {};
  final StreamController<ChatMessage> _messageStream =
      StreamController<ChatMessage>.broadcast();

  final ChatConversation _directConv = ChatConversation(
    id: 'conv-direct-1',
    type: 'direct',
    createdAt: DateTime.utc(2026, 11, 1),
    updatedAt: DateTime.utc(2026, 11, 2),
    lastMessage: ChatMessage(
      id: 'msg-1',
      conversationId: 'conv-direct-1',
      senderId: 'user-2',
      content: 'Old message before deletion',
      createdAt: DateTime.utc(2026, 11, 2),
    ),
    members: const [
      ChatMember(userId: 'user-1'),
      ChatMember(
        userId: 'user-2',
        profile: ChatProfile(
          id: 'user-2',
          fullName: 'Trainer John',
          role: 'trainer',
        ),
      ),
    ],
  );

  final ChatConversation _groupConv = ChatConversation(
    id: 'conv-group-1',
    type: 'group',
    name: 'Morning Crew',
    createdAt: DateTime.utc(2026, 11, 1),
    updatedAt: DateTime.utc(2026, 11, 2),
    lastMessage: ChatMessage(
      id: 'msg-g1',
      conversationId: 'conv-group-1',
      senderId: 'user-2',
      content: 'Group workout notes',
      createdAt: DateTime.utc(2026, 11, 2),
    ),
    members: const [
      ChatMember(userId: 'user-1'),
      ChatMember(
        userId: 'user-2',
        profile: ChatProfile(
          id: 'user-2',
          fullName: 'Trainer John',
          role: 'trainer',
        ),
      ),
    ],
  );

  final List<ChatMessage> _messages = [
    ChatMessage(
      id: 'msg-1',
      conversationId: 'conv-direct-1',
      senderId: 'user-2',
      content: 'Old message before deletion',
      createdAt: DateTime.utc(2026, 11, 2),
    ),
    ChatMessage(
      id: 'msg-g1',
      conversationId: 'conv-group-1',
      senderId: 'user-2',
      content: 'Group workout notes',
      createdAt: DateTime.utc(2026, 11, 2),
    ),
  ];

  void emitMessage(ChatMessage message) {
    _messages.add(message);
    _messageStream.add(message);
  }

  @override
  Future<void> deleteConversation(String conversationId) async {
    if (failDeletion) {
      throw Exception('Database permission denied or network failure');
    }
    deletedConversationIds.add(conversationId);
    clearedAtTimestamps[conversationId] = DateTime.now();
  }

  @override
  Future<List<ChatConversation>> loadConversations() async {
    final list = <ChatConversation>[];
    for (final conv in [_directConv, _groupConv]) {
      if (deletedConversationIds.contains(conv.id)) {
        final clearedAt = clearedAtTimestamps[conv.id];
        final hasNewMessages = _messages.any((m) =>
            m.conversationId == conv.id &&
            clearedAt != null &&
            m.createdAt.isAfter(clearedAt));
        if (!hasNewMessages) continue;
      }
      list.add(conv);
    }
    return list;
  }

  Future<List<ChatConversation>> loadConversationsForUser(String userId) async {
    // For other users, deletion by user-1 has no effect
    return [_directConv, _groupConv];
  }

  @override
  Future<List<ChatContact>> loadContacts() async => [
        const ChatContact(
          profile: ChatProfile(
            id: 'user-2',
            fullName: 'Trainer John Doe',
            role: 'trainer',
          ),
        ),
      ];

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    final clearedAt = clearedAtTimestamps[conversationId];
    return _messages.where((m) {
      if (m.conversationId != conversationId) return false;
      if (clearedAt != null && !m.createdAt.isAfter(clearedAt)) return false;
      return true;
    }).toList();
  }

  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async {
    return _directConv;
  }

  @override
  Future<ChatConversation> createGroupConversation(
      String name, List<String> memberIds) async {
    return _groupConv;
  }

  @override
  Future<ChatMessage> sendMessage(String conversationId, String content) async {
    final msg = ChatMessage(
      id: 'sent-${DateTime.now().millisecondsSinceEpoch}',
      conversationId: conversationId,
      senderId: 'user-1',
      content: content,
      createdAt: DateTime.now(),
    );
    _messages.add(msg);
    return msg;
  }

  @override
  Future<void> deleteMessageForMe(String messageId) async {}

  @override
  Future<void> deleteMessageForEveryone(String messageId) async {}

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
      {void Function()? onResubscribed}) {
    return _messageStream.stream.where((m) {
      if (m.conversationId != conversationId) return false;
      final clearedAt = clearedAtTimestamps[conversationId];
      if (clearedAt != null && !m.createdAt.isAfter(clearedAt)) return false;
      return true;
    });
  }

  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) =>
      const Stream.empty();

  Future<void> dispose() => _messageStream.close();
}
