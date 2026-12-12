import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/core/widgets/user_avatar.dart';
import 'package:gym_genie/features/chat/data/chat_repository.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({required this.role, super.key});
  final String role;

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  late Future<void> _loading;
  List<ChatConversation> _conversations = [];
  List<ChatContact> _contacts = [];
  ChatConversation? _active;
  final List<ChatMessage> _messages = [];
  final Set<String> _deletedForMeMessageIds = {};
  final _text = TextEditingController();
  final _renameGroupController = TextEditingController();
  final _scroll = ScrollController();
  StreamSubscription<ChatMessage>? _messageSubscription;
  StreamSubscription<String>? _messageDeletionSubscription;
  StreamSubscription<void>? _conversationChangesSubscription;
  bool _busy = false;
  bool _sending = false;
  bool _messagesLoading = false;
  bool _messageActionBusy = false;
  bool _conversationActionBusy = false;
  bool _blockActionBusy = false;
  ChatBlockStatus? _blockStatus;
  bool _blockStatusLoading = false;
  bool _blockStatusFailed = false;
  String? _loadError;
  String? _messagesError;
  int _openGeneration = 0;
  int _loadGeneration = 0;
  bool _refreshingConversations = false;

  ChatRepository get _repository => ref.read(chatRepositoryProvider);
  String? get _userId => ref.read(chatCurrentUserIdProvider);
  bool get _isCompact => MediaQuery.sizeOf(context).width < 720;
  bool get _isModerationAvailable {
    final repo = _repository;
    return repo is ChatModerationCapabilities
        ? (repo as ChatModerationCapabilities).isModerationAvailable
        : true;
  }

  @override
  void initState() {
    super.initState();
    _loading = _load();
    final repository = _repository;
    if (repository is ChatGroupManagementRepository) {
      try {
        _conversationChangesSubscription =
            (repository as ChatGroupManagementRepository)
                .watchConversationChanges()
                .listen((_) => unawaited(_refreshConversationsFromRealtime()));
      } catch (error) {
        AppLogger.w('Chat conversation realtime could not start: $error');
      }
    }
  }

  @override
  void dispose() {
    _openGeneration++;
    unawaited(_messageSubscription?.cancel());
    unawaited(_messageDeletionSubscription?.cancel());
    unawaited(_conversationChangesSubscription?.cancel());
    _text.dispose();
    _renameGroupController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!const {'owner', 'trainer', 'trainee'}.contains(widget.role)) return;
    final generation = ++_loadGeneration;
    try {
      final conversations = await _repository.loadConversations();
      final contacts = widget.role == 'trainee'
          ? const <ChatContact>[]
          : await _repository.loadContacts();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _conversations = conversations;
        _contacts = contacts;
        _loadError = null;
      });
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loadError = 'Chat could not be loaded.');
      }
    }
  }

  Future<void> _refreshConversationsFromRealtime() async {
    if (_refreshingConversations) return;
    _refreshingConversations = true;
    try {
      final conversations = await _repository.loadConversations();
      if (!mounted) return;
      final activeId = _active?.id;
      final refreshedActive = activeId == null
          ? null
          : conversations.where((item) => item.id == activeId).firstOrNull;
      if (activeId != null && refreshedActive == null) {
        await _backToList();
      }
      if (!mounted) return;
      setState(() {
        _conversations = conversations;
        if (refreshedActive != null) _active = refreshedActive;
      });
    } catch (error) {
      AppLogger.w('Chat conversation realtime refresh failed: $error');
    } finally {
      _refreshingConversations = false;
    }
  }

  Future<void> _reload() async {
    setState(() {
      _busy = true;
      _loading = _load();
    });
    await _loading;
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _open(ChatConversation conversation) async {
    final generation = ++_openGeneration;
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
    if (!mounted) return;
    final moderationAvailable = _isModerationAvailable;
    setState(() {
      _active = conversation;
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
        .watchMessages(conversation.id,
            onResubscribed: () => unawaited(
                _reloadMessagesAfterReconnect(conversation.id, generation)))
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
            final conversationIndex =
                _conversations.indexWhere((item) => item.id == conversation.id);
            if (conversationIndex >= 0 &&
                _conversations[conversationIndex].lastMessage?.id ==
                    messageId) {
              _conversations[conversationIndex] =
                  _conversations[conversationIndex]
                      .copyWith(clearLastMessage: true);
            }
          });
          unawaited(_load());
        },
        onError: (_) {
          if (mounted && generation == _openGeneration) {
            setState(() =>
                _messagesError = 'Live deletion updates are unavailable.');
          }
        },
      );
    }

    if (moderationAvailable && conversation.type == 'direct') {
      final otherId = conversation.members
          .where((member) => member.userId != _userId)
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
          ..addAll(current.values.toList()
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt)));
        _messagesLoading = false;
        _messagesError = null;
      });
      _scrollLatest();
      try {
        await _repository.markRead(conversation.id);
        _setUnread(conversation.id, 0);
      } catch (error) {
        AppLogger.w(
            'Chat history loaded but read receipt update failed: $error');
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
      String conversationId, int generation) async {
    try {
      final messages = await _repository.loadMessages(conversationId);
      if (!mounted || generation != _openGeneration) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(messages
              .where((message) => !_deletedForMeMessageIds.contains(message.id))
              .map(_withMemberSender));
        _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        _messagesError = null;
      });
      unawaited(_load());
    } catch (_) {
      if (mounted && generation == _openGeneration) {
        setState(() => _messagesError = 'Messages could not be loaded.');
      }
    }
  }

  Future<void> _backToList() async {
    _openGeneration++;
    final messageSubscription = _messageSubscription;
    final deletionSubscription = _messageDeletionSubscription;
    _messageSubscription = null;
    _messageDeletionSubscription = null;
    if (mounted) {
      setState(() {
        _active = null;
        _messages.clear();
      });
    }
    if (messageSubscription != null) {
      unawaited(messageSubscription.cancel().catchError((Object error) {
        AppLogger.w('Chat message subscription cancel failed: $error');
      }));
    }
    if (deletionSubscription != null) {
      unawaited(deletionSubscription.cancel().catchError((Object error) {
        AppLogger.w('Chat deletion subscription cancel failed: $error');
      }));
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
      _updatePreview(message);
    });
    if (existing < 0) _scrollLatest();
    if (existing < 0 && message.senderId != _userId) {
      unawaited(_repository.markRead(message.conversationId).then((_) {
        _setUnread(message.conversationId, 0);
      }).catchError((Object error) {
        AppLogger.w('Chat received but read receipt update failed: $error');
      }));
    }
  }

  ChatMessage _withMemberSender(ChatMessage message) {
    if (message.sender != null) return message;
    final memberProfile = _active?.members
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

  Future<void> _deleteMessage(ChatMessage message,
      {required bool everyone}) async {
    if (_messageActionBusy || message.isDeletedForAll) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n
            .text(everyone ? 'Delete for everyone?' : 'Delete for me?')),
        content: Text(context.l10n.text(everyone
            ? 'This message will be removed for all participants.'
            : 'This message will be removed from your conversation.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.text('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.l10n.text('Delete'))),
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
          final conversationIndex = _conversations
              .indexWhere((item) => item.id == message.conversationId);
          if (conversationIndex >= 0 &&
              _conversations[conversationIndex].lastMessage?.id == message.id) {
            _conversations[conversationIndex] =
                _conversations[conversationIndex]
                    .copyWith(clearLastMessage: true);
          }
        });
        await _load();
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
    final conversation = _active;
    final status = _blockStatus;
    if (conversation == null || status == null || _blockActionBusy) return;
    final otherId = conversation.members
        .where((member) => member.userId != _userId)
        .firstOrNull
        ?.userId;
    if (otherId == null) return;
    final block = !status.blockedByMe;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.text(block ? 'Block user?' : 'Unblock user?')),
        content: Text(context.l10n.text(block
            ? 'They will not be able to send direct messages to you.'
            : 'Direct messaging with this person will be restored.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.text('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.l10n.text(block ? 'Block' : 'Unblock'))),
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

  Future<void> _confirmDeleteConversation(ChatConversation conversation) async {
    if (_conversationActionBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.text('Delete conversation?')),
        content: Text(dialogContext.l10n.text(
          conversation.type == 'group'
              ? 'This group conversation and its messages will be removed from your list.'
              : 'This conversation and its messages will be removed.',
        )),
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
      await _repository.deleteConversation(conversation.id);
      if (!mounted) return;
      if (_active?.id == conversation.id) {
        await _backToList();
      }
      _loadGeneration++;
      setState(() {
        _conversations.removeWhere((item) => item.id == conversation.id);
      });
      if (!mounted) return;
      _snack(context.l10n.text('Conversation deleted.'));
    } on ChatModerationUnavailableException {
      if (mounted) {
        setState(() {});
        _snack(context.l10n.text('This feature is currently unavailable.'));
      }
    } catch (_) {
      if (mounted) {
        _snack(context.l10n
            .text('Could not remove the conversation from your list.'));
      }
    } finally {
      if (mounted) setState(() => _conversationActionBusy = false);
    }
  }

  void _updatePreview(ChatMessage message) {
    final index =
        _conversations.indexWhere((c) => c.id == message.conversationId);
    if (index < 0) {
      if (_active != null && _active!.id == message.conversationId) {
        _conversations.insert(
          0,
          _active!.copyWith(
            updatedAt: message.createdAt,
            lastMessage: message,
            unreadCount: 0,
          ),
        );
      }
      return;
    }
    final current = _conversations[index];
    _conversations[index] = current.copyWith(
      updatedAt: message.createdAt,
      lastMessage: message,
      unreadCount: message.senderId == _userId ? current.unreadCount : 0,
    );
    _conversations.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  void _setUnread(String conversationId, int count) {
    if (!mounted) return;
    setState(() {
      final index = _conversations.indexWhere((c) => c.id == conversationId);
      if (index >= 0) {
        _conversations[index] =
            _conversations[index].copyWith(unreadCount: count);
      }
    });
  }

  void _scrollLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send() async {
    final conversation = _active;
    final content = _text.text.trim();
    if (conversation == null || content.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final message = await _repository.sendMessage(conversation.id, content);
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

  Future<void> _startDirect(ChatContact contact) async {
    Navigator.of(context).pop();
    setState(() => _busy = true);
    try {
      final conversation =
          await _repository.startDirectConversation(contact.profile.id);
      if (!mounted) return;
      await _load();
      await _open(conversation);
    } catch (_) {
      if (mounted) {
        _snack(context.l10n.text('Conversation could not be started.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createGroup() async {
    if (_busy || widget.role != 'owner') return;
    final selected = <String>{};
    var groupName = '';
    var creating = false;
    var groupOutcomeUnknown = false;
    String? error;
    final conversation = await showDialog<ChatConversation>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) {
          final canCreate = groupName.trim().isNotEmpty &&
              groupName.trim().length <= 100 &&
              selected.isNotEmpty &&
              selected.length <= 49;
          return AlertDialog(
            title: Text(context.l10n.text('New group conversation')),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  maxLength: 100,
                  enabled: !creating,
                  onChanged: (value) => updateDialog(() => groupName = value),
                  decoration: InputDecoration(
                      labelText: context.l10n.text('Group name')),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(context.l10n.text('{count} selected',
                      values: {'count': '${selected.length}'})),
                ),
                const SizedBox(height: AppTheme.spacingXs),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                      context.l10n.text('Choose at least one participant.'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.tokens.onSurfaceMuted,
                          )),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppTheme.spacingSm),
                    child: Text(context.l10n.text(error!),
                        style: TextStyle(color: context.tokens.error)),
                  ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final contact in _contacts)
                        CheckboxListTile(
                          value: selected.contains(contact.profile.id),
                          title: Text(_contactTitle(contact.profile)),
                          subtitle:
                              Text(_roleLabel(context, contact.profile.role)),
                          onChanged: creating ||
                                  (!selected.contains(contact.profile.id) &&
                                      selected.length >= 49)
                              ? null
                              : (value) => updateDialog(() {
                                    if (value == true) {
                                      selected.add(contact.profile.id);
                                    } else {
                                      selected.remove(contact.profile.id);
                                    }
                                  }),
                        ),
                    ],
                  ),
                ),
              ]),
            ),
            actions: [
              TextButton(
                  onPressed:
                      creating ? null : () => Navigator.pop(dialogContext),
                  child: Text(context.l10n.text('Cancel'))),
              FilledButton(
                  onPressed: !canCreate || creating
                      ? null
                      : () async {
                          updateDialog(() {
                            creating = true;
                            error = null;
                          });
                          try {
                            final created =
                                await _repository.createGroupConversation(
                                    groupName.trim(), selected.toList());
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext, created);
                            }
                          } catch (creationError) {
                            if (dialogContext.mounted) {
                              if (creationError
                                  is ChatGroupCreationUnconfirmed) {
                                groupOutcomeUnknown = true;
                                Navigator.pop(dialogContext);
                              } else {
                                updateDialog(() {
                                  creating = false;
                                  error = 'Group could not be created.';
                                });
                              }
                            }
                          }
                        },
                  child: creating
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(context.l10n.text('Create'))),
            ],
          );
        },
      ),
    );
    if (conversation == null || !mounted) {
      if (groupOutcomeUnknown && mounted) {
        setState(() => _busy = true);
        try {
          await _load();
        } finally {
          if (mounted) setState(() => _busy = false);
        }
        if (mounted) {
          _snack(context.l10n.text(
              'Group creation could not be confirmed. Refresh conversations before trying again.'));
        }
      }
      return;
    }
    setState(() => _busy = true);
    try {
      await _load();
      await _open(conversation);
    } catch (_) {
      if (mounted) _snack(context.l10n.text('Group could not be created.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseDirect() async {
    if (widget.role == 'trainee') return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              child: Text(context.l10n.text('Start a conversation'),
                  style: Theme.of(context).textTheme.titleLarge),
            ),
            for (final contact in _contacts)
              ListTile(
                leading: UserAvatar(
                  name: _contactTitle(contact.profile),
                  imageUrl: contact.profile.avatarUrl,
                  radius: 20,
                ),
                title: Text(_contactTitle(contact.profile)),
                subtitle: Text(_roleLabel(context, contact.profile.role)),
                onTap: () => _startDirect(contact),
              ),
            if (_contacts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppTheme.spacingLg),
                child: Text(context.l10n.text('No available contacts.')),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _renameGroup(ChatConversation conversation) async {
    if (widget.role != 'owner' ||
        conversation.type != 'group' ||
        conversation.createdBy != _userId ||
        _conversationActionBusy) {
      return;
    }
    _renameGroupController.text = conversation.name ?? '';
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
                        updateDialog(() => error =
                            'Group name must be 100 characters or fewer.');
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
                              'Group management is unavailable.');
                        }
                        final confirmedName = await (repository
                                as ChatGroupManagementRepository)
                            .renameGroupConversation(conversation, normalized);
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
    setState(() {
      final renamed = conversation.copyWith(name: newName);
      _active = _active?.id == conversation.id ? renamed : _active;
      _conversations = [
        for (final item in _conversations)
          if (item.id == conversation.id) renamed else item,
      ];
    });
    _snack(context.l10n.text('Group renamed.'));
  }

  Future<void> _leaveGroup(ChatConversation conversation) async {
    if (conversation.type != 'group' || _conversationActionBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.text('Leave group?')),
        content: Text(dialogContext.l10n.text(
            'You will leave this group and will no longer receive its messages. The group and its history will remain for other members.')),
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
          .leaveGroup(conversation.id);
      if (!mounted) return;
      await _backToList();
      if (!mounted) return;
      setState(() {
        _active = null;
        _conversations.removeWhere((item) => item.id == conversation.id);
      });
      _snack(context.l10n.text('You left the group.'));
    } catch (_) {
      if (mounted) {
        _snack(context.l10n.text('Could not leave the group. Try again.'));
      }
    } finally {
      if (mounted) setState(() => _conversationActionBusy = false);
    }
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    if (!const {'owner', 'trainer', 'trainee'}.contains(widget.role)) {
      return Center(
          child:
              Text(context.l10n.text('Chat is unavailable for this account.')));
    }
    final userId = _userId;
    if (_loadError != null) {
      return _MessageState(
        icon: Icons.cloud_off_outlined,
        text: context.l10n.text(_loadError!),
        action: context.l10n.text('Try again'),
        onPressed: _reload,
      );
    }
    if (userId == null) {
      return Center(child: Text(context.l10n.text('Sign in to use chat.')));
    }
    if (_conversations.isEmpty && _contacts.isEmpty && _busy) {
      return const Center(child: CircularProgressIndicator());
    }
    final compact = _isCompact;
    if (compact && _active != null) {
      return _conversationPane(context, userId, showBack: true);
    }
    if (compact) {
      return _conversationList(context);
    }
    return Row(
      children: [
        SizedBox(
          width: 340,
          child: _conversationList(context),
        ),
        Expanded(
          child: _active == null
              ? _emptySelection(context)
              : _conversationPane(context, userId),
        ),
      ],
    );
  }

  Widget _conversationList(BuildContext context) => Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 8),
            child: Row(children: [
              Expanded(
                child: Text(context.l10n.text('Conversations'),
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              if (widget.role != 'trainee')
                IconButton(
                  tooltip: context.l10n.text('Start a conversation'),
                  onPressed: _busy ? null : _chooseDirect,
                  icon: const Icon(Icons.edit_outlined),
                ),
              if (widget.role == 'owner')
                IconButton(
                  tooltip: context.l10n.text('New group conversation'),
                  onPressed: _busy ? null : _createGroup,
                  icon: const Icon(Icons.group_add_outlined),
                ),
              IconButton(
                tooltip: context.l10n.text('Refresh'),
                onPressed: _busy ? null : _reload,
                icon: const Icon(Icons.refresh),
              ),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder<void>(
              future: _loading,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (_conversations.isEmpty) {
                  if (widget.role == 'trainee') {
                    return _MessageState(
                      icon: Icons.group_outlined,
                      text: context.l10n.text('No group conversations yet.'),
                      action: context.l10n.text('Refresh'),
                      onPressed: _reload,
                    );
                  }
                  return _MessageState(
                    icon: Icons.chat_bubble_outline,
                    text: context.l10n.text('No conversations yet.'),
                    action: context.l10n.text('Start a conversation'),
                    onPressed: _chooseDirect,
                  );
                }
                return ListView.builder(
                  itemCount: _conversations.length,
                  itemBuilder: (context, index) {
                    final conversation = _conversations[index];
                    final title = _conversationTitle(
                        conversation, _userId ?? '', context);
                    final lastMessage = conversation.lastMessage;
                    final preview = lastMessage == null
                        ? context.l10n.text('No messages yet.')
                        : lastMessage.isDeletedForAll
                            ? context.l10n.text('This message was deleted')
                            : lastMessage.content;
                    return ListTile(
                      selected: _active?.id == conversation.id,
                      leading: _conversationAvatar(
                          conversation, _userId ?? '', title),
                      title: Text(title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(preview,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(_time(context, conversation.updatedAt),
                                  style:
                                      Theme.of(context).textTheme.labelSmall),
                              if (conversation.unreadCount > 0)
                                Badge(
                                    label: Text('${conversation.unreadCount}')),
                            ],
                          ),
                          if (_isModerationAvailable)
                            PopupMenuButton<String>(
                              enabled: !_conversationActionBusy,
                              tooltip: context.l10n.text('Chat options'),
                              padding: EdgeInsets.zero,
                              icon: const Icon(Icons.more_vert, size: 20),
                              onSelected: (value) {
                                if (value == 'delete') {
                                  _confirmDeleteConversation(conversation);
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text(context.l10n
                                      .text('Delete conversation')),
                                ),
                              ],
                            ),
                        ],
                      ),
                      onTap: () => _open(conversation),
                      onLongPress: _isModerationAvailable
                          ? () => _confirmDeleteConversation(conversation)
                          : null,
                    );
                  },
                );
              },
            ),
          ),
        ],
      );

  Widget _conversationPane(BuildContext context, String userId,
      {bool showBack = false}) {
    final conversation = _active!;
    return Column(children: [
      Material(
        color: context.tokens.surface,
        child: Row(children: [
          if (showBack)
            IconButton(
                tooltip: context.l10n.text('Back to conversations'),
                onPressed: _backToList,
                icon: const Icon(Icons.arrow_back)),
          Expanded(
            child: ListTile(
              leading: _conversationAvatar(conversation, userId,
                  _conversationTitle(conversation, userId, context)),
              title: Text(_conversationTitle(conversation, userId, context),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: conversation.type == 'group'
                  ? Text(context.l10n.text('{count} participants',
                      values: {'count': '${conversation.members.length}'}))
                  : null,
            ),
          ),
          if (conversation.type == 'group' || _isModerationAvailable)
            PopupMenuButton<String>(
              enabled: !_conversationActionBusy,
              tooltip: context.l10n.text('Chat options'),
              onSelected: (value) {
                if (value == 'block') {
                  _toggleBlock();
                } else if (value == 'delete') {
                  _confirmDeleteConversation(conversation);
                } else if (value == 'rename-group') {
                  _renameGroup(conversation);
                } else if (value == 'leave-group') {
                  _leaveGroup(conversation);
                }
              },
              itemBuilder: (context) => [
                if (conversation.type == 'group' &&
                    widget.role == 'owner' &&
                    conversation.createdBy == userId)
                  PopupMenuItem(
                    value: 'rename-group',
                    child: Text(context.l10n.text('Rename group')),
                  ),
                if (conversation.type == 'group')
                  PopupMenuItem(
                    value: 'leave-group',
                    child: Text(context.l10n.text('Leave group')),
                  ),
                if (_isModerationAvailable &&
                    conversation.type == 'direct' &&
                    !_blockStatusLoading &&
                    !_blockActionBusy)
                  PopupMenuItem(
                    value: 'block',
                    child: Text(context.l10n.text(
                        _blockStatus?.blockedByMe == true
                            ? 'Unblock user'
                            : 'Block user')),
                  ),
                if (_isModerationAvailable)
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(context.l10n.text('Delete conversation')),
                  ),
              ],
            ),
        ]),
      ),
      const Divider(height: 1),
      if (conversation.type == 'direct' && _blockStatusLoading)
        const LinearProgressIndicator(minHeight: 2),
      if (conversation.type == 'direct' && _blockStatusFailed)
        MaterialBanner(
          content:
              Text(context.l10n.text('Messaging status could not be checked.')),
          actions: [
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.tokens.onWarningContainer,
              ),
              onPressed: () {
                final id = conversation.members
                    .where((member) => member.userId != userId)
                    .firstOrNull
                    ?.userId;
                if (id != null) _loadBlockStatus(id, _openGeneration);
              },
              child: Text(context.l10n.text('Try again')),
            ),
          ],
        ),
      if (_blockStatus?.isBlocked == true)
        MaterialBanner(
          content: Text(context.l10n.text(_blockStatus!.blockedByMe
              ? 'You blocked this user. Direct messaging is unavailable.'
              : 'This user has blocked direct messaging.')),
          actions: [
            if (_blockStatus!.blockedByMe)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: context.tokens.onWarningContainer,
                ),
                onPressed: _blockActionBusy ? null : _toggleBlock,
                child: Text(context.l10n.text('Unblock')),
              ),
          ],
        ),
      if (_messagesError != null)
        MaterialBanner(
          content: Text(context.l10n.text(_messagesError!)),
          actions: [
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.tokens.onWarningContainer,
              ),
              onPressed: () => _open(conversation),
              child: Text(context.l10n.text('Try again')),
            ),
          ],
        ),
      Expanded(
        child: _messagesLoading && _messages.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _messages.isEmpty
                ? Center(child: Text(context.l10n.text('No messages yet.')))
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(AppTheme.spacingMd),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final message = _messages[index];
                      final mine = message.senderId == userId;
                      return Align(
                        alignment: mine
                            ? AlignmentDirectional.centerEnd
                            : AlignmentDirectional.centerStart,
                        child: Container(
                          constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(context).width * .76),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: mine
                                ? context.tokens.primary
                                : context.tokens.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: mine
                                ? null
                                : Border.all(color: context.tokens.outline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!mine && conversation.type == 'group')
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      UserAvatar(
                                        name: message.sender?.fullName ??
                                            context.l10n.text('Participant'),
                                        imageUrl: message.sender?.avatarUrl,
                                        radius: 12,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          message.sender?.fullName ??
                                              context.l10n.text('Participant'),
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Text(
                                  message.isDeletedForAll
                                      ? context.l10n
                                          .text('This message was deleted')
                                      : message.content,
                                  style: TextStyle(
                                      color: mine
                                          ? context.tokens.onPrimary
                                          : context.tokens.onSurface)),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: Text(_time(context, message.createdAt),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                            color: mine
                                                ? context.tokens.onPrimary
                                                    .withValues(alpha: .75)
                                                : context
                                                    .tokens.onSurfaceMuted)),
                              ),
                              if (_isModerationAvailable &&
                                  !message.isDeletedForAll)
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: PopupMenuButton<String>(
                                    tooltip:
                                        context.l10n.text('Message options'),
                                    enabled: !_messageActionBusy,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    iconSize: 18,
                                    onSelected: (value) => _deleteMessage(
                                        message,
                                        everyone: value == 'everyone'),
                                    itemBuilder: (context) => [
                                      PopupMenuItem(
                                        value: 'me',
                                        child: Text(
                                            context.l10n.text('Delete for me')),
                                      ),
                                      if (mine)
                                        PopupMenuItem(
                                          value: 'everyone',
                                          child: Text(context.l10n
                                              .text('Delete for everyone')),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingSm),
          child: Row(children: [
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
                  hintText: context.l10n.text('Write a message'),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24)),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spacingMd, vertical: 11),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: context.l10n.text('Send message'),
              onPressed: _sending ||
                      _blockStatusLoading ||
                      _blockStatusFailed ||
                      _blockStatus?.isBlocked == true
                  ? null
                  : _send,
              icon: _sending
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
            ),
          ]),
        ),
      ),
    ]);
  }

  Widget _emptySelection(BuildContext context) => Center(
        child:
            Text(context.l10n.text('Choose a conversation to view messages.')),
      );

  String _conversationTitle(
      ChatConversation conversation, String userId, BuildContext context) {
    return conversation.displayTitle(
      userId,
      directFallback: context.l10n.text('Direct conversation'),
      groupFallback: context.l10n.text('Group conversation'),
    );
  }

  Widget _conversationAvatar(
    ChatConversation conversation,
    String userId,
    String title,
  ) {
    if (conversation.type == 'group') {
      return const CircleAvatar(child: Icon(Icons.group_outlined));
    }
    final profile = conversation.otherParticipant(userId)?.profile;
    return UserAvatar(
      name: title,
      imageUrl: profile?.avatarUrl,
      radius: 20,
    );
  }

  String _contactTitle(ChatProfile profile) => profile.fullName.isEmpty
      ? context.l10n.text('GymGenie member')
      : profile.fullName;

  String _roleLabel(BuildContext context, String role) => switch (role) {
        'owner' => context.l10n.text('Owner'),
        'trainer' => context.l10n.text('Trainer'),
        _ => context.l10n.text('Trainee'),
      };

  String _time(BuildContext context, DateTime time) =>
      DateFormat.jm(Localizations.localeOf(context).languageCode).format(time);
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.text,
    required this.action,
    required this.onPressed,
  });
  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 36, color: context.tokens.onSurfaceMuted),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            TextButton(onPressed: onPressed, child: Text(action)),
          ]),
        ),
      );
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final valueIterator = iterator;
    return valueIterator.moveNext() ? valueIterator.current : null;
  }
}
