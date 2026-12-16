import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/chat/data/chat_repository.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_conversation_page.dart';
import 'package:gym_genie/features/chat/presentation/utils/chat_time_formatter.dart';
import 'package:gym_genie/features/chat/presentation/widgets/chat_detail_view.dart';
import 'package:gym_genie/features/chat/presentation/widgets/chat_list_view.dart';
import 'package:gym_genie/features/chat/presentation/widgets/conversation_avatar.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({required this.role, this.nowOverride, super.key});

  final String role;
  final DateTime? nowOverride;

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  List<ChatConversation> _conversations = [];
  List<ChatContact> _contacts = [];
  ChatConversation? _active;
  final ScrollController _listScrollController = ScrollController();
  StreamSubscription<void>? _conversationChangesSubscription;

  bool _initialLoading = true;
  bool _busy = false;
  bool _conversationActionBusy = false;
  String? _loadError;
  int _loadGeneration = 0;
  bool _refreshingConversations = false;

  ChatRepository get _repository => ref.read(chatRepositoryProvider);
  String? get _userId => ref.read(chatCurrentUserIdProvider);
  bool get _isModerationAvailable {
    final repo = _repository;
    return repo is ChatModerationCapabilities
        ? (repo as ChatModerationCapabilities).isModerationAvailable
        : true;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load(initial: true));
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
    unawaited(_conversationChangesSubscription?.cancel());
    _listScrollController.dispose();
    super.dispose();
  }

  Future<void> _load({bool initial = false}) async {
    if (!const {'owner', 'trainer', 'trainee'}.contains(widget.role)) {
      if (mounted && initial) setState(() => _initialLoading = false);
      return;
    }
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
        _initialLoading = false;
        if (_active != null) {
          final updated = conversations
              .where((item) => item.id == _active!.id)
              .firstOrNull;
          _active = updated;
        }
      });
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loadError = 'Chat could not be loaded.';
          _initialLoading = false;
        });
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
      setState(() {
        _conversations = conversations;
        if (activeId != null) {
          _active = refreshedActive;
        }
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
      if (_loadError != null) _loadError = null;
    });
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _openConversation(
    ChatConversation conversation, {
    required bool isCompact,
  }) async {
    if (!isCompact) {
      setState(() => _active = conversation);
      return;
    }

    final router = GoRouter.maybeOf(context);
    if (router != null) {
      await router.push<void>(
        AppRoutes.chatDetailForRole(widget.role, conversation.id),
        extra: conversation,
      );
      if (mounted) {
        unawaited(_refreshConversationsFromRealtime());
      }
      return;
    }

    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChatConversationPage(
          role: widget.role,
          conversationId: conversation.id,
          initialConversation: conversation,
          onMessagePreviewUpdated: _handlePreviewUpdated,
          onMessageDeletedForMe: _handleMessageDeletedForMe,
          onMarkedRead: _handleMarkedRead,
          onConversationRenamed: _handleConversationRenamed,
          onConversationRemoved: _handleConversationRemoved,
          onReloadConversationsRequested: () => unawaited(_load()),
        ),
      ),
    );
  }

  void _handlePreviewUpdated(ChatMessage message) {
    if (!mounted) return;
    setState(() {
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
    });
  }

  void _handleMessageDeletedForMe(String conversationId, String messageId) {
    if (!mounted) return;
    setState(() {
      final index = _conversations.indexWhere((c) => c.id == conversationId);
      if (index >= 0 && _conversations[index].lastMessage?.id == messageId) {
        _conversations[index] =
            _conversations[index].copyWith(clearLastMessage: true);
      }
    });
  }

  void _handleMarkedRead(String conversationId) {
    if (!mounted) return;
    setState(() {
      final index = _conversations.indexWhere((c) => c.id == conversationId);
      if (index >= 0) {
        _conversations[index] = _conversations[index].copyWith(unreadCount: 0);
      }
    });
  }

  void _handleConversationRenamed(ChatConversation renamed) {
    if (!mounted) return;
    setState(() {
      _active = _active?.id == renamed.id ? renamed : _active;
      _conversations = [
        for (final item in _conversations)
          if (item.id == renamed.id) renamed else item,
      ];
    });
  }

  void _handleConversationRemoved(String conversationId) {
    if (!mounted) return;
    _loadGeneration++;
    setState(() {
      if (_active?.id == conversationId) _active = null;
      _conversations.removeWhere((item) => item.id == conversationId);
    });
  }

  Future<void> _confirmDeleteConversation(ChatConversation conversation) async {
    if (_conversationActionBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.text('Delete conversation?')),
        content: Text(
          dialogContext.l10n.text(
            conversation.type == 'group'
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
      await _repository.deleteConversation(conversation.id);
      if (!mounted) return;
      _handleConversationRemoved(conversation.id);
      _snack(context.l10n.text('Conversation deleted.'));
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

  Future<void> _startDirect(
    ChatContact contact, {
    required bool isCompact,
  }) async {
    Navigator.of(context).pop();
    setState(() => _busy = true);
    try {
      final conversation =
          await _repository.startDirectConversation(contact.profile.id);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      await _openConversation(conversation, isCompact: isCompact);
    } catch (_) {
      if (mounted) {
        _snack(context.l10n.text('Conversation could not be started.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseDirect({required bool isCompact}) async {
    if (widget.role == 'trainee') return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              child: Text(
                sheetContext.l10n.text('Start a conversation'),
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
            ),
            for (final contact in _contacts)
              ListTile(
                leading: ConversationAvatar(
                  name: _contactTitle(contact.profile),
                  imageUrl: contact.profile.avatarUrl,
                  seed: contact.profile.id,
                  radius: 20,
                ),
                title: Text(_contactTitle(contact.profile)),
                subtitle: Text(_roleLabel(sheetContext, contact.profile.role)),
                onTap: () => _startDirect(contact, isCompact: isCompact),
              ),
            if (_contacts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppTheme.spacingLg),
                child: Text(sheetContext.l10n.text('No available contacts.')),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _createGroup({required bool isCompact}) async {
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    maxLength: 100,
                    enabled: !creating,
                    onChanged: (value) => updateDialog(() => groupName = value),
                    decoration: InputDecoration(
                      labelText: context.l10n.text('Group name'),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      context.l10n.text(
                        '{count} selected',
                        values: {'count': '${selected.length}'},
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingXs),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      context.l10n.text('Choose at least one participant.'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.tokens.onSurfaceMuted,
                          ),
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppTheme.spacingSm),
                      child: Text(
                        context.l10n.text(error!),
                        style: TextStyle(color: context.tokens.error),
                      ),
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
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: creating ? null : () => Navigator.pop(dialogContext),
                child: Text(context.l10n.text('Cancel')),
              ),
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
                            groupName.trim(),
                            selected.toList(),
                          );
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
                    : Text(context.l10n.text('Create')),
              ),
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
          _snack(
            context.l10n.text(
              'Group creation could not be confirmed. Refresh conversations before trying again.',
            ),
          );
        }
      }
      return;
    }

    setState(() => _busy = true);
    try {
      await _load();
      if (!mounted) return;
      await _openConversation(conversation, isCompact: isCompact);
    } catch (_) {
      if (mounted) _snack(context.l10n.text('Group could not be created.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  String _contactTitle(ChatProfile profile) => profile.fullName.isEmpty
      ? context.l10n.text('GymGenie member')
      : profile.fullName;

  String _roleLabel(BuildContext context, String role) => switch (role) {
        'owner' => context.l10n.text('Owner'),
        'trainer' => context.l10n.text('Trainer'),
        _ => context.l10n.text('Trainee'),
      };

  @override
  Widget build(BuildContext context) {
    if (!const {'owner', 'trainer', 'trainee'}.contains(widget.role)) {
      return Center(
        child: Text(context.l10n.text('Chat is unavailable for this account.')),
      );
    }

    final userId = _userId;
    if (userId == null) {
      return Center(child: Text(context.l10n.text('Sign in to use chat.')));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final isCompact = availableWidth < kChatWideBreakpoint;

        final listView = ChatListView(
          role: widget.role,
          userId: userId,
          conversations: _conversations,
          activeConversationId: isCompact ? null : _active?.id,
          isLoading: _initialLoading,
          isBusy: _busy,
          actionsDisabled: _conversationActionBusy,
          showModerationMenu: _isModerationAvailable,
          loadError: _loadError,
          scrollController: _listScrollController,
          nowOverride: widget.nowOverride,
          onRefresh: _reload,
          onSelectConversation: (conversation) =>
              _openConversation(conversation, isCompact: isCompact),
          onStartDirect: () => _chooseDirect(isCompact: isCompact),
          onCreateGroup: () => _createGroup(isCompact: isCompact),
          onDeleteConversation: _confirmDeleteConversation,
        );

        if (isCompact) {
          return listView;
        }

        final listWidth = availableWidth >= 1040 ? 360.0 : 320.0;
        final active = _active;
        return Row(
          children: [
            SizedBox(
              width: listWidth,
              child: listView,
            ),
            VerticalDivider(width: 1, color: context.tokens.outline),
            Expanded(
              child: active == null
                  ? const _WideEmptySelection(key: ValueKey('chat-wide-empty'))
                  : ChatDetailView(
                      key: ValueKey('chat-detail-${active.id}'),
                      conversation: active,
                      role: widget.role,
                      userId: userId,
                      isFullScreen: false,
                      onMessagePreviewUpdated: _handlePreviewUpdated,
                      onMessageDeletedForMe: _handleMessageDeletedForMe,
                      onMarkedRead: _handleMarkedRead,
                      onConversationRenamed: _handleConversationRenamed,
                      onConversationRemoved: _handleConversationRemoved,
                      onReloadConversationsRequested: () => unawaited(_load()),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _WideEmptySelection extends StatelessWidget {
  const _WideEmptySelection({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.spacingXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: tokens.surfaceVariant,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.forum_outlined,
                size: 28,
                color: tokens.onSurfaceMuted,
              ),
            ),
            SizedBox(height: tokens.spacingMd),
            Text(
              context.l10n.text('Choose a conversation to view messages.'),
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: tokens.onSurfaceMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension _ChatFirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final valueIterator = iterator;
    return valueIterator.moveNext() ? valueIterator.current : null;
  }
}
