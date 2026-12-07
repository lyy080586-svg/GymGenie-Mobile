import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';

void main() {
  for (final role in ['owner', 'trainer', 'trainee']) {
    for (final currentUserFirst in [true, false]) {
      test(
          '$role title resolves the other participant '
          '(current first: $currentUserFirst)', () {
        final currentId = 'current-$role';
        final current = ChatMember(
          userId: currentId,
          profile: ChatProfile(
            id: currentId,
            fullName: 'Signed In User',
            role: role,
          ),
        );
        final other = ChatMember(
          userId: 'other-user',
          profile: const ChatProfile(
            id: 'other-user',
            fullName: 'Other Participant',
            role: 'trainer',
            avatarUrl: 'https://example.test/other.png',
          ),
        );
        final conversation =
            _direct(currentUserFirst ? [current, other] : [other, current]);

        expect(
          conversation.displayTitle(
            currentId,
            directFallback: 'Direct conversation',
            groupFallback: 'Group conversation',
          ),
          'Other Participant',
        );
        expect(conversation.otherParticipant(currentId)?.profile?.avatarUrl,
            'https://example.test/other.png');
      });
    }
  }

  test('missing or blank other profile uses a safe fallback', () {
    final noProfile = _direct(const [
      ChatMember(userId: 'current-user'),
      ChatMember(userId: 'other-user'),
    ]);
    final blankProfile = _direct(const [
      ChatMember(userId: 'current-user'),
      ChatMember(
        userId: 'other-user',
        profile: ChatProfile(id: 'other-user', fullName: '  ', role: 'owner'),
      ),
    ]);

    for (final conversation in [noProfile, blankProfile]) {
      expect(
        conversation.displayTitle(
          'current-user',
          directFallback: 'Direct conversation',
          groupFallback: 'Group conversation',
        ),
        'Direct conversation',
      );
    }
  });

  test('group title uses its name and never a member profile name', () {
    final conversation = ChatConversation(
      id: 'group-id',
      type: 'group',
      name: 'Morning Crew',
      createdAt: DateTime.utc(2026, 11, 2),
      updatedAt: DateTime.utc(2026, 11, 2),
      members: const [
        ChatMember(
          userId: 'current-user',
          profile: ChatProfile(
            id: 'current-user',
            fullName: 'Owner Name',
            role: 'owner',
          ),
        ),
        ChatMember(userId: 'trainer-id'),
      ],
    );

    expect(
      conversation.displayTitle(
        'current-user',
        directFallback: 'Direct conversation',
        groupFallback: 'Group conversation',
      ),
      'Morning Crew',
    );
    expect(conversation.otherParticipant('current-user'), isNull);
  });

  test('missing group name uses the group fallback', () {
    final group = ChatConversation(
      id: 'group-id',
      type: 'group',
      createdAt: DateTime.utc(2026, 11, 2),
      updatedAt: DateTime.utc(2026, 11, 2),
    );
    expect(
      group.displayTitle(
        'current-user',
        directFallback: 'Direct conversation',
        groupFallback: 'Group conversation',
      ),
      'Group conversation',
    );
  });

  test('copyWithMembers preserves creator metadata', () {
    final group = ChatConversation(
      id: 'group-id',
      type: 'group',
      name: 'Morning Crew',
      createdBy: 'owner-id',
      createdAt: DateTime.utc(2026, 11, 2),
      updatedAt: DateTime.utc(2026, 11, 2),
    );
    expect(group.copyWithMembers(const []).createdBy, 'owner-id');
  });
}

ChatConversation _direct(List<ChatMember> members) => ChatConversation(
      id: 'direct-id',
      type: 'direct',
      createdAt: DateTime.utc(2026, 11, 2),
      updatedAt: DateTime.utc(2026, 11, 2),
      members: members,
    );
