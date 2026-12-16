import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/widgets/conversation_tile.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Conversation list view with loading skeleton, error state with retry,
/// friendly empty state, pull-to-refresh, persistent scroll position, and
/// non-duplicated header actions.
class ChatListView extends StatelessWidget {
  const ChatListView({
    required this.role,
    required this.userId,
    required this.conversations,
    required this.isLoading,
    required this.isBusy,
    required this.actionsDisabled,
    required this.showModerationMenu,
    required this.scrollController,
    required this.onRefresh,
    required this.onSelectConversation,
    required this.onStartDirect,
    required this.onCreateGroup,
    required this.onDeleteConversation,
    this.activeConversationId,
    this.loadError,
    this.nowOverride,
    super.key,
  });

  final String role;
  final String userId;
  final List<ChatConversation> conversations;
  final bool isLoading;
  final bool isBusy;
  final bool actionsDisabled;
  final bool showModerationMenu;
  final ScrollController scrollController;
  final Future<void> Function() onRefresh;
  final ValueChanged<ChatConversation> onSelectConversation;
  final VoidCallback onStartDirect;
  final VoidCallback onCreateGroup;
  final ValueChanged<ChatConversation> onDeleteConversation;
  final String? activeConversationId;
  final String? loadError;
  final DateTime? nowOverride;

  String _titleFor(BuildContext context, ChatConversation conversation) {
    return conversation.displayTitle(
      userId,
      directFallback: context.l10n.text('Direct conversation'),
      groupFallback: context.l10n.text('Group conversation'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    // Avoid duplicating the "Conversations" / "المحادثات" title when mounted
    // inside RoleAppShell's Scaffold (which already renders the AppBar title).
    final hasParentAppBar = Scaffold.maybeOf(context)?.hasAppBar ?? false;
    final showRoleActions = role != 'trainee';
    final showTopBar = !hasParentAppBar || showRoleActions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTopBar) ...[
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              tokens.spacingMd,
              tokens.spacingXs,
              tokens.spacingXs,
              tokens.spacingXs,
            ),
            child: Row(
              children: [
                if (!hasParentAppBar)
                  Expanded(
                    child: Text(
                      l10n.text('Conversations'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: tokens.onSurface,
                          ),
                    ),
                  )
                else
                  const Spacer(),
                if (role != 'trainee')
                  IconButton(
                    tooltip: l10n.text('Start a conversation'),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: isBusy ? null : onStartDirect,
                    icon: const Icon(Icons.edit_outlined),
                  ),
                if (role == 'owner')
                  IconButton(
                    tooltip: l10n.text('New group conversation'),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: isBusy ? null : onCreateGroup,
                    icon: const Icon(Icons.group_add_outlined),
                  ),
                IconButton(
                  tooltip: l10n.text('Refresh'),
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: isBusy ? null : () => onRefresh(),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: tokens.outline),
        ],
        Expanded(
          child: _buildBody(context),
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    if (loadError != null && conversations.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GgErrorState(
              title: l10n.text(loadError!),
              message: l10n.text('Please try again in a moment.'),
              actionLabel: l10n.text('Try again'),
              onRetry: () => onRefresh(),
            ),
          ),
        ),
      );
    }

    if (isLoading && conversations.isEmpty) {
      return const GgSkeletonList(showSpinner: false, itemCount: 5);
    }

    if (conversations.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: Padding(
                  padding: EdgeInsetsDirectional.all(tokens.spacingLg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: role == 'trainee'
                        ? GgEmptyState(
                            icon: Icons.forum_outlined,
                            title: l10n.text('No group conversations yet.'),
                            message: l10n.text('No messages yet.'),
                            actionLabel: l10n.text('Refresh'),
                            onAction: () => onRefresh(),
                          )
                        : GgEmptyState(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: l10n.text('No conversations yet.'),
                            message: l10n.text('No messages yet.'),
                            actionLabel: l10n.text('Start a conversation'),
                            onAction: onStartDirect,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsetsDirectional.only(
          bottom: tokens.spacingLg + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: conversations.length,
        separatorBuilder: (_, __) => Divider(
          height: 1,
          indent: tokens.spacingMd + 44 + tokens.spacingSmMd,
          color: tokens.outline.withValues(alpha: 0.6),
        ),
        itemBuilder: (context, index) {
          final conversation = conversations[index];
          final title = _titleFor(context, conversation);
          return ConversationTile(
            key: ValueKey('conversation-tile-${conversation.id}'),
            conversation: conversation,
            title: title,
            currentUserId: userId,
            selected: activeConversationId == conversation.id,
            showOptionsMenu: showModerationMenu,
            actionsDisabled: actionsDisabled,
            nowOverride: nowOverride,
            onTap: () => onSelectConversation(conversation),
            onDelete: () => onDeleteConversation(conversation),
          );
        },
      ),
    );
  }
}
