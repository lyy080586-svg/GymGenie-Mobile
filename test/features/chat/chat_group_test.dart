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
  testWidgets('group creation validates participants and resolves sender names',
      (tester) async {
    final repository = _GroupRepository();
    await tester.pumpWidget(ProviderScope(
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
        theme: _testTheme(),
        home: const Scaffold(body: ChatPage(role: 'owner')),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New group conversation'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(repository.groupCalls, 0);

    await tester.enterText(find.byType(TextField).last, 'Coaching team');
    await tester.tap(find.byType(CheckboxListTile).at(0));
    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(repository.groupCalls, 1);
    expect(repository.selectedIds, {'trainer-1', 'trainee-1'});
    expect(repository.loadedConversationId, 'group-1');
    expect(find.text('Historical hello'), findsOneWidget);
    expect(find.text('Trainer Ada'), findsOneWidget);

    repository.emit(ChatMessage(
      id: 'message-live',
      conversationId: 'group-1',
      senderId: 'trainee-1',
      content: 'Realtime hello',
      createdAt: DateTime.utc(2026, 11, 2, 12),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Realtime hello'), findsNWidgets(2));
    expect(find.text('Trainee Ben'), findsOneWidget);

    await tester.tap(find.byTooltip('Chat options').last);
    await tester.pumpAndSettle();
    expect(find.text('Rename group'), findsOneWidget);
    expect(find.text('Leave group'), findsOneWidget);
    await tester.tap(find.text('Rename group'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '  New name  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repository._group?.name, 'New name');
    expect(find.text('New name'), findsWidgets);

    await tester.tap(find.byTooltip('Chat options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave group'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'You will leave this group and will no longer receive its messages. The group and its history will remain for other members.'),
        findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Leave group'));
    await tester.pump();
    await tester.pump();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pumpAndSettle();
    expect(repository.leaveCalls, 1);
    expect(repository._group, isNull);
    expect(find.text('New name'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });

  testWidgets('Trainer cannot start a group conversation', (tester) async {
    final repository = _GroupRepository();
    await tester.pumpWidget(ProviderScope(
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
        theme: _testTheme(),
        home: const Scaffold(body: ChatPage(role: 'trainer')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('New group conversation'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });

}

class _GroupRepository
    implements ChatRepository, ChatGroupManagementRepository {
  final _trainer = const ChatProfile(
      id: 'trainer-1', fullName: 'Trainer Ada', role: 'trainer');
  final _trainee = const ChatProfile(
      id: 'trainee-1', fullName: 'Trainee Ben', role: 'trainee');
  ChatConversation? _group;
  final _events = StreamController<ChatMessage>.broadcast();
  final _conversationEvents = StreamController<void>.broadcast();
  final Set<String> selectedIds = {};
  int groupCalls = 0;
  int leaveCalls = 0;
  String? loadedConversationId;

  ChatConversation _makeGroup(String name, List<String> ids) =>
      ChatConversation(
        id: 'group-1',
        type: 'group',
        name: name,
        createdBy: 'current-user',
        createdAt: DateTime.utc(2026, 11, 2),
        updatedAt: DateTime.utc(2026, 11, 2),
        members: [
          const ChatMember(userId: 'current-user'),
          for (final id in ids)
            ChatMember(
              userId: id,
              profile: id == _trainer.id ? _trainer : _trainee,
            ),
        ],
      );

  @override
  Future<List<ChatConversation>> loadConversations() async {
    return _group == null ? const [] : [_group!];
  }

  @override
  Future<List<ChatContact>> loadContacts() async => [
        ChatContact(profile: _trainer),
        ChatContact(profile: _trainee),
      ];
  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    loadedConversationId = conversationId;
    return [
      ChatMessage(
        id: 'message-history',
        conversationId: conversationId,
        senderId: 'trainer-1',
        content: 'Historical hello',
        createdAt: DateTime.utc(2026, 11, 2, 10),
      ),
    ];
  }

  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async =>
      throw UnimplementedError();
  @override
  Future<ChatConversation> createGroupConversation(
      String name, List<String> memberIds) async {
    groupCalls++;
    selectedIds.addAll(memberIds);
    _group = _makeGroup(name, memberIds);
    return _group!;
  }

  @override
  Future<String> renameGroupConversation(
      ChatConversation conversation, String newName) async {
    _group = conversation.copyWith(name: newName);
    _conversationEvents.add(null);
    return newName;
  }

  @override
  Future<void> leaveGroup(String conversationId) async {
    leaveCalls++;
    _group = null;
    _conversationEvents.add(null);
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
      _events.stream;
  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) =>
      const Stream.empty();
  @override
  Stream<void> watchConversationChanges() => _conversationEvents.stream;
  void emit(ChatMessage message) => _events.add(message);
  Future<void> dispose() async {
    await _events.close();
    await _conversationEvents.close();
  }
}

ThemeData _testTheme() => ThemeData.light().copyWith(
      extensions: const <ThemeExtension<dynamic>>[AppTheme.lightTokens],
    );
