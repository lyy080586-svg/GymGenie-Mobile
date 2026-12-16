import 'dart:async';
import 'dart:math' as math;

import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/chat_models.dart';

abstract interface class ChatRepository {
  Future<List<ChatConversation>> loadConversations();
  Future<List<ChatContact>> loadContacts();
  Future<List<ChatMessage>> loadMessages(String conversationId);
  Future<ChatConversation> startDirectConversation(String otherUserId);
  Future<ChatConversation> createGroupConversation(
      String name, List<String> memberIds);
  Future<ChatMessage> sendMessage(String conversationId, String content);
  Future<void> deleteMessageForMe(String messageId);
  Future<void> deleteMessageForEveryone(String messageId);
  Future<void> deleteConversation(String conversationId);
  Future<ChatBlockStatus> loadBlockStatus(String otherUserId);
  Future<void> blockUser(String otherUserId);
  Future<void> unblockUser(String otherUserId);
  Future<void> markRead(String conversationId);
  Stream<ChatMessage> watchMessages(String conversationId,
      {void Function()? onResubscribed});
  Stream<String> watchMessageDeletionsForMe(String conversationId);
}

abstract interface class ChatGroupManagementRepository {
  Future<String> renameGroupConversation(
      ChatConversation conversation, String newName);
  Future<void> leaveGroup(String conversationId);
  Stream<void> watchConversationChanges();
}

/// Optional capability interface exposing whether migration 00018 moderation
/// features (blocking, message deletion, conversation clearing) are supported
/// by the connected database.
abstract interface class ChatModerationCapabilities {
  bool get isModerationAvailable;
}

class ChatGroupCreationUnconfirmed implements Exception {
  const ChatGroupCreationUnconfirmed();
}

class ChatGroupPermissionException implements Exception {
  const ChatGroupPermissionException();
}

/// Thrown when a migration 00018 moderation feature (blocking or deletion) is
/// unavailable because the corresponding table, column, or RPC does not exist
/// on the backend. Never used for network or permission errors.
class ChatModerationUnavailableException implements Exception {
  const ChatModerationUnavailableException([
    this.message = 'This feature is currently unavailable.',
  ]);

  final String message;

  @override
  String toString() => message;
}

const Set<String> _missingSchemaCodes = {
  '42P01', // PostgreSQL undefined_table
  '42703', // PostgreSQL undefined_column
  '42883', // PostgreSQL undefined_function
  'PGRST202', // PostgREST function not found in schema cache
  'PGRST204', // PostgREST column not found in schema cache
  'PGRST205', // PostgREST table not found in schema cache
};

const List<String> _migration00018Identifiers = [
  'is_deleted_for_all',
  'deleted_at',
  'message_user_deletions',
  'conversation_user_deletions',
  'user_blocks',
  'is_blocked_between',
  'block_user',
  'unblock_user',
  'delete_message_for_me',
  'delete_message_for_everyone',
  'delete_conversation_for_user',
];

/// Returns `true` ONLY when [error] is a PostgREST / PostgreSQL missing-schema
/// error referencing a migration 00018 table, column, or RPC.
///
/// Network errors, auth errors, permission/RLS errors (`42501`), and missing
/// core 00017 tables always return `false` so they surface untouched.
bool isMissingChatModerationSchemaError(Object error) {
  if (error is! PostgrestException) return false;
  final code = error.code?.trim().toUpperCase();
  if (code == null || !_missingSchemaCodes.contains(code)) return false;
  final combined = '${error.message} ${error.details ?? ''} ${error.hint ?? ''}'
      .toLowerCase();
  return _migration00018Identifiers.any(combined.contains);
}

/// Returns `true` ONLY when [error] indicates that the optional migration 00019
/// `get_my_conversation_summaries` RPC does not exist on the backend.
bool isMissingConversationSummariesRpcError(Object error) {
  if (error is! PostgrestException) return false;
  final code = error.code?.trim().toUpperCase();
  if (code != '42883' && code != 'PGRST202') return false;
  final combined = '${error.message} ${error.details ?? ''} ${error.hint ?? ''}'
      .toLowerCase();
  return combined.contains('get_my_conversation_summaries');
}

/// Thin backend transport abstraction for [SupabaseChatRepository] to enable
/// deterministic unit testing of missing-schema fallbacks and query batching.
abstract interface class ChatBackendGateway {
  String? get currentUserId;
  bool get isCurrentUserAnonymous;

  Future<List<Map<String, dynamic>>> fetchConversationSummaries();
  Future<List<Map<String, dynamic>>> fetchUserConversationMemberships(
      String userId);
  Future<List<Map<String, dynamic>>> fetchConversationUserDeletions(
      String userId, List<String> conversationIds);
  Future<List<Map<String, dynamic>>> fetchConversationsByIds(
      List<String> conversationIds);
  Future<List<Map<String, dynamic>>> fetchMembersForConversations(
      List<String> conversationIds);
  Future<List<Map<String, dynamic>>> fetchMemberProfilesForConversations(
      List<String> conversationIds);
  Future<List<Map<String, dynamic>>> fetchRecentMessagesForConversations(
    List<String> conversationIds, {
    required bool includeDeletedForAll,
    required int limit,
  });
  Future<List<Map<String, dynamic>>> fetchMessagesForConversation(
    String conversationId, {
    required String cutoffIso,
    String? clearedAfterIso,
    required bool includeDeletedForAll,
  });
  Future<List<Map<String, dynamic>>> fetchMessageUserDeletions(
      String userId, List<String> messageIds);
  Future<Map<String, dynamic>> insertMessage({
    required String conversationId,
    required String senderId,
    required String content,
    required bool includeDeletedForAll,
  });
  Future<Map<String, dynamic>?> fetchSingleMemberProfile(
      String conversationId, String userId);
  Future<void> touchConversationUpdatedAt(
      String conversationId, String updatedAtIso);
  Future<void> updateLastReadAt(
      String conversationId, String userId, String lastReadAtIso);
  Future<Map<String, dynamic>?> fetchOwnUserBlock(
      String userId, String otherUserId);
  Future<dynamic> rpc(String functionName, {Map<String, dynamic>? params});
}

class PostgrestChatBackendGateway implements ChatBackendGateway {
  PostgrestChatBackendGateway(this.client);

  final SupabaseClient client;

  static const String _messageColumnsWithModeration =
      'id,conversation_id,sender_id,content,created_at,is_deleted_for_all';
  static const String _messageColumnsBase =
      'id,conversation_id,sender_id,content,created_at';

  @override
  String? get currentUserId => client.auth.currentUser?.id;

  @override
  bool get isCurrentUserAnonymous =>
      client.auth.currentUser?.isAnonymous ?? true;

  @override
  Future<List<Map<String, dynamic>>> fetchConversationSummaries() async {
    final rows = await client.rpc('get_my_conversation_summaries');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchUserConversationMemberships(
      String userId) async {
    final rows = await client
        .from('conversation_members')
        .select('conversation_id,last_read_at')
        .eq('user_id', userId);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchConversationUserDeletions(
      String userId, List<String> conversationIds) async {
    final rows = await client
        .from('conversation_user_deletions')
        .select('conversation_id,cleared_at')
        .eq('user_id', userId)
        .inFilter('conversation_id', conversationIds);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchConversationsByIds(
      List<String> conversationIds) async {
    final rows = await client
        .from('conversations')
        .select('id,type,name,created_by,created_at,updated_at')
        .inFilter('id', conversationIds)
        .order('updated_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMembersForConversations(
      List<String> conversationIds) async {
    final rows = await client
        .from('conversation_members')
        .select('conversation_id,user_id,last_read_at')
        .inFilter('conversation_id', conversationIds);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMemberProfilesForConversations(
      List<String> conversationIds) async {
    final rows = await client
        .from('conversation_member_profiles')
        .select('conversation_id,id,full_name,avatar_url,role')
        .inFilter('conversation_id', conversationIds);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRecentMessagesForConversations(
    List<String> conversationIds, {
    required bool includeDeletedForAll,
    required int limit,
  }) async {
    final rows = await client
        .from('messages')
        .select(includeDeletedForAll
            ? _messageColumnsWithModeration
            : _messageColumnsBase)
        .inFilter('conversation_id', conversationIds)
        .order('created_at', ascending: false)
        .limit(limit);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMessagesForConversation(
    String conversationId, {
    required String cutoffIso,
    String? clearedAfterIso,
    required bool includeDeletedForAll,
  }) async {
    var query = client
        .from('messages')
        .select(includeDeletedForAll
            ? _messageColumnsWithModeration
            : _messageColumnsBase)
        .eq('conversation_id', conversationId)
        .gte('created_at', cutoffIso);
    if (clearedAfterIso != null) {
      query = query.gt('created_at', clearedAfterIso);
    }
    final rows = await query.order('created_at', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMessageUserDeletions(
      String userId, List<String> messageIds) async {
    final rows = await client
        .from('message_user_deletions')
        .select('message_id')
        .eq('user_id', userId)
        .inFilter('message_id', messageIds);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<Map<String, dynamic>> insertMessage({
    required String conversationId,
    required String senderId,
    required String content,
    required bool includeDeletedForAll,
  }) async {
    final row = await client
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': senderId,
          'content': content,
        })
        .select(includeDeletedForAll
            ? _messageColumnsWithModeration
            : _messageColumnsBase)
        .single();
    return Map<String, dynamic>.from(row);
  }

  @override
  Future<Map<String, dynamic>?> fetchSingleMemberProfile(
      String conversationId, String userId) async {
    final row = await client
        .from('conversation_member_profiles')
        .select('conversation_id,id,full_name,avatar_url,role')
        .eq('conversation_id', conversationId)
        .eq('id', userId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  @override
  Future<void> touchConversationUpdatedAt(
      String conversationId, String updatedAtIso) async {
    await client
        .from('conversations')
        .update({'updated_at': updatedAtIso}).eq('id', conversationId);
  }

  @override
  Future<void> updateLastReadAt(
      String conversationId, String userId, String lastReadAtIso) async {
    await client
        .from('conversation_members')
        .update({'last_read_at': lastReadAtIso})
        .eq('conversation_id', conversationId)
        .eq('user_id', userId);
  }

  @override
  Future<Map<String, dynamic>?> fetchOwnUserBlock(
      String userId, String otherUserId) async {
    final row = await client
        .from('user_blocks')
        .select('blocked_id')
        .eq('blocker_id', userId)
        .eq('blocked_id', otherUserId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  @override
  Future<dynamic> rpc(String functionName, {Map<String, dynamic>? params}) {
    return client.rpc(functionName, params: params);
  }
}

class SupabaseChatRepository
    implements
        ChatRepository,
        ChatGroupManagementRepository,
        ChatModerationCapabilities {
  SupabaseChatRepository(this.client, {ChatBackendGateway? gateway})
      : _gateway = gateway ?? PostgrestChatBackendGateway(client);

  final SupabaseClient client;
  final ChatBackendGateway _gateway;
  final _localClearedConversations = <String, DateTime>{};
  bool _moderationAvailable = true;
  bool _summariesRpcAvailable = true;

  @override
  bool get isModerationAvailable => _moderationAvailable;

  String get _userId {
    final id = _gateway.currentUserId;
    if (id == null || _gateway.isCurrentUserAnonymous) {
      throw const AuthException('Sign in to use chat.');
    }
    return id;
  }

  Future<Map<String, DateTime>> _clearedConversations(
      List<String> conversationIds) async {
    if (!_moderationAvailable) return const {};
    final result = <String, DateTime>{..._localClearedConversations};
    if (conversationIds.isEmpty) return result;
    try {
      final rows = await _gateway.fetchConversationUserDeletions(
        _userId,
        conversationIds,
      );
      for (final row in rows) {
        final convId = row['conversation_id'] as String;
        final rawDate = row['cleared_at'];
        if (rawDate != null) {
          final serverDate = _date(rawDate);
          if (serverDate != null) {
            final local = result[convId];
            if (local == null || serverDate.isAfter(local)) {
              result[convId] = serverDate;
            }
          }
        }
      }
      return result;
    } on Object catch (error) {
      if (isMissingChatModerationSchemaError(error)) {
        _moderationAvailable = false;
        _localClearedConversations.clear();
        return const {};
      }
      rethrow;
    }
  }

  Future<
      ({
        Map<String, ChatProfile> profiles,
        Map<String, List<ChatMember>> membersByConversation,
      })> _loadMembersAndProfiles(List<String> conversationIds) async {
    final memberRecords =
        await _gateway.fetchMembersForConversations(conversationIds);
    final profileRecords =
        await _gateway.fetchMemberProfilesForConversations(conversationIds);
    final profiles = <String, ChatProfile>{};
    for (final row in profileRecords) {
      profiles['${row['conversation_id']}:${row['id']}'] =
          ChatProfile.fromJson(row);
    }
    final membersByConversation = <String, List<ChatMember>>{};
    for (final row in memberRecords) {
      final conversationId = row['conversation_id'] as String;
      membersByConversation.putIfAbsent(conversationId, () => []).add(
            ChatMember(
              userId: row['user_id'] as String,
              profile: profiles['$conversationId:${row['user_id']}'],
              lastReadAt: _date(row['last_read_at']),
            ),
          );
    }
    return (
      profiles: profiles,
      membersByConversation: membersByConversation,
    );
  }

  Future<List<ChatConversation>?> _tryLoadConversationsViaRpc() async {
    if (!_summariesRpcAvailable) return null;
    try {
      final summaries = await _gateway.fetchConversationSummaries();
      if (summaries.isEmpty) return const [];

      final conversationIds = summaries
          .map((row) => (row['conversation_id'] ?? row['id']) as String)
          .toSet()
          .toList();
      final hydrated = await _loadMembersAndProfiles(conversationIds);

      final result = <ChatConversation>[];
      for (final raw in summaries) {
        final convId = (raw['conversation_id'] ?? raw['id']) as String;
        final conversation = ChatConversation.fromJson({
          'id': convId,
          'type': raw['type'],
          'name': raw['name'],
          'created_by': raw['created_by'],
          'created_at': raw['created_at'],
          'updated_at': raw['updated_at'],
        });

        ChatMessage? latest;
        final lastMessageId = raw['last_message_id'] as String?;
        if (lastMessageId != null && lastMessageId.isNotEmpty) {
          final senderId = raw['last_message_sender_id'] as String;
          latest = ChatMessage.fromJson(
            {
              'id': lastMessageId,
              'conversation_id': convId,
              'sender_id': senderId,
              'content': raw['last_message_content'] ?? '',
              'created_at': raw['last_message_created_at'],
              'is_deleted_for_all': raw['last_message_is_deleted_for_all'],
            },
            sender: hydrated.profiles['$convId:$senderId'],
          );
        }

        final unreadCount = (raw['unread_count'] as num?)?.toInt() ?? 0;
        result.add(
          conversation
              .copyWith(lastMessage: latest, unreadCount: unreadCount)
              .copyWithMembers(
                hydrated.membersByConversation[convId] ?? const [],
              ),
        );
      }
      return result;
    } on Object catch (error) {
      if (isMissingConversationSummariesRpcError(error)) {
        _summariesRpcAvailable = false;
        return null;
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchRecentMessagesWithFallback(
    List<String> conversationIds, {
    required int limit,
  }) async {
    if (!_moderationAvailable) {
      return _gateway.fetchRecentMessagesForConversations(
        conversationIds,
        includeDeletedForAll: false,
        limit: limit,
      );
    }
    try {
      return await _gateway.fetchRecentMessagesForConversations(
        conversationIds,
        includeDeletedForAll: true,
        limit: limit,
      );
    } on Object catch (error) {
      if (isMissingChatModerationSchemaError(error)) {
        _moderationAvailable = false;
        _localClearedConversations.clear();
        return _gateway.fetchRecentMessagesForConversations(
          conversationIds,
          includeDeletedForAll: false,
          limit: limit,
        );
      }
      rethrow;
    }
  }

  @override
  Future<List<ChatConversation>> loadConversations() async {
    final userId = _userId;

    // Path 1: O(1) server-side summary RPC (proposed migration 00019).
    final viaRpc = await _tryLoadConversationsViaRpc();
    if (viaRpc != null) return viaRpc;

    // Path 2: Batched O(1) client fallback (no per-conversation N+1 queries).
    final rows = await _gateway.fetchUserConversationMemberships(userId);
    if (rows.isEmpty) return const [];

    final conversationIds =
        rows.map((row) => row['conversation_id'] as String).toSet().toList();
    final clearedMap = await _clearedConversations(conversationIds);
    final conversations =
        await _gateway.fetchConversationsByIds(conversationIds);
    final hydrated = await _loadMembersAndProfiles(conversationIds);

    final myReadAt = <String, DateTime?>{
      for (final row in rows)
        row['conversation_id'] as String: _date(row['last_read_at']),
    };

    final batchLimit = math.max(200, conversationIds.length * 50);
    final recentMessages = await _fetchRecentMessagesWithFallback(
      conversationIds,
      limit: batchLimit,
    );
    final deletedIds = await _deletedForMeIds(
      recentMessages.map((row) => row['id'] as String).toList(),
    );

    final messagesByConversation = <String, List<Map<String, dynamic>>>{};
    for (final row in recentMessages) {
      final messageId = row['id'] as String;
      if (deletedIds.contains(messageId)) continue;
      final convId = row['conversation_id'] as String;
      messagesByConversation.putIfAbsent(convId, () => []).add(row);
    }

    final result = <ChatConversation>[];
    for (final raw in conversations) {
      final conversation = ChatConversation.fromJson(raw);
      final clearedAt = clearedMap[conversation.id];
      final convMessages =
          messagesByConversation[conversation.id] ?? const [];

      final visibleMessages = clearedAt == null
          ? convMessages
          : convMessages.where((row) {
              final createdAt = _date(row['created_at']);
              return createdAt != null && createdAt.isAfter(clearedAt);
            }).toList();

      ChatMessage? latest;
      if (visibleMessages.isNotEmpty) {
        final first = Map<String, dynamic>.from(visibleMessages.first);
        latest = ChatMessage.fromJson(
          first,
          sender:
              hydrated.profiles['${conversation.id}:${first['sender_id']}'],
        );
      }

      // If user deleted this conversation and no new message has arrived since, hide it.
      if (clearedAt != null && latest == null) {
        continue;
      }

      final readAt = myReadAt[conversation.id];
      final effectiveCutoff = clearedAt == null
          ? readAt
          : (readAt == null || clearedAt.isAfter(readAt) ? clearedAt : readAt);

      var unreadCount = 0;
      for (final row in visibleMessages) {
        if (row['sender_id'] == userId) continue;
        final createdAt = _date(row['created_at']);
        if (effectiveCutoff == null ||
            (createdAt != null && createdAt.isAfter(effectiveCutoff))) {
          unreadCount++;
        }
      }

      result.add(
        conversation
            .copyWith(lastMessage: latest, unreadCount: unreadCount)
            .copyWithMembers(
              hydrated.membersByConversation[conversation.id] ?? const [],
            ),
      );
    }
    return result;
  }

  @override
  Future<List<ChatContact>> loadContacts() async {
    _userId;
    final rows = await client
        .from('discoverable_profiles')
        .select('id,full_name,avatar_url,role')
        .order('full_name', ascending: true);
    return List<Map<String, dynamic>>.from(rows)
        .map(ChatContact.fromJson)
        .toList();
  }

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    _userId;
    final cutoff = DateTime.now()
        .subtract(const Duration(days: 30))
        .toUtc()
        .toIso8601String();
    final clearedMap = await _clearedConversations([conversationId]);
    final clearedAt = clearedMap[conversationId];
    final clearedAfterIso = clearedAt?.toUtc().toIso8601String();

    List<Map<String, dynamic>> rows;
    if (!_moderationAvailable) {
      rows = await _gateway.fetchMessagesForConversation(
        conversationId,
        cutoffIso: cutoff,
        clearedAfterIso: null,
        includeDeletedForAll: false,
      );
    } else {
      try {
        rows = await _gateway.fetchMessagesForConversation(
          conversationId,
          cutoffIso: cutoff,
          clearedAfterIso: clearedAfterIso,
          includeDeletedForAll: true,
        );
      } on Object catch (error) {
        if (isMissingChatModerationSchemaError(error)) {
          _moderationAvailable = false;
          _localClearedConversations.clear();
          rows = await _gateway.fetchMessagesForConversation(
            conversationId,
            cutoffIso: cutoff,
            clearedAfterIso: null,
            includeDeletedForAll: false,
          );
        } else {
          rethrow;
        }
      }
    }

    final profiles =
        await _gateway.fetchMemberProfilesForConversations([conversationId]);
    final byId = <String, ChatProfile>{
      for (final row in profiles) row['id'] as String: ChatProfile.fromJson(row),
    };
    final deletedIds = await _deletedForMeIds(
      rows.map((row) => row['id'] as String).toList(),
    );
    return rows
        .where((row) => !deletedIds.contains(row['id'] as String))
        .map(
          (row) => ChatMessage.fromJson(
            row,
            sender: byId[row['sender_id'] as String],
          ),
        )
        .toList();
  }

  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async {
    final userId = _userId;
    if (otherUserId == userId) {
      throw const FormatException(
          'You cannot start a conversation with yourself.');
    }
    final id = await _gateway.rpc('create_direct_conversation', params: {
      'p_user_a': userId,
      'p_user_b': otherUserId,
    });
    if (id is! String || id.isEmpty) {
      throw const FormatException('The conversation could not be created.');
    }
    return _loadConversation(id);
  }

  @override
  Future<ChatConversation> createGroupConversation(
      String name, List<String> memberIds) async {
    final userId = _userId;
    final caller = await client
        .from('profiles')
        .select('role,is_active')
        .eq('id', userId)
        .maybeSingle();
    if (caller?['role'] != 'owner' || caller?['is_active'] != true) {
      throw const ChatGroupPermissionException();
    }
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.length > 100 || memberIds.isEmpty) {
      throw const FormatException('Enter a group name and choose a member.');
    }
    dynamic id;
    try {
      id = await _gateway.rpc('create_group_conversation', params: {
        'p_member_ids': memberIds.toSet().toList(),
        'p_name': normalized,
      });
    } catch (error) {
      AppLogger.w(
          'Group creation RPC did not return a confirmed result: $error');
      throw const ChatGroupCreationUnconfirmed();
    }
    if (id is! String || id.isEmpty) {
      throw const ChatGroupCreationUnconfirmed();
    }
    try {
      return await _loadConversation(id);
    } catch (error) {
      // The RPC response confirms the atomic group and membership inserts.
      // A follow-up read failure must not be reported as a failed creation,
      // since retrying would create a second conversation.
      AppLogger.w(
          'Group was created but its details could not be loaded: $error');
      final now = DateTime.now();
      return ChatConversation(
        id: id,
        type: 'group',
        name: normalized,
        createdBy: userId,
        createdAt: now,
        updatedAt: now,
        members: [
          ChatMember(userId: userId),
          for (final memberId in memberIds.toSet())
            if (memberId != userId) ChatMember(userId: memberId),
        ],
      );
    }
  }

  @override
  Future<String> renameGroupConversation(
      ChatConversation conversation, String newName) async {
    final userId = _userId;
    final normalized = newName.trim();
    if (conversation.type != 'group' ||
        conversation.createdBy != userId ||
        normalized.isEmpty ||
        normalized.length > 100) {
      throw const ChatGroupPermissionException();
    }
    final caller = await client
        .from('profiles')
        .select('role,is_active')
        .eq('id', userId)
        .maybeSingle();
    if (caller?['role'] != 'owner' || caller?['is_active'] != true) {
      throw const ChatGroupPermissionException();
    }
    final row = await client
        .from('conversations')
        .update({'name': normalized})
        .eq('id', conversation.id)
        .eq('type', 'group')
        .eq('created_by', userId)
        .select('id,name,created_by,type')
        .single();
    final confirmedName = row['name'];
    if (confirmedName is! String || confirmedName != normalized) {
      throw const FormatException('The group name change was not confirmed.');
    }
    return confirmedName;
  }

  @override
  Future<void> leaveGroup(String conversationId) async {
    final userId = _userId;
    try {
      final removed = await client
          .from('conversation_members')
          .delete()
          .eq('conversation_id', conversationId)
          .eq('user_id', userId)
          .select('conversation_id')
          .maybeSingle();
      if (removed != null) return;
    } catch (_) {
      // If the response was lost after commit, read back membership before
      // asking the user to retry a destructive-looking operation.
      final remaining = await client
          .from('conversation_members')
          .select('conversation_id')
          .eq('conversation_id', conversationId)
          .eq('user_id', userId)
          .maybeSingle();
      if (remaining == null) return;
      rethrow;
    }
    throw const FormatException('Leaving the group was not confirmed.');
  }

  Future<ChatConversation> _loadConversation(String id) async {
    final rows = await _gateway.fetchConversationsByIds([id]);
    if (rows.isEmpty) {
      throw const FormatException('The conversation could not be found.');
    }
    final hydrated = await _loadMembersAndProfiles([id]);
    final conversation = ChatConversation.fromJson(rows.first);
    return conversation.copyWithMembers(
      hydrated.membersByConversation[id] ?? const [],
    );
  }

  @override
  Future<ChatMessage> sendMessage(String conversationId, String content) async {
    final userId = _userId;
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Message cannot be empty.');
    }

    Map<String, dynamic> response;
    if (!_moderationAvailable) {
      response = await _gateway.insertMessage(
        conversationId: conversationId,
        senderId: userId,
        content: trimmed,
        includeDeletedForAll: false,
      );
    } else {
      try {
        response = await _gateway.insertMessage(
          conversationId: conversationId,
          senderId: userId,
          content: trimmed,
          includeDeletedForAll: true,
        );
      } on Object catch (error) {
        if (isMissingChatModerationSchemaError(error)) {
          _moderationAvailable = false;
          _localClearedConversations.clear();
          response = await _gateway.insertMessage(
            conversationId: conversationId,
            senderId: userId,
            content: trimmed,
            includeDeletedForAll: false,
          );
        } else {
          rethrow;
        }
      }
    }

    Map<String, dynamic>? member;
    try {
      member = await _gateway.fetchSingleMemberProfile(conversationId, userId);
    } catch (error) {
      AppLogger.w(
          'Persisted chat message sender profile lookup failed: $error');
    }
    final message = ChatMessage.fromJson(
      response,
      sender: member == null ? null : ChatProfile.fromJson(member),
    );
    // These ancillary updates are permitted for enrolled members by the local
    // contract; message insertion itself is already confirmed at this point.
    try {
      await _gateway.touchConversationUpdatedAt(
        conversationId,
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (error) {
      AppLogger.w(
          'Persisted chat message preview timestamp update failed: $error');
    }
    try {
      await markRead(conversationId);
    } catch (error) {
      AppLogger.w('Persisted chat message read receipt update failed: $error');
    }
    return message;
  }

  Future<Set<String>> _deletedForMeIds(List<String> messageIds) async {
    if (!_moderationAvailable || messageIds.isEmpty) return const {};
    try {
      final rows =
          await _gateway.fetchMessageUserDeletions(_userId, messageIds);
      return rows.map((row) => row['message_id'] as String).toSet();
    } on Object catch (error) {
      if (isMissingChatModerationSchemaError(error)) {
        _moderationAvailable = false;
        _localClearedConversations.clear();
        return const {};
      }
      rethrow;
    }
  }

  Future<dynamic> _invokeModerationRpc(
    String functionName,
    Map<String, dynamic> params,
  ) async {
    if (!_moderationAvailable) {
      throw const ChatModerationUnavailableException();
    }
    try {
      return await _gateway.rpc(functionName, params: params);
    } on Object catch (error) {
      if (isMissingChatModerationSchemaError(error)) {
        _moderationAvailable = false;
        _localClearedConversations.clear();
        throw const ChatModerationUnavailableException();
      }
      rethrow;
    }
  }

  @override
  Future<void> deleteMessageForMe(String messageId) async {
    _userId;
    final result = await _invokeModerationRpc('delete_message_for_me', {
      'p_message_id': messageId,
    });
    if (result != true) {
      throw const FormatException('Message deletion was not confirmed.');
    }
  }

  @override
  Future<void> deleteMessageForEveryone(String messageId) async {
    _userId;
    final result = await _invokeModerationRpc('delete_message_for_everyone', {
      'p_message_id': messageId,
    });
    if (result != true) {
      throw const FormatException('Message deletion was not confirmed.');
    }
  }

  @override
  Future<void> deleteConversation(String conversationId) async {
    _userId;
    final result = await _invokeModerationRpc('delete_conversation_for_user', {
      'p_conversation_id': conversationId,
    });
    if (result != true) {
      throw const FormatException('Conversation deletion was not confirmed.');
    }
    _localClearedConversations[conversationId] = DateTime.now();
  }

  @override
  Future<ChatBlockStatus> loadBlockStatus(String otherUserId) async {
    final userId = _userId;
    if (!_moderationAvailable) {
      throw const ChatModerationUnavailableException();
    }
    try {
      final ownBlock = await _gateway.fetchOwnUserBlock(userId, otherUserId);
      // The helper is a backend contract. It checks either direction; the
      // table's SELECT policy intentionally exposes only blocks created by us.
      final eitherDirection =
          await _gateway.rpc('is_blocked_between', params: {
        'p_user_a': userId,
        'p_user_b': otherUserId,
      });
      return ChatBlockStatus(
        blockedByMe: ownBlock != null,
        blockedByOther: eitherDirection == true && ownBlock == null,
      );
    } on Object catch (error) {
      if (isMissingChatModerationSchemaError(error)) {
        _moderationAvailable = false;
        _localClearedConversations.clear();
        throw const ChatModerationUnavailableException();
      }
      rethrow;
    }
  }

  @override
  Future<void> blockUser(String otherUserId) async {
    _userId;
    final result = await _invokeModerationRpc('block_user', {
      'p_target_user_id': otherUserId,
    });
    if (result != true) throw const FormatException('Block was not confirmed.');
  }

  @override
  Future<void> unblockUser(String otherUserId) async {
    _userId;
    final result = await _invokeModerationRpc('unblock_user', {
      'p_target_user_id': otherUserId,
    });
    if (result != true) {
      throw const FormatException('Unblock was not confirmed.');
    }
  }

  @override
  Future<void> markRead(String conversationId) async {
    await _gateway.updateLastReadAt(
      conversationId,
      _userId,
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  @override
  Stream<void> watchConversationChanges() {
    final userId = _userId;
    final controller = StreamController<void>();
    final channel = client
        .channel(
            'mobile-conversation-changes:$userId:${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversations',
          callback: (payload) {
            if (payload.newRecord['name'] != payload.oldRecord['name'] &&
                !controller.isClosed) {
              controller.add(null);
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversation_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) {
            if (!controller.isClosed) controller.add(null);
          },
        )
        .subscribe();
    controller.onCancel = () async => client.removeChannel(channel);
    return controller.stream;
  }

  @override
  Stream<ChatMessage> watchMessages(String conversationId,
      {void Function()? onResubscribed}) {
    _userId;
    final controller = StreamController<ChatMessage>();
    final seen = <String>{};
    final deletedSeen = <String>{};
    final senderCache = <String, ChatProfile?>{};
    final channelName =
        'mobile-chat:$conversationId:${DateTime.now().microsecondsSinceEpoch}';
    var hasSubscribed = false;
    final channel = client
        .channel(channelName)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) async {
            try {
              final event = payload.eventType;
              if (event == PostgresChangeEvent.delete) return;
              final newRecord = payload.newRecord;
              final id =
                  (newRecord['id'] ?? payload.oldRecord['id']) as String?;
              if (id == null) return;
              final row = newRecord;
              if (row['conversation_id'] != conversationId) return;
              if (event == PostgresChangeEvent.insert && !seen.add(id)) return;
              if (event == PostgresChangeEvent.update) {
                // Ignore non-deletion updates; updates relevant to this
                // screen are message tombstones.
                if (row['is_deleted_for_all'] != true || !deletedSeen.add(id)) {
                  return;
                }
              }
              final senderId = row['sender_id'] as String;
              if (_moderationAvailable) {
                final clearedMap = await _clearedConversations([conversationId]);
                final clearedAt = clearedMap[conversationId];
                final createdAt = _date(row['created_at']);
                if (clearedAt != null &&
                    createdAt != null &&
                    !createdAt.isAfter(clearedAt)) {
                  return;
                }
              }
              ChatProfile? senderProfile;
              if (senderCache.containsKey(senderId)) {
                senderProfile = senderCache[senderId];
              } else {
                final profile = await _gateway.fetchSingleMemberProfile(
                  conversationId,
                  senderId,
                );
                senderProfile =
                    profile == null ? null : ChatProfile.fromJson(profile);
                senderCache[senderId] = senderProfile;
              }
              if (!controller.isClosed) {
                seen.add(id);
                controller.add(ChatMessage.fromJson(
                  row,
                  sender: senderProfile,
                ));
              }
            } catch (error, stack) {
              if (!controller.isClosed) controller.addError(error, stack);
            }
          },
        )
        .subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        if (hasSubscribed) onResubscribed?.call();
        hasSubscribed = true;
      }
      if ((status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut) &&
          !controller.isClosed) {
        controller.addError(error ?? StateError('Chat subscription failed.'));
      }
    });
    controller.onCancel = () async {
      seen.clear();
      deletedSeen.clear();
      senderCache.clear();
      await client.removeChannel(channel);
    };
    return controller.stream;
  }

  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) {
    final userId = _userId;
    if (!_moderationAvailable) {
      return const Stream<String>.empty();
    }
    final controller = StreamController<String>();
    final channel = client
        .channel(
            'mobile-chat-deletions:$conversationId:$userId:${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'message_user_deletions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) async {
            try {
              final messageId = payload.newRecord['message_id'] as String?;
              if (messageId == null) return;
              final row = await client
                  .from('messages')
                  .select('id,conversation_id')
                  .eq('id', messageId)
                  .maybeSingle();
              if (row?['conversation_id'] == conversationId &&
                  !controller.isClosed) {
                controller.add(messageId);
              }
            } catch (error, stack) {
              if (!controller.isClosed) controller.addError(error, stack);
            }
          },
        )
        .subscribe((status, error) {
      if ((status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut) &&
          !controller.isClosed) {
        controller.addError(
            error ?? StateError('Message deletion subscription failed.'));
      }
    });
    controller.onCancel = () async {
      await client.removeChannel(channel);
    };
    return controller.stream;
  }
}

DateTime? _date(dynamic value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;
