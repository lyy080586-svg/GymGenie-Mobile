import 'dart:async';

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

class ChatGroupCreationUnconfirmed implements Exception {
  const ChatGroupCreationUnconfirmed();
}

class ChatGroupPermissionException implements Exception {
  const ChatGroupPermissionException();
}

class SupabaseChatRepository
    implements ChatRepository, ChatGroupManagementRepository {
  SupabaseChatRepository(this.client);
  final SupabaseClient client;
  final _localClearedConversations = <String, DateTime>{};

  String get _userId {
    final user = client.auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw const AuthException('Sign in to use chat.');
    }
    return user.id;
  }

  Future<Map<String, DateTime>> _clearedConversations(
      List<String> conversationIds) async {
    final result = <String, DateTime>{..._localClearedConversations};
    if (conversationIds.isEmpty) return result;
    try {
      final rows = await client
          .from('conversation_user_deletions')
          .select('conversation_id,cleared_at')
          .eq('user_id', _userId)
          .inFilter('conversation_id', conversationIds);
      for (final row in List<Map<String, dynamic>>.from(rows)) {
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
    } catch (_) {}
    return result;
  }

  @override
  Future<List<ChatConversation>> loadConversations() async {
    final userId = _userId;
    final memberRows = await client
        .from('conversation_members')
        .select('conversation_id,last_read_at')
        .eq('user_id', userId);
    final rows = List<Map<String, dynamic>>.from(memberRows);
    if (rows.isEmpty) return const [];

    final conversationIds =
        rows.map((row) => row['conversation_id'] as String).toSet().toList();
    final clearedMap = await _clearedConversations(conversationIds);

    final conversations = await client
        .from('conversations')
        .select('id,type,name,created_by,created_at,updated_at')
        .inFilter('id', conversationIds)
        .order('updated_at', ascending: false);
    final memberRecords = await client
        .from('conversation_members')
        .select('conversation_id,user_id,last_read_at')
        .inFilter('conversation_id', conversationIds);
    final profileRecords = await client
        .from('conversation_member_profiles')
        .select('conversation_id,id,full_name,avatar_url,role')
        .inFilter('conversation_id', conversationIds);
    final profiles = <String, ChatProfile>{};
    for (final row in List<Map<String, dynamic>>.from(profileRecords)) {
      profiles['${row['conversation_id']}:${row['id']}'] =
          ChatProfile.fromJson(row);
    }
    final membersByConversation = <String, List<ChatMember>>{};
    for (final row in List<Map<String, dynamic>>.from(memberRecords)) {
      final conversationId = row['conversation_id'] as String;
      membersByConversation.putIfAbsent(conversationId, () => []).add(
            ChatMember(
              userId: row['user_id'] as String,
              profile: profiles['$conversationId:${row['user_id']}'],
              lastReadAt: _date(row['last_read_at']),
            ),
          );
    }
    final myReadAt = <String, DateTime?>{
      for (final row in rows)
        row['conversation_id'] as String: _date(row['last_read_at']),
    };
    final result = <ChatConversation>[];
    for (final raw in List<Map<String, dynamic>>.from(conversations)) {
      final conversation = ChatConversation.fromJson(raw);
      final clearedAt = clearedMap[conversation.id];

      var msgQuery = client
          .from('messages')
          .select(
              'id,conversation_id,sender_id,content,created_at,is_deleted_for_all')
          .eq('conversation_id', conversation.id);

      if (clearedAt != null) {
        msgQuery =
            msgQuery.gt('created_at', clearedAt.toUtc().toIso8601String());
      }

      final latestRows =
          await msgQuery.order('created_at', ascending: false).limit(50);
      ChatMessage? latest;
      final deletedIds = await _deletedForMeIds(
          (latestRows as List).map((row) => row['id'] as String).toList());
      final visibleLatest = latestRows
          .cast<Map<String, dynamic>>()
          .where((row) => !deletedIds.contains(row['id'] as String));
      if (visibleLatest.isNotEmpty) {
        final row = Map<String, dynamic>.from(visibleLatest.first);
        latest = ChatMessage.fromJson(row,
            sender: profiles['${conversation.id}:${row['sender_id']}']);
      }

      // If user deleted this conversation and no new message has arrived since, hide it
      if (clearedAt != null && latest == null) {
        continue;
      }

      final readAt = myReadAt[conversation.id];
      var unreadQuery = client
          .from('messages')
          .count(CountOption.exact)
          .eq('conversation_id', conversation.id)
          .neq('sender_id', userId);

      if (clearedAt != null) {
        final effectiveCutoff =
            readAt == null || clearedAt.isAfter(readAt) ? clearedAt : readAt;
        unreadQuery = unreadQuery.gt(
            'created_at', effectiveCutoff.toUtc().toIso8601String());
      } else if (readAt != null) {
        unreadQuery =
            unreadQuery.gt('created_at', readAt.toUtc().toIso8601String());
      }
      final unreadResponse = await unreadQuery;

      result.add(conversation
          .copyWith(
            lastMessage: latest,
            unreadCount: unreadResponse,
          )
          .copyWithMembers(membersByConversation[conversation.id] ?? const []));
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

    var query = client
        .from('messages')
        .select(
            'id,conversation_id,sender_id,content,created_at,is_deleted_for_all')
        .eq('conversation_id', conversationId)
        .gte('created_at', cutoff);

    if (clearedAt != null) {
      query = query.gt('created_at', clearedAt.toUtc().toIso8601String());
    }

    final rows = await query.order('created_at', ascending: true);
    final profiles = await client
        .from('conversation_member_profiles')
        .select('conversation_id,id,full_name,avatar_url,role')
        .eq('conversation_id', conversationId);
    final byId = <String, ChatProfile>{
      for (final row in List<Map<String, dynamic>>.from(profiles))
        row['id'] as String: ChatProfile.fromJson(row),
    };
    final deletedIds = await _deletedForMeIds(
        List<Map<String, dynamic>>.from(rows)
            .map((row) => row['id'] as String)
            .toList());
    return List<Map<String, dynamic>>.from(rows)
        .where((row) => !deletedIds.contains(row['id'] as String))
        .map((row) =>
            ChatMessage.fromJson(row, sender: byId[row['sender_id'] as String]))
        .toList();
  }

  @override
  Future<ChatConversation> startDirectConversation(String otherUserId) async {
    final userId = _userId;
    if (otherUserId == userId) {
      throw const FormatException(
          'You cannot start a conversation with yourself.');
    }
    final id = await client.rpc('create_direct_conversation', params: {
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
      id = await client.rpc('create_group_conversation', params: {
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
      final userId = _userId;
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
    } catch (error) {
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
    final rows = await client
        .from('conversations')
        .select('id,type,name,created_by,created_at,updated_at')
        .eq('id', id)
        .single();
    final members = await client
        .from('conversation_members')
        .select('conversation_id,user_id,last_read_at')
        .eq('conversation_id', id);
    final profiles = await client
        .from('conversation_member_profiles')
        .select('conversation_id,id,full_name,avatar_url,role')
        .eq('conversation_id', id);
    final byId = <String, ChatProfile>{
      for (final row in List<Map<String, dynamic>>.from(profiles))
        row['id'] as String: ChatProfile.fromJson(row),
    };
    final conversation = ChatConversation.fromJson(rows);
    return conversation.copyWithMembers([
      for (final row in List<Map<String, dynamic>>.from(members))
        ChatMember(
          userId: row['user_id'] as String,
          profile: byId[row['user_id'] as String],
          lastReadAt: _date(row['last_read_at']),
        ),
    ]);
  }

  @override
  Future<ChatMessage> sendMessage(String conversationId, String content) async {
    final userId = _userId;
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Message cannot be empty.');
    }
    final response = await client
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': userId,
          'content': trimmed,
        })
        .select(
            'id,conversation_id,sender_id,content,created_at,is_deleted_for_all')
        .single();
    Map<String, dynamic>? member;
    try {
      member = await client
          .from('conversation_member_profiles')
          .select('conversation_id,id,full_name,avatar_url,role')
          .eq('conversation_id', conversationId)
          .eq('id', userId)
          .maybeSingle();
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
      await client
          .from('conversations')
          .update({'updated_at': DateTime.now().toUtc().toIso8601String()}).eq(
              'id', conversationId);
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
    if (messageIds.isEmpty) return const {};
    final rows = await client
        .from('message_user_deletions')
        .select('message_id')
        .eq('user_id', _userId)
        .inFilter('message_id', messageIds);
    return List<Map<String, dynamic>>.from(rows)
        .map((row) => row['message_id'] as String)
        .toSet();
  }

  @override
  Future<void> deleteMessageForMe(String messageId) async {
    _userId;
    final result = await client.rpc('delete_message_for_me', params: {
      'p_message_id': messageId,
    });
    if (result != true) {
      throw const FormatException('Message deletion was not confirmed.');
    }
  }

  @override
  Future<void> deleteMessageForEveryone(String messageId) async {
    _userId;
    final result = await client.rpc('delete_message_for_everyone', params: {
      'p_message_id': messageId,
    });
    if (result != true) {
      throw const FormatException('Message deletion was not confirmed.');
    }
  }

  @override
  Future<void> deleteConversation(String conversationId) async {
    _userId;
    final result = await client.rpc('delete_conversation_for_user', params: {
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
    final ownBlock = await client
        .from('user_blocks')
        .select('blocked_id')
        .eq('blocker_id', userId)
        .eq('blocked_id', otherUserId)
        .maybeSingle();
    // The helper is a backend contract. It checks either direction; the
    // table's SELECT policy intentionally exposes only blocks created by us.
    final eitherDirection = await client.rpc('is_blocked_between', params: {
      'p_user_a': userId,
      'p_user_b': otherUserId,
    });
    return ChatBlockStatus(
      blockedByMe: ownBlock != null,
      blockedByOther: eitherDirection == true && ownBlock == null,
    );
  }

  @override
  Future<void> blockUser(String otherUserId) async {
    _userId;
    final result = await client.rpc('block_user', params: {
      'p_target_user_id': otherUserId,
    });
    if (result != true) throw const FormatException('Block was not confirmed.');
  }

  @override
  Future<void> unblockUser(String otherUserId) async {
    _userId;
    final result = await client.rpc('unblock_user', params: {
      'p_target_user_id': otherUserId,
    });
    if (result != true) {
      throw const FormatException('Unblock was not confirmed.');
    }
  }

  @override
  Future<void> markRead(String conversationId) async {
    await client
        .from('conversation_members')
        .update({'last_read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('conversation_id', conversationId)
        .eq('user_id', _userId);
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
              final clearedMap = await _clearedConversations([conversationId]);
              final clearedAt = clearedMap[conversationId];
              final createdAt = _date(row['created_at']);
              if (clearedAt != null &&
                  createdAt != null &&
                  !createdAt.isAfter(clearedAt)) {
                return;
              }
              final profile = await client
                  .from('conversation_member_profiles')
                  .select('conversation_id,id,full_name,avatar_url,role')
                  .eq('conversation_id', conversationId)
                  .eq('id', senderId)
                  .maybeSingle();
              if (!controller.isClosed) {
                seen.add(id);
                controller.add(ChatMessage.fromJson(
                  row,
                  sender:
                      profile == null ? null : ChatProfile.fromJson(profile),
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
      await client.removeChannel(channel);
    };
    return controller.stream;
  }

  @override
  Stream<String> watchMessageDeletionsForMe(String conversationId) {
    final userId = _userId;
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
