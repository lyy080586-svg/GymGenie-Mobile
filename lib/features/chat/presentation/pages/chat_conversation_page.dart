import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/chat/domain/chat_models.dart';
import 'package:gym_genie/features/chat/presentation/widgets/chat_detail_view.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Full-screen conversation detail page used in compact mode (`width < 700`)
/// and for deep-linked / browser-refreshed conversation routes
/// (`/owner/chat/:conversationId`, `/trainer/chat/:conversationId`,
/// `/trainee/chat/:conversationId`).
///
/// Pushed onto the root navigator so the bottom navigation bar is hidden
/// while reading and composing messages.
class ChatConversationPage extends ConsumerStatefulWidget {
  const ChatConversationPage({
    required this.role,
    required this.conversationId,
    this.initialConversation,
    this.onMessagePreviewUpdated,
    this.onMessageDeletedForMe,
    this.onMarkedRead,
    this.onConversationRenamed,
    this.onConversationRemoved,
    this.onReloadConversationsRequested,
    super.key,
  });

  final String role;
  final String conversationId;
  final ChatConversation? initialConversation;
  final ValueChanged<ChatMessage>? onMessagePreviewUpdated;
  final void Function(String conversationId, String messageId)?
      onMessageDeletedForMe;
  final ValueChanged<String>? onMarkedRead;
  final ValueChanged<ChatConversation>? onConversationRenamed;
  final ValueChanged<String>? onConversationRemoved;
  final VoidCallback? onReloadConversationsRequested;

  @override
  ConsumerState<ChatConversationPage> createState() =>
      _ChatConversationPageState();
}

class _ChatConversationPageState extends ConsumerState<ChatConversationPage> {
  ChatConversation? _conversation;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _conversation = widget.initialConversation;
    if (_conversation == null) {
      _resolveConversation();
    }
  }

  Future<void> _resolveConversation() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final conversations =
          await ref.read(chatRepositoryProvider).loadConversations();
      if (!mounted) return;
      ChatConversation? match;
      for (final item in conversations) {
        if (item.id == widget.conversationId) {
          match = item;
          break;
        }
      }
      setState(() {
        _conversation = match;
        _loading = false;
        if (match == null) {
          _error = 'Conversation not found.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Chat could not be loaded.';
      });
    }
  }

  void _navigateBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(AppRoutes.chatForRole(widget.role));
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(chatCurrentUserIdProvider);
    final l10n = context.l10n;
    final tokens = context.tokens;

    if (userId == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: l10n.text('Back to conversations'),
            onPressed: _navigateBack,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(l10n.text('Chat')),
        ),
        body: Center(child: Text(l10n.text('Sign in to use chat.'))),
      );
    }

    if (_loading) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: l10n.text('Back to conversations'),
            onPressed: _navigateBack,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(l10n.text('Chat')),
        ),
        body: const GgSkeletonList(showSpinner: false, itemCount: 4),
      );
    }

    final conversation = _conversation;
    if (conversation == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: l10n.text('Back to conversations'),
            onPressed: _navigateBack,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(l10n.text('Chat')),
        ),
        body: Center(
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.spacingMd),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: GgErrorState(
                title: l10n.text(_error ?? 'Conversation not found.'),
                message: l10n.text('Please try again in a moment.'),
                actionLabel: _error == 'Conversation not found.'
                    ? l10n.text('Back to conversations')
                    : l10n.text('Try again'),
                onRetry: _error == 'Conversation not found.'
                    ? _navigateBack
                    : _resolveConversation,
              ),
            ),
          ),
        ),
      );
    }

    return ChatDetailView(
      conversation: conversation,
      role: widget.role,
      userId: userId,
      isFullScreen: true,
      onBack: _navigateBack,
      onMessagePreviewUpdated: widget.onMessagePreviewUpdated,
      onMessageDeletedForMe: widget.onMessageDeletedForMe,
      onMarkedRead: widget.onMarkedRead,
      onConversationRenamed: (renamed) {
        if (mounted) setState(() => _conversation = renamed);
        widget.onConversationRenamed?.call(renamed);
      },
      onConversationRemoved: (removedId) {
        widget.onConversationRemoved?.call(removedId);
        _navigateBack();
      },
      onReloadConversationsRequested: widget.onReloadConversationsRequested,
    );
  }
}
