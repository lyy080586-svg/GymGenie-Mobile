import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/utils/chat_time_formatter.dart';
import 'package:gym_genie/features/chat/presentation/widgets/conversation_avatar.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Polished, RTL-aware conversation row with >= 72 dp height, consistent
/// avatar, bold title, single-line preview (with subdued italic style for
/// deleted last messages), smart timestamp, unread badge, and >= 48 dp
/// menu button / long-press actions.
class ConversationTile extends StatelessWidget {
  const ConversationTile({
    required this.conversation,
    required this.title,
    required this.currentUserId,
    required this.selected,
    required this.showOptionsMenu,
    required this.actionsDisabled,
    required this.onTap,
    this.onDelete,
    this.nowOverride,
    super.key,
  });

  final ChatConversation conversation;
  final String title;
  final String currentUserId;
  final bool selected;
  final bool showOptionsMenu;
  final bool actionsDisabled;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final DateTime? nowOverride;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    final isGroup = conversation.type == 'group';
    final other = conversation.otherParticipant(currentUserId)?.profile;
    final lastMessage = conversation.lastMessage;
    final isDeletedPreview = lastMessage?.isDeletedForAll == true;
    final hasUnread = conversation.unreadCount > 0;
    final timeLabel = formatChatListTimestamp(
      context,
      conversation.updatedAt,
      nowOverride: nowOverride,
    );

    final unreadSemantic = conversation.unreadCount == 1
        ? l10n.text('1 unread message')
        : l10n.text(
            '{count} unread messages',
            values: {'count': conversation.unreadCount},
          );

    return Material(
      color: selected
          ? tokens.primaryContainer.withValues(alpha: 0.55)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: showOptionsMenu && !actionsDisabled ? onDelete : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              tokens.spacingMd,
              tokens.spacingSmMd,
              showOptionsMenu ? tokens.spacingXs : tokens.spacingMd,
              tokens.spacingSmMd,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ConversationAvatar(
                  name: title,
                  imageUrl: isGroup ? null : other?.avatarUrl,
                  seed: isGroup ? conversation.id : (other?.id ?? title),
                  isGroup: isGroup,
                  radius: 22,
                ),
                SizedBox(width: tokens.spacingSmMd),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium?.copyWith(
                                color: tokens.onSurface,
                                fontWeight:
                                    hasUnread ? FontWeight.w700 : FontWeight.w600,
                              ),
                            ),
                          ),
                          SizedBox(width: tokens.spacingSm),
                          Text(
                            timeLabel,
                            maxLines: 1,
                            style: textTheme.labelSmall?.copyWith(
                              color: hasUnread
                                  ? tokens.primary
                                  : tokens.onSurfaceMuted,
                              fontWeight:
                                  hasUnread ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.spacingXs),
                      Row(
                        children: [
                          Expanded(
                            child: _PreviewText(
                              lastMessage: lastMessage,
                              isDeletedPreview: isDeletedPreview,
                              hasUnread: hasUnread,
                            ),
                          ),
                          if (hasUnread) ...[
                            SizedBox(width: tokens.spacingSm),
                            Semantics(
                              label: unreadSemantic,
                              excludeSemantics: true,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 22,
                                  minHeight: 22,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.primary,
                                  borderRadius:
                                      BorderRadius.circular(tokens.radiusFull),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  conversation.unreadCount > 99
                                      ? '99+'
                                      : '${conversation.unreadCount}',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: tokens.onPrimary,
                                    fontWeight: FontWeight.w700,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (showOptionsMenu) ...[
                  SizedBox(width: tokens.spacingXs / 2),
                  PopupMenuButton<String>(
                    enabled: !actionsDisabled,
                    tooltip: l10n.text('Chat options'),
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 20,
                      color: tokens.onSurfaceMuted,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onSelected: (value) {
                      if (value == 'delete') {
                        onDelete?.call();
                      }
                    },
                    itemBuilder: (menuContext) => [
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text(
                          menuContext.l10n.text('Delete conversation'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewText extends StatelessWidget {
  const _PreviewText({
    required this.lastMessage,
    required this.isDeletedPreview,
    required this.hasUnread,
  });

  final ChatMessage? lastMessage;
  final bool isDeletedPreview;
  final bool hasUnread;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    if (lastMessage == null) {
      return Text(
        l10n.text('No messages yet.'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: textTheme.bodySmall?.copyWith(
          color: tokens.onSurfaceMuted,
          fontStyle: FontStyle.italic,
        ),
      );
    }

    if (isDeletedPreview) {
      return Row(
        children: [
          Icon(
            Icons.block_rounded,
            size: 14,
            color: tokens.onSurfaceMuted,
          ),
          SizedBox(width: tokens.spacingXs),
          Expanded(
            child: Text(
              l10n.text('This message was deleted'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: tokens.onSurfaceMuted,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      );
    }

    return Text(
      lastMessage!.content,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: textTheme.bodySmall?.copyWith(
        color: hasUnread ? tokens.onSurface : tokens.onSurfaceMuted,
        fontWeight: hasUnread ? FontWeight.w600 : FontWeight.w400,
      ),
    );
  }
}
