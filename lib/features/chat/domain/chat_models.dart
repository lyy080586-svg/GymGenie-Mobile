class ChatProfile {
  const ChatProfile({
    required this.id,
    required this.fullName,
    required this.role,
    this.avatarUrl,
  });

  final String id;
  final String fullName;
  final String role;
  final String? avatarUrl;

  factory ChatProfile.fromJson(Map<String, dynamic> json) => ChatProfile(
        id: _requiredString(json, 'id'),
        fullName: json['full_name'] as String? ?? '',
        role: _requiredString(json, 'role'),
        avatarUrl: json['avatar_url'] as String?,
      );
}

class ChatMember {
  const ChatMember({required this.userId, this.profile, this.lastReadAt});
  final String userId;
  final ChatProfile? profile;
  final DateTime? lastReadAt;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.content,
    required this.createdAt,
    this.sender,
    this.isDeletedForAll = false,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String content;
  final DateTime createdAt;
  final ChatProfile? sender;
  final bool isDeletedForAll;

  factory ChatMessage.fromJson(Map<String, dynamic> json,
          {ChatProfile? sender}) =>
      ChatMessage(
        id: _requiredString(json, 'id'),
        conversationId: _requiredString(json, 'conversation_id'),
        senderId: _requiredString(json, 'sender_id'),
        content: json['is_deleted_for_all'] == true
            ? ''
            : _requiredString(json, 'content'),
        createdAt:
            DateTime.parse(_requiredString(json, 'created_at')).toLocal(),
        sender: sender,
        isDeletedForAll: json['is_deleted_for_all'] == true,
      );

  ChatMessage copyWith({
    bool? isDeletedForAll,
    String? content,
    ChatProfile? sender,
  }) =>
      ChatMessage(
        id: id,
        conversationId: conversationId,
        senderId: senderId,
        content: isDeletedForAll == true ? '' : (content ?? this.content),
        createdAt: createdAt,
        sender: sender ?? this.sender,
        isDeletedForAll: isDeletedForAll ?? this.isDeletedForAll,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'conversation_id': conversationId,
        'sender_id': senderId,
        'content': content,
        'created_at': createdAt.toUtc().toIso8601String(),
        'is_deleted_for_all': isDeletedForAll,
      };
}

class ChatBlockStatus {
  const ChatBlockStatus(
      {this.blockedByMe = false, this.blockedByOther = false});
  final bool blockedByMe;
  final bool blockedByOther;
  bool get isBlocked => blockedByMe || blockedByOther;
}

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.type,
    required this.createdAt,
    required this.updatedAt,
    this.name,
    this.createdBy,
    this.members = const [],
    this.lastMessage,
    this.unreadCount = 0,
  });

  final String id;
  final String type;
  final String? name;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<ChatMember> members;
  final ChatMessage? lastMessage;
  final int unreadCount;

  ChatMember? otherParticipant(String currentUserId) {
    if (type != 'direct') return null;
    for (final member in members) {
      if (member.userId != currentUserId) return member;
    }
    return null;
  }

  String displayTitle(
    String currentUserId, {
    required String directFallback,
    required String groupFallback,
  }) {
    if (type == 'group') {
      final groupName = name?.trim();
      return groupName == null || groupName.isEmpty ? groupFallback : groupName;
    }
    final participantName =
        otherParticipant(currentUserId)?.profile?.fullName.trim();
    return participantName == null || participantName.isEmpty
        ? directFallback
        : participantName;
  }

  ChatConversation copyWith({
    DateTime? updatedAt,
    ChatMessage? lastMessage,
    int? unreadCount,
    String? name,
    bool clearLastMessage = false,
  }) =>
      ChatConversation(
        id: id,
        type: type,
        name: name ?? this.name,
        createdBy: createdBy,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        members: members,
        lastMessage:
            clearLastMessage ? null : (lastMessage ?? this.lastMessage),
        unreadCount: unreadCount ?? this.unreadCount,
      );

  ChatConversation copyWithMembers(List<ChatMember> members) =>
      ChatConversation(
        id: id,
        type: type,
        name: name,
        createdBy: createdBy,
        createdAt: createdAt,
        updatedAt: updatedAt,
        members: members,
        lastMessage: lastMessage,
        unreadCount: unreadCount,
      );

  factory ChatConversation.fromJson(Map<String, dynamic> json) =>
      ChatConversation(
        id: _requiredString(json, 'id'),
        type: _requiredString(json, 'type'),
        name: json['name'] as String?,
        createdBy: json['created_by'] as String?,
        createdAt:
            DateTime.parse(_requiredString(json, 'created_at')).toLocal(),
        updatedAt:
            DateTime.parse(_requiredString(json, 'updated_at')).toLocal(),
      );
}

class ChatContact {
  const ChatContact({required this.profile});
  final ChatProfile profile;
  factory ChatContact.fromJson(Map<String, dynamic> json) =>
      ChatContact(profile: ChatProfile.fromJson(json));
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Invalid chat record: missing $key.');
  }
  return value;
}
