import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/chat/data/chat_repository.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/utils/chat_time_formatter.dart';
import 'package:gym_genie/features/chat/presentation/widgets/conversation_avatar.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Reusable conversation thread widget that owns message loading, sending,
/// deletion (for me / for everyone), block/unblock, rename/leave group,
/// conversation deletion, and realtime subscriptions.
///
/// Renders either:
/// - Full-screen (`isFullScreen: true`) with a `Scaffold` + `AppBar` (back
///   button, avatar, title, actions) and keyboard-aware composer for compact
///   viewports and deep-linked conversation routes, or
/// - Embedded (`isFullScreen: false`) as the right-hand detail pane on wide
///   viewports (`width >= 700`).
class ChatDetailView extends ConsumerStatefulWidget {
  const ChatDetailView({
    required this.conversation,
    required this.role,
    required this.userId,
    required this.isFullScreen,
    this.onBack,
    this.onMessagePreviewUpdated,
    this.onMessageDeletedForMe,
    this.onMarkedRead,
    this.onConversationRenamed,
    this.onConversationRemoved,
    this.onReloadConversationsRequested,
    super.key,
  });

  final ChatConversation conversation;
  final String role;
  final String userId;
  final bool isFullScreen;
  final VoidCallback? onBack;
  final ValueChanged<ChatMessage>? onMessagePreviewUpdated;
  final void Function(String conversationId, String messageId)?
      onMessageDeletedForMe;
  final ValueChanged<String>? onMarkedRead;
  final ValueChanged<ChatConversation>? onConversationRenamed;
  final ValueChanged<String>? onConversationRemoved;
  final VoidCallback? onReloadConversationsRequested;

  @override
  ConsumerState<ChatDetailView> createState() => _ChatDetailViewState();
}

class _ChatDetailViewState extends ConsumerState<ChatDetailView> {
  late ChatConversation _conversation;
  final List<ChatMessage> _messages = [];
  final Set<String> _deletedForMeMessageIds = {};
  final TextEditingController _text = TextEditingController();
  final TextEditingController _renameGroupController = TextEditingController();
  final ScrollController _scroll = ScrollController();

  StreamSubscription<ChatMessage>? _messageSubscription;
  StreamSubscription<String>? _messageDeletionSubscription;

  bool _sending = false;
  bool _messagesLoading = false;
  bool _messageActionBusy = false;
  bool _conversationActionBusy = false;
  bool _blockActionBusy = false;
  ChatBlockStatus? _blockStatus;
  bool _blockStatusLoading = false;
  bool _blockStatusFailed = false;
  String? _messagesError;
  int _openGeneration = 0;

  ChatRepository get _repository => ref.read(chatRepositoryProvider);
  bool get _isModerationAvailable {
    final repo = _repository;
    return repo is ChatModerationCapabilities
        ? (repo as ChatModerationCapabilities).isModerationAvailable
        : true;
  }

  @override
  void initState() {
    super.initState();
    _conversation = widget.conversation;
    unawaited(_openConversation(_conversation));
  }

  @override
  void didUpdateWidget(covariant ChatDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation.id != widget.conversation.id) {
      _conversation = widget.conversation;
      unawaited(_openConversation(_conversation));
    } else if (oldWidget.conversation.name != widget.conversation.name ||
        oldWidget.conversation.members.length !=
            widget.conversation.members.length) {
      _conversation = widget.conversation;
    }
  }

  @override
  void dispose() {
    _openGeneration++;
    unawaited(_cancelSubscriptions());
    _text.dispose();
    _renameGroupController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cancelSubscriptions() async {
    final previousMessages = _messageSubscription;
    final previousDeletions = _messageDeletionSubscription;
    _messageSubscription = null;
    _messageDeletionSubscription = null;
    if (previousMessages != null) {
      unawaited(previousMessages.cancel().catchError((Object error) {
        AppLogger.w('Chat message subscription cancel failed: $error');
      }));
    }
    if (previousDeletions != null) {
      unawaited(previousDeletions.cancel().catchError((Object error) {
        AppLogger.w('Chat deletion subscription cancel failed: $error');
      }));
    }
  }

  Future<void> _openConversation(ChatConversation conversation) async {
    final generation = ++_openGeneration;
    await _cancelSubscriptions();
    if (!mounted) return;
    final moderationAvailable = _isModerationAvailable;
    setState(() {
      _conversation = conversation;
      _messages.clear();
      _deletedForMeMessageIds.clear();
      _messagesLoading = true;
      _messagesError = null;
      _blockStatus = moderationAvailable ? null : const ChatBlockStatus();
      _blockStatusLoading =
          moderationAvailable && conversation.type == 'direct';
      _blockStatusFailed = false;
    });

    _messageSubscription = _repository
        .watchMessages(
          conversation.id,
          onResubscribed: () => unawaited(
            _reloadMessagesAfterReconnect(conversation.id, generation),
          ),
        )
        .listen(
      (message) {
        if (!mounted || generation != _openGeneration) return;
        _appendMessage(message);
      },
      onError: (_) {
        if (mounted && generation == _openGeneration) {
          setState(() => _messagesError = 'Live updates are unavailable.');
        }
      },
    );

    if (moderationAvailable) {
      _messageDeletionSubscription =
          _repository.watchMessageDeletionsForMe(conversation.id).listen(
        (messageId) {
          if (!mounted || generation != _openGeneration) return;
          _deletedForMeMessageIds.add(messageId);
          setState(() {
            _messages.removeWhere((message) => message.id == messageId);
          });
          widget.onMessageDeletedForMe?.call(conversation.id, messageId);
          widget.onReloadConversationsRequested?.call();
        },
        onError: (_) {
          if (mounted && generation == _openGeneration) {
            setState(
              () => _messagesError = 'Live deletion updates are unavailable.',
            );
          }
        },
      );
    }

    if (moderationAvailable && conversation.type == 'direct') {
      final otherId = conversation.members
          .where((member) => member.userId != widget.userId)
          .firstOrNull
          ?.userId;
      if (otherId != null) {
        unawaited(_loadBlockStatus(otherId, generation));
      }
    }

    try {
      final history = await _repository.loadMessages(conversation.id);
      if (!mounted || generation != _openGeneration) return;
      setState(() {
        final current = {for (final message in _messages) message.id: message};
        for (final message in history) {
          if (!_deletedForMeMessageIds.contains(message.id)) {
            current.putIfAbsent(message.id, () => _withMemberSender(message));
          }
        }
        _messages
          ..clear()
          ..addAll(
            current.values.toList()
              ..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
          );
        _messagesLoading = false;
        _messagesError = null;
      });
      _scrollLatest();
      try {
        await _repository.markRead(conversation.id);
        widget.onMarkedRead?.call(conversation.id);
      } catch (error) {
        AppLogger.w(
          'Chat history loaded but read receipt update failed: $error',
        );
      }
    } catch (_) {
      if (mounted && generation == _openGeneration) {
        setState(() {
          _messagesLoading = false;
          _messagesError = 'Messages could not be loaded.';
        });
      }
    }
  }

  Future<void> _reloadMessagesAfterReconnect(
    String conversationId,
    int generation,
  ) async {
    try {
      final messages = await _repository.loadMessages(conversationId);
      if (!mounted || generation != _openGeneration) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(
            messages
                .where(
                  (message) => !_deletedForMeMessageIds.contains(message.id),
                )
                .map(_withMemberSender),
          );
        _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        _messagesError = null;
      });
      widget.onReloadConversationsRequested?.call();
    } catch (_) {
      if (mounted && generation == _openGeneration) {
        setState(() => _messagesError = 'Messages could not be loaded.');
      }
    }
  }

  void _appendMessage(ChatMessage message) {
    message = _withMemberSender(message);
    final existing = _messages.indexWhere((value) => value.id == message.id);
    setState(() {
      if (existing >= 0) {
        _messages[existing] = message;
      } else {
        _messages.add(message);
      }
      _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    });
    widget.onMessagePreviewUpdated?.call(message);
    if (existing < 0) _scrollLatest();
    if (existing < 0 && message.senderId != widget.userId) {
      unawaited(
        _repository.markRead(message.conversationId).then((_) {
          widget.onMarkedRead?.call(message.conversationId);
        }).catchError((Object error) {
          AppLogger.w('Chat received but read receipt update failed: $error');
        }),
      );
    }
  }

  ChatMessage _withMemberSender(ChatMessage message) {
    if (message.sender != null) return message;
    final memberProfile = _conversation.members
        .where((member) => member.userId == message.senderId)
        .firstOrNull
        ?.profile;
    return memberProfile == null
        ? message
        : message.copyWith(sender: memberProfile);
  }

  Future<void> _loadBlockStatus(String otherId, int generation) async {
    try {
      final status = await _repository.loadBlockStatus(otherId);
      if (!mounted || generation != _openGeneration) return;
      setState(() {
        _blockStatus = status;
        _blockStatusLoading = false;
        _blockStatusFailed = false;
      });
    } on ChatModerationUnavailableException {
      unawaited(_messageDeletionSubscription?.cancel());
      _messageDeletionSubscription = null;
      if (!mounted || generation != _openGeneration) return;
      setState(() {
        _blockStatus = const ChatBlockStatus();
        _blockStatusLoading = false;
        _blockStatusFailed = false;
      });
    } catch (_) {
      if (!mounted || generation != _openGeneration) return;
      setState(() {
        _blockStatusLoading = false;
        _blockStatusFailed = true;
      });
    }
  }

  Future<void> _send() async {
    final content = _text.text.trim();
    if (content.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final message =
          await _repository.sendMessage(_conversation.id, content);
      if (!mounted) return;
      _text.clear();
      _appendMessage(message);
      setState(() => _sending = false);
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        _snack(context.l10n.text('Message could not be sent. Try again.'));
      }
    }
  }

  Future<void> _deleteMessage(
    ChatMessage message, {
    required bool everyone,
  }) async {
    if (_messageActionBusy || message.isDeletedForAll) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          context.l10n
              .text(everyone ? 'Delete for everyone?' : 'Delete for me?'),
        ),
        content: Text(
          context.l10n.text(
            everyone
                ? 'This message will be removed for all participants.'
                : 'This message will be removed from your conversation.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.text('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.l10n.text('Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _messageActionBusy = true);
    try {
      if (everyone) {
        await _repository.deleteMessageForEveryone(message.id);
        if (!mounted) return;
        final replacement = message.copyWith(isDeletedForAll: true);
        _appendMessage(replacement);
      } else {
        await _repository.deleteMessageForMe(message.id);
        if (!mounted) return;
        _deletedForMeMessageIds.add(message.id);
        setState(() {
          _messages.removeWhere((item) => item.id == message.id);
        });
        widget.onMessageDeletedForMe?.call(message.conversationId, message.id);
        widget.onReloadConversationsRequested?.call();
      }
    } on ChatModerationUnavailableException {
      if (mounted) {
        setState(() {});
        _snack(context.l10n.text('This feature is currently unavailable.'));
      }
    } catch (_) {
      if (mounted) _snack(context.l10n.text('Message could not be deleted.'));
    } finally {
      if (mounted) setState(() => _messageActionBusy = false);
    }
  }

  Future<void> _toggleBlock() async {
    final status = _blockStatus;
    if (status == null || _blockActionBusy) return;
    final otherId = _conversation.members
        .where((member) => member.userId != widget.userId)
        .firstOrNull
        ?.userId;
    if (otherId == null) return;
    final block = !status.blockedByMe;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.text(block ? 'Block user?' : 'Unblock user?')),
        content: Text(
          context.l10n.text(
            block
                ? 'They will not be able to send direct messages to you.'
                : 'Direct messaging with this person will be restored.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.text('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.l10n.text(block ? 'Block' : 'Unblock')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _blockActionBusy = true);
    try {
      if (block) {
        await _repository.blockUser(otherId);
      } else {
        await _repository.unblockUser(otherId);
      }
      if (!mounted) return;
      setState(() {
        _blockStatus = ChatBlockStatus(
          blockedByMe: block,
          blockedByOther: status.blockedByOther,
        );
      });
      _snack(context.l10n.text(block ? 'User blocked.' : 'User unblocked.'));
    } on ChatModerationUnavailableException {
      if (mounted) {
        setState(() {});
        _snack(context.l10n.text('This feature is currently unavailable.'));
      }
    } catch (_) {
      if (mounted) {
        _snack(context.l10n.text('Block status could not be changed.'));
      }
    } finally {
      if (mounted) setState(() => _blockActionBusy = false);
    }
  }

  Future<void> _confirmDeleteConversation() async {
    if (_conversationActionBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.text('Delete conversation?')),
        content: Text(
          dialogContext.l10n.text(
            _conversation.type == 'group'
                ? 'This group conversation and its messages will be removed from your list.'
                : 'This conversation and its messages will be removed.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(dialogContext.l10n.text('Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(dialogContext.l10n.text('Delete conversation')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _conversationActionBusy = true);
    try {
      await _repository.deleteConversation(_conversation.id);
      if (!mounted) return;
      _snack(context.l10n.text('Conversation deleted.'));
      widget.onConversationRemoved?.call(_conversation.id);
    } on ChatModerationUnavailableException {
      if (mounted) {
        setState(() {});
        _snack(context.l10n.text('This feature is currently unavailable.'));
      }
    } catch (_) {
      if (mounted) {
        _snack(
          context.l10n.text('Could not remove the conversation from your list.'),
        );
      }
    } finally {
      if (mounted) setState(() => _conversationActionBusy = false);
    }
  }

  Future<void> _renameGroup() async {
    if (widget.role != 'owner' ||
        _conversation.type != 'group' ||
        _conversation.createdBy != widget.userId ||
        _conversationActionBusy) {
      return;
    }
    _renameGroupController.text = _conversation.name ?? '';
    var saving = false;
    String? error;
    final newName = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) => AlertDialog(
          title: Text(dialogContext.l10n.text('Rename group')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _renameGroupController,
                enabled: !saving,
                maxLength: 100,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: dialogContext.l10n.text('Group name'),
                  errorText:
                      error == null ? null : dialogContext.l10n.text(error!),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: Text(dialogContext.l10n.text('Cancel')),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final normalized = _renameGroupController.text.trim();
                      if (normalized.isEmpty) {
                        updateDialog(() => error = 'Group name is required.');
                        return;
                      }
                      if (normalized.length > 100) {
                        updateDialog(
                          () => error =
                              'Group name must be 100 characters or fewer.',
                        );
                        return;
                      }
                      updateDialog(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        final repository = _repository;
                        if (repository is! ChatGroupManagementRepository) {
                          throw const FormatException(
                            'Group management is unavailable.',
                          );
                        }
                        final confirmedName = await (repository
                                as ChatGroupManagementRepository)
                            .renameGroupConversation(_conversation, normalized);
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext, confirmedName);
                        }
                      } catch (_) {
                        if (dialogContext.mounted) {
                          updateDialog(() {
                            saving = false;
                            error = 'Group name could not be updated.';
                          });
                        }
                      }
                    },
              child: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(dialogContext.l10n.text('Save')),
            ),
          ],
        ),
      ),
    );
    if (newName == null || !mounted) return;
    final renamed = _conversation.copyWith(name: newName);
    setState(() => _conversation = renamed);
    widget.onConversationRenamed?.call(renamed);
    _snack(context.l10n.text('Group renamed.'));
  }

  Future<void> _leaveGroup() async {
    if (_conversation.type != 'group' || _conversationActionBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.text('Leave group?')),
        content: Text(
          dialogContext.l10n.text(
            'You will leave this group and will no longer receive its messages. The group and its history will remain for other members.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(dialogContext.l10n.text('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            child: Text(dialogContext.l10n.text('Leave group')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _conversationActionBusy = true);
    try {
      final repository = _repository;
      if (repository is! ChatGroupManagementRepository) {
        throw const FormatException('Group management is unavailable.');
      }
      await (repository as ChatGroupManagementRepository)
          .leaveGroup(_conversation.id);
      if (!mounted) return;
      _snack(context.l10n.text('You left the group.'));
      widget.onConversationRemoved?.call(_conversation.id);
    } catch (_) {
      if (mounted) {
        _snack(context.l10n.text('Could not leave the group. Try again.'));
      }
    } finally {
      if (mounted) setState(() => _conversationActionBusy = false);
    }
  }

  void _scrollLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  String _title(BuildContext context) {
    return _conversation.displayTitle(
      widget.userId,
      directFallback: context.l10n.text('Direct conversation'),
      groupFallback: context.l10n.text('Group conversation'),
    );
  }

  Widget _optionsMenu(BuildContext context) {
    final l10n = context.l10n;
    return PopupMenuButton<String>(
      enabled: !_conversationActionBusy,
      tooltip: l10n.text('Chat options'),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      onSelected: (value) {
        if (value == 'block') {
          _toggleBlock();
        } else if (value == 'delete') {
          _confirmDeleteConversation();
        } else if (value == 'rename-group') {
          _renameGroup();
        } else if (value == 'leave-group') {
          _leaveGroup();
        }
      },
      itemBuilder: (menuContext) => [
        if (_conversation.type == 'group' &&
            widget.role == 'owner' &&
            _conversation.createdBy == widget.userId)
          PopupMenuItem(
            value: 'rename-group',
            child: Text(menuContext.l10n.text('Rename group')),
          ),
        if (_conversation.type == 'group')
          PopupMenuItem(
            value: 'leave-group',
            child: Text(menuContext.l10n.text('Leave group')),
          ),
        if (_isModerationAvailable &&
            _conversation.type == 'direct' &&
            !_blockStatusLoading &&
            !_blockActionBusy)
          PopupMenuItem(
            value: 'block',
            child: Text(
              menuContext.l10n.text(
                _blockStatus?.blockedByMe == true
                    ? 'Unblock user'
                    : 'Block user',
              ),
            ),
          ),
        if (_isModerationAvailable)
          PopupMenuItem(
            value: 'delete',
            child: Text(menuContext.l10n.text('Delete conversation')),
          ),
      ],
    );
  }

  Widget _headerIdentity(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final isGroup = _conversation.type == 'group';
    final title = _title(context);
    final other = _conversation.otherParticipant(widget.userId)?.profile;

    return Row(
      children: [
        ConversationAvatar(
          name: title,
          imageUrl: isGroup ? null : other?.avatarUrl,
          seed: isGroup ? _conversation.id : (other?.id ?? title),
          isGroup: isGroup,
          radius: 20,
        ),
        SizedBox(width: tokens.spacingSmMd),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium?.copyWith(
                  color: tokens.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (isGroup)
                Text(
                  l10n.text(
                    '{count} participants',
                    values: {'count': '${_conversation.members.length}'},
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.onSurfaceMuted,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildThreadBody(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final hasMenu = _conversation.type == 'group' || _isModerationAvailable;

    return Column(
      children: [
        if (!widget.isFullScreen) ...[
          Material(
            color: tokens.surface,
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                tokens.spacingMd,
                tokens.spacingSm,
                tokens.spacingXs,
                tokens.spacingSm,
              ),
              child: Row(
                children: [
                  Expanded(child: _headerIdentity(context)),
                  if (hasMenu) _optionsMenu(context),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: tokens.outline),
        ],
        if (_conversation.type == 'direct' && _blockStatusLoading)
          const LinearProgressIndicator(minHeight: 2),
        if (_conversation.type == 'direct' && _blockStatusFailed)
          MaterialBanner(
            content: Text(l10n.text('Messaging status could not be checked.')),
            actions: [
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: tokens.onWarningContainer,
                ),
                onPressed: () {
                  final id = _conversation.members
                      .where((member) => member.userId != widget.userId)
                      .firstOrNull
                      ?.userId;
                  if (id != null) _loadBlockStatus(id, _openGeneration);
                },
                child: Text(l10n.text('Try again')),
              ),
            ],
          ),
        if (_blockStatus?.isBlocked == true)
          MaterialBanner(
            content: Text(
              l10n.text(
                _blockStatus!.blockedByMe
                    ? 'You blocked this user. Direct messaging is unavailable.'
                    : 'This user has blocked direct messaging.',
              ),
            ),
            actions: [
              if (_blockStatus!.blockedByMe)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.onWarningContainer,
                  ),
                  onPressed: _blockActionBusy ? null : _toggleBlock,
                  child: Text(l10n.text('Unblock')),
                ),
            ],
          ),
        if (_messagesError != null)
          MaterialBanner(
            content: Text(l10n.text(_messagesError!)),
            actions: [
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: tokens.onWarningContainer,
                ),
                onPressed: () => _openConversation(_conversation),
                child: Text(l10n.text('Try again')),
              ),
            ],
          ),
        Expanded(
          child: _messagesLoading && _messages.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: EdgeInsetsDirectional.all(tokens.spacingLg),
                        child: Text(
                          l10n.text('No messages yet.'),
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final maxBubbleWidth =
                            (constraints.maxWidth * 0.78).clamp(200.0, 560.0);
                        return ListView.builder(
                          controller: _scroll,
                          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final message = _messages[index];
                            final mine = message.senderId == widget.userId;
                            return Align(
                              alignment: mine
                                  ? AlignmentDirectional.centerEnd
                                  : AlignmentDirectional.centerStart,
                              child: Container(
                                constraints:
                                    BoxConstraints(maxWidth: maxBubbleWidth),
                                margin: EdgeInsets.only(
                                  bottom: tokens.spacingSmMd,
                                ),
                                padding: EdgeInsetsDirectional.symmetric(
                                  horizontal: tokens.spacingSmMd + 2,
                                  vertical: tokens.spacingSm + 2,
                                ),
                                decoration: BoxDecoration(
                                  color: mine ? tokens.primary : tokens.surface,
                                  borderRadius:
                                      BorderRadius.circular(tokens.radiusLg),
                                  border: mine
                                      ? null
                                      : Border.all(color: tokens.outline),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (!mine &&
                                        _conversation.type == 'group')
                                      Padding(
                                        padding: EdgeInsets.only(
                                          bottom: tokens.spacingXs,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ConversationAvatar(
                                              name: message.sender?.fullName ??
                                                  l10n.text('Participant'),
                                              imageUrl:
                                                  message.sender?.avatarUrl,
                                              seed: message.senderId,
                                              radius: 12,
                                            ),
                                            SizedBox(
                                              width: tokens.spacingXs + 2,
                                            ),
                                            Flexible(
                                              child: Text(
                                                message.sender?.fullName ??
                                                    l10n.text('Participant'),
                                                style: textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: tokens.onSurfaceMuted,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (message.isDeletedForAll)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.block_rounded,
                                            size: 15,
                                            color: mine
                                                ? tokens.onPrimary
                                                    .withValues(alpha: 0.8)
                                                : tokens.onSurfaceMuted,
                                          ),
                                          SizedBox(width: tokens.spacingXs),
                                          Flexible(
                                            child: Text(
                                              l10n.text(
                                                'This message was deleted',
                                              ),
                                              style: textTheme.bodyMedium
                                                  ?.copyWith(
                                                fontStyle: FontStyle.italic,
                                                color: mine
                                                    ? tokens.onPrimary
                                                        .withValues(alpha: 0.85)
                                                    : tokens.onSurfaceMuted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    else
                                      Text(
                                        message.content,
                                        style: textTheme.bodyMedium?.copyWith(
                                          color: mine
                                              ? tokens.onPrimary
                                              : tokens.onSurface,
                                        ),
                                      ),
                                    SizedBox(height: tokens.spacingXs / 2),
                                    Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: Text(
                                        formatChatMessageTime(
                                          context,
                                          message.createdAt,
                                        ),
                                        style: textTheme.labelSmall?.copyWith(
                                          color: mine
                                              ? tokens.onPrimary
                                                  .withValues(alpha: 0.75)
                                              : tokens.onSurfaceMuted,
                                        ),
                                      ),
                                    ),
                                    if (_isModerationAvailable &&
                                        !message.isDeletedForAll)
                                      Align(
                                        alignment:
                                            AlignmentDirectional.centerEnd,
                                        child: PopupMenuButton<String>(
                                          tooltip: l10n.text('Message options'),
                                          enabled: !_messageActionBusy,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(),
                                          iconSize: 18,
                                          iconColor: mine
                                              ? tokens.onPrimary
                                                  .withValues(alpha: 0.85)
                                              : tokens.onSurfaceMuted,
                                          onSelected: (value) => _deleteMessage(
                                            message,
                                            everyone: value == 'everyone',
                                          ),
                                          itemBuilder: (menuContext) => [
                                            PopupMenuItem(
                                              value: 'me',
                                              child: Text(
                                                menuContext.l10n
                                                    .text('Delete for me'),
                                              ),
                                            ),
                                            if (mine)
                                              PopupMenuItem(
                                                value: 'everyone',
                                                child: Text(
                                                  menuContext.l10n.text(
                                                    'Delete for everyone',
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
        ),
        SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              border: Border(top: BorderSide(color: tokens.outline)),
            ),
            padding: EdgeInsetsDirectional.all(tokens.spacingSm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    enabled: !_sending &&
                        !_blockStatusLoading &&
                        !_blockStatusFailed &&
                        _blockStatus?.isBlocked != true,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: l10n.text('Write a message'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: EdgeInsetsDirectional.symmetric(
                        horizontal: tokens.spacingMd,
                        vertical: 11,
                      ),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                SizedBox(width: tokens.spacingSm),
                IconButton.filled(
                  tooltip: l10n.text('Send message'),
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: _sending ||
                          _blockStatusLoading ||
                          _blockStatusFailed ||
                          _blockStatus?.isBlocked == true
                      ? null
                      : _send,
                  icon: _sending
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasMenu = _conversation.type == 'group' || _isModerationAvailable;
    if (!widget.isFullScreen) {
      return _buildThreadBody(context);
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        leading: IconButton(
          tooltip: context.l10n.text('Back to conversations'),
          onPressed: widget.onBack ?? () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        titleSpacing: 0,
        title: _headerIdentity(context),
        actions: [
          if (hasMenu) _optionsMenu(context),
          SizedBox(width: context.tokens.spacingXs),
        ],
      ),
      body: _buildThreadBody(context),
    );
  }
}

extension _DetailFirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final valueIterator = iterator;
    return valueIterator.moveNext() ? valueIterator.current : null;
  }
}
