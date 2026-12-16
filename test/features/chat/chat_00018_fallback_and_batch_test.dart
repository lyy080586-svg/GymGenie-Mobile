import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/chat/data/chat_repository.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _FakeChatBackendGateway implements ChatBackendGateway {
  _FakeChatBackendGateway({
    this.summariesRpcAvailable = false,
    this.migration00018Applied = true,
  });

  bool summariesRpcAvailable;
  bool migration00018Applied;
  Object? forcedErrorOnDeletions;
  Object? forcedErrorOnMessages;
  Object? forcedErrorOnBlock;
  int conversationCount = 1;

  int summariesRpcCalls = 0;
  int recentMessagesCalls = 0;
  int messageUserDeletionsCalls = 0;
  int conversationUserDeletionsCalls = 0;
  bool? lastIncludedDeletedForAll;

  @override
  String? get currentUserId => 'user-1';

  @override
  bool get isCurrentUserAnonymous => false;

  @override
  Future<List<Map<String, dynamic>>> fetchConversationSummaries() async {
    summariesRpcCalls++;
    if (!summariesRpcAvailable) {
      throw const PostgrestException(
        message:
            'Could not find the function public.get_my_conversation_summaries',
        code: 'PGRST202',
      );
    }
    return [
      for (var i = 0; i < conversationCount; i++)
        {
          'conversation_id': 'conv-$i',
          'type': 'direct',
          'name': null,
          'created_by': 'user-1',
          'created_at': '2026-11-01T10:00:00Z',
          'updated_at': '2026-11-02T12:00:00Z',
          'last_message_id': 'msg-$i',
          'last_message_sender_id': 'user-2',
          'last_message_content': 'Hello $i',
          'last_message_created_at': '2026-11-02T12:00:00Z',
          'last_message_is_deleted_for_all': false,
          'unread_count': 1,
        },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchUserConversationMemberships(
      String userId) async {
    return [
      for (var i = 0; i < conversationCount; i++)
        {
          'conversation_id': 'conv-$i',
          'last_read_at': '2026-11-02T09:00:00Z',
        },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchConversationUserDeletions(
      String userId, List<String> conversationIds) async {
    conversationUserDeletionsCalls++;
    if (forcedErrorOnDeletions != null) throw forcedErrorOnDeletions!;
    if (!migration00018Applied) {
      throw const PostgrestException(
        message: 'relation "public.conversation_user_deletions" does not exist',
        code: '42P01',
      );
    }
    return const [];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchConversationsByIds(
      List<String> conversationIds) async {
    return [
      for (final id in conversationIds)
        {
          'id': id,
          'type': 'direct',
          'name': null,
          'created_by': 'user-1',
          'created_at': '2026-11-01T10:00:00Z',
          'updated_at': '2026-11-02T12:00:00Z',
        },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMembersForConversations(
      List<String> conversationIds) async {
    return [
      for (final id in conversationIds) ...[
        {
          'conversation_id': id,
          'user_id': 'user-1',
          'last_read_at': '2026-11-02T09:00:00Z',
        },
        {
          'conversation_id': id,
          'user_id': 'user-2',
          'last_read_at': '2026-11-02T09:00:00Z',
        },
      ],
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMemberProfilesForConversations(
      List<String> conversationIds) async {
    return [
      for (final id in conversationIds)
        {
          'conversation_id': id,
          'id': 'user-2',
          'full_name': 'Trainer Ada',
          'avatar_url': null,
          'role': 'trainer',
        },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRecentMessagesForConversations(
    List<String> conversationIds, {
    required bool includeDeletedForAll,
    required int limit,
  }) async {
    recentMessagesCalls++;
    lastIncludedDeletedForAll = includeDeletedForAll;
    if (forcedErrorOnMessages != null) throw forcedErrorOnMessages!;
    if (includeDeletedForAll && !migration00018Applied) {
      throw const PostgrestException(
        message: 'column messages.is_deleted_for_all does not exist',
        code: '42703',
      );
    }
    return [
      for (var i = 0; i < conversationIds.length; i++)
        {
          'id': 'msg-$i',
          'conversation_id': conversationIds[i],
          'sender_id': 'user-2',
          'content': 'Latest $i',
          'created_at': '2026-11-02T12:00:00Z',
          if (includeDeletedForAll) 'is_deleted_for_all': false,
        },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMessagesForConversation(
    String conversationId, {
    required String cutoffIso,
    String? clearedAfterIso,
    required bool includeDeletedForAll,
  }) async {
    lastIncludedDeletedForAll = includeDeletedForAll;
    if (forcedErrorOnMessages != null) throw forcedErrorOnMessages!;
    if (includeDeletedForAll && !migration00018Applied) {
      throw const PostgrestException(
        message: 'column messages.is_deleted_for_all does not exist',
        code: '42703',
      );
    }
    return [
      {
        'id': 'msg-1',
        'conversation_id': conversationId,
        'sender_id': 'user-2',
        'content': 'Hello from 00017',
        'created_at': '2026-11-02T12:00:00Z',
        if (includeDeletedForAll) 'is_deleted_for_all': false,
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMessageUserDeletions(
      String userId, List<String> messageIds) async {
    messageUserDeletionsCalls++;
    if (forcedErrorOnDeletions != null) throw forcedErrorOnDeletions!;
    if (!migration00018Applied) {
      throw const PostgrestException(
        message: 'relation "public.message_user_deletions" does not exist',
        code: '42P01',
      );
    }
    return const [];
  }

  @override
  Future<Map<String, dynamic>> insertMessage({
    required String conversationId,
    required String senderId,
    required String content,
    required bool includeDeletedForAll,
  }) async {
    lastIncludedDeletedForAll = includeDeletedForAll;
    if (forcedErrorOnMessages != null) throw forcedErrorOnMessages!;
    if (includeDeletedForAll && !migration00018Applied) {
      throw const PostgrestException(
        message: 'column messages.is_deleted_for_all does not exist',
        code: '42703',
      );
    }
    return {
      'id': 'msg-sent',
      'conversation_id': conversationId,
      'sender_id': senderId,
      'content': content,
      'created_at': '2026-11-02T12:05:00Z',
      if (includeDeletedForAll) 'is_deleted_for_all': false,
    };
  }

  @override
  Future<Map<String, dynamic>?> fetchSingleMemberProfile(
      String conversationId, String userId) async =>
      null;

  @override
  Future<void> touchConversationUpdatedAt(
      String conversationId, String updatedAtIso) async {}

  @override
  Future<void> updateLastReadAt(
      String conversationId, String userId, String lastReadAtIso) async {}

  @override
  Future<Map<String, dynamic>?> fetchOwnUserBlock(
      String userId, String otherUserId) async {
    if (forcedErrorOnBlock != null) throw forcedErrorOnBlock!;
    if (!migration00018Applied) {
      throw const PostgrestException(
        message: 'relation "public.user_blocks" does not exist',
        code: '42P01',
      );
    }
    return null;
  }

  @override
  Future<dynamic> rpc(String functionName,
      {Map<String, dynamic>? params}) async {
    if (forcedErrorOnBlock != null) throw forcedErrorOnBlock!;
    if (!migration00018Applied) {
      throw PostgrestException(
        message: 'Could not find the function public.$functionName',
        code: 'PGRST202',
      );
    }
    return true;
  }
}

void main() {
  group('Missing schema error classifiers', () {
    test('detects missing 00018 table, column, and RPC errors only', () {
      expect(
        isMissingChatModerationSchemaError(
          const PostgrestException(
            message: 'column messages.is_deleted_for_all does not exist',
            code: '42703',
          ),
        ),
        isTrue,
      );
      expect(
        isMissingChatModerationSchemaError(
          const PostgrestException(
            message: 'relation "public.message_user_deletions" does not exist',
            code: '42P01',
          ),
        ),
        isTrue,
      );
      expect(
        isMissingChatModerationSchemaError(
          const PostgrestException(
            message: 'Could not find the function public.block_user',
            code: 'PGRST202',
          ),
        ),
        isTrue,
      );
    });

    test('never matches RLS/permission, network, auth, or core 00017 errors',
        () {
      expect(
        isMissingChatModerationSchemaError(
          const PostgrestException(
            message: 'new row violates row-level security policy for messages',
            code: '42501',
          ),
        ),
        isFalse,
      );
      expect(
        isMissingChatModerationSchemaError(
          const PostgrestException(
            message: 'relation "public.conversations" does not exist',
            code: '42P01',
          ),
        ),
        isFalse,
      );
      expect(
        isMissingChatModerationSchemaError(
          const SocketException('No route to host'),
        ),
        isFalse,
      );
      expect(
        isMissingChatModerationSchemaError(
          const AuthException('JWT expired'),
        ),
        isFalse,
      );
    });

    test('detects missing 00019 summary RPC strictly', () {
      expect(
        isMissingConversationSummariesRpcError(
          const PostgrestException(
            message:
                'Could not find the function public.get_my_conversation_summaries',
            code: 'PGRST202',
          ),
        ),
        isTrue,
      );
      expect(
        isMissingConversationSummariesRpcError(
          const PostgrestException(
            message: 'permission denied for function get_my_conversation_summaries',
            code: '42501',
          ),
        ),
        isFalse,
      );
    });
  });

  group('SupabaseChatRepository strict 00018 fallback & O(1) batching', () {
    test('falls back cleanly when 00018 schema is absent and never simulates',
        () async {
      final gateway = _FakeChatBackendGateway(
        summariesRpcAvailable: false,
        migration00018Applied: false,
      );
      final repo = SupabaseChatRepository(
        _MockSupabaseClient(),
        gateway: gateway,
      );

      final conversations = await repo.loadConversations();
      expect(conversations, hasLength(1));
      expect(repo.isModerationAvailable, isFalse);
      expect(gateway.lastIncludedDeletedForAll, isFalse);

      // Subsequent send works on 00017 columns.
      final sent = await repo.sendMessage('conv-0', 'Hello');
      expect(sent.content, 'Hello');
      expect(gateway.lastIncludedDeletedForAll, isFalse);

      // Moderation actions throw ChatModerationUnavailableException (never simulated).
      await expectLater(
        repo.loadBlockStatus('user-2'),
        throwsA(isA<ChatModerationUnavailableException>()),
      );
      await expectLater(
        repo.blockUser('user-2'),
        throwsA(isA<ChatModerationUnavailableException>()),
      );
      await expectLater(
        repo.deleteConversation('conv-0'),
        throwsA(isA<ChatModerationUnavailableException>()),
      );
      await expectLater(
        repo.deleteMessageForMe('msg-0'),
        throwsA(isA<ChatModerationUnavailableException>()),
      );
      await expectLater(
        repo.deleteMessageForEveryone('msg-0'),
        throwsA(isA<ChatModerationUnavailableException>()),
      );
    });

    test('rethrows network and RLS permission errors without triggering fallback',
        () async {
      final gateway = _FakeChatBackendGateway(
        summariesRpcAvailable: false,
        migration00018Applied: true,
      )..forcedErrorOnDeletions = const SocketException('Network down');

      final repo = SupabaseChatRepository(
        _MockSupabaseClient(),
        gateway: gateway,
      );

      await expectLater(
        repo.loadConversations(),
        throwsA(isA<SocketException>()),
      );
      expect(repo.isModerationAvailable, isTrue);

      gateway
        ..forcedErrorOnDeletions = null
        ..forcedErrorOnMessages = const PostgrestException(
          message: 'new row violates row-level security policy for messages',
          code: '42501',
        );
      await expectLater(
        repo.sendMessage('conv-0', 'Blocked message'),
        throwsA(isA<PostgrestException>()),
      );
      expect(repo.isModerationAvailable, isTrue);
    });

    test('loadConversations uses O(1) batched queries across 10 conversations',
        () async {
      final gateway = _FakeChatBackendGateway(
        summariesRpcAvailable: false,
        migration00018Applied: true,
      )..conversationCount = 10;

      final repo = SupabaseChatRepository(
        _MockSupabaseClient(),
        gateway: gateway,
      );

      final conversations = await repo.loadConversations();
      expect(conversations, hasLength(10));
      expect(gateway.recentMessagesCalls, 1);
      expect(gateway.messageUserDeletionsCalls, 1);
      expect(gateway.conversationUserDeletionsCalls, 1);
    });

    test('loadConversations uses 00019 summary RPC in a single summary call',
        () async {
      final gateway = _FakeChatBackendGateway(
        summariesRpcAvailable: true,
        migration00018Applied: true,
      )..conversationCount = 10;

      final repo = SupabaseChatRepository(
        _MockSupabaseClient(),
        gateway: gateway,
      );

      final conversations = await repo.loadConversations();
      expect(conversations, hasLength(10));
      expect(gateway.summariesRpcCalls, 1);
      expect(gateway.recentMessagesCalls, 0);
      expect(gateway.messageUserDeletionsCalls, 0);
    });
  });

  group('ChatPage UI when 00018 moderation is unavailable vs network error', () {
    testWidgets(
      'hides block and delete controls when 00018 is unavailable while keeping messaging enabled',
      (tester) async {
        final repo = _ModerationAwareFakeRepo(moderationAvailable: false);
        await tester.pumpWidget(_buildChatHarness(repo));
        await tester.pumpAndSettle();

        // Delete menu on conversation list tile must be hidden.
        expect(find.byTooltip('Chat options'), findsNothing);

        await tester.tap(find.text('Trainer Ada'));
        await tester.pumpAndSettle();

        // Direct chat header has no options when moderation is unavailable.
        expect(find.byTooltip('Chat options'), findsNothing);
        // Message delete options must be hidden.
        expect(find.byTooltip('Message options'), findsNothing);
        // Messaging status error banner must NOT appear, and composer stays enabled.
        expect(
          find.text('Messaging status could not be checked.'),
          findsNothing,
        );
        final composer = tester.widget<TextField>(find.byType(TextField));
        expect(composer.enabled, isTrue);

        await tester.pumpWidget(const SizedBox.shrink());
        await repo.dispose();
      },
    );

    testWidgets(
      'keeps messaging status error banner and disables composer on real network error',
      (tester) async {
        final repo = _ModerationAwareFakeRepo(
          moderationAvailable: true,
          failBlockStatusWithNetworkError: true,
        );
        await tester.pumpWidget(_buildChatHarness(repo));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Trainer Ada'));
        await tester.pumpAndSettle();

        expect(
          find.text('Messaging status could not be checked.'),
          findsOneWidget,
        );
        final composer = tester.widget<TextField>(find.byType(TextField));
        expect(composer.enabled, isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        await repo.dispose();
      },
    );
  });
}

Widget _buildChatHarness(ChatRepository repository) => ProviderScope(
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
    );

class _ModerationAwareFakeRepo
    implements ChatRepository, ChatModerationCapabilities {
  _ModerationAwareFakeRepo({
    required this.moderationAvailable,
    this.failBlockStatusWithNetworkError = false,
  });

  bool moderationAvailable;
  final bool failBlockStatusWithNetworkError;
  final _events = StreamController<ChatMessage>.broadcast();

  @override
  bool get isModerationAvailable => moderationAvailable;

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
          senderId: 'current-user',
          content: 'Hello',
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
  Future<ChatMessage> sendMessage(
          String conversationId, String content) async =>
      ChatMessage(
        id: 'msg-2',
        conversationId: conversationId,
        senderId: 'current-user',
        content: content,
        createdAt: DateTime.utc(2026, 11, 2, 11),
      );

  @override
  Future<void> deleteMessageForMe(String messageId) async =>
      throw const ChatModerationUnavailableException();

  @override
  Future<void> deleteMessageForEveryone(String messageId) async =>
      throw const ChatModerationUnavailableException();

  @override
  Future<void> deleteConversation(String conversationId) async =>
      throw const ChatModerationUnavailableException();

  @override
  Future<ChatBlockStatus> loadBlockStatus(String otherUserId) async {
    if (failBlockStatusWithNetworkError) {
      throw const SocketException('Network down');
    }
    if (!moderationAvailable) {
      throw const ChatModerationUnavailableException();
    }
    return const ChatBlockStatus();
  }

  @override
  Future<void> blockUser(String otherUserId) async =>
      throw const ChatModerationUnavailableException();

  @override
  Future<void> unblockUser(String otherUserId) async =>
      throw const ChatModerationUnavailableException();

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
