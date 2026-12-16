import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/gg_status_chip.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/chat/presentation/utils/chat_time_formatter.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Consistent circular avatar used across conversation rows, headers, contact
/// sheets, and group message bubbles.
///
/// Renders the user's photo when available and falls back to a deterministic
/// token-colored circle with the single localized initial letter of [name] (or
/// a group icon when [isGroup] is true).
class ConversationAvatar extends StatelessWidget {
  const ConversationAvatar({
    required this.name,
    super.key,
    this.imageUrl,
    this.seed,
    this.isGroup = false,
    this.radius = 22,
  });

  final String name;
  final String? imageUrl;
  final String? seed;
  final bool isGroup;
  final double radius;

  static const List<GgStatusTone> _fallbackTones = [
    GgStatusTone.info,
    GgStatusTone.success,
    GgStatusTone.energy,
    GgStatusTone.warning,
  ];

  GgStatusTone _toneForSeed() {
    if (isGroup) return GgStatusTone.info;
    final key = (seed != null && seed!.trim().isNotEmpty)
        ? seed!.trim()
        : name.trim();
    if (key.isEmpty) return GgStatusTone.info;
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return _fallbackTones[hash % _fallbackTones.length];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final (Color bg, Color fg) = ggStatusColors(tokens, _toneForSeed());
    final diameter = radius * 2;
    final url = imageUrl?.trim();
    final semanticLabel = isGroup
        ? l10n.text('Group avatar for {name}', values: {'name': name})
        : l10n.text('Avatar of {name}', values: {'name': name});

    Widget fallbackCircle() {
      return Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: tokens.outline),
        ),
        alignment: Alignment.center,
        child: isGroup
            ? Icon(
                Icons.groups_outlined,
                size: radius * 0.95,
                color: fg,
              )
            : Text(
                chatAvatarInitial(name),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w700,
                      fontSize: (radius * 0.82).clamp(11.0, 20.0),
                      height: 1.0,
                    ),
              ),
      );
    }

    final Widget content;
    if (isGroup || url == null || url.isEmpty) {
      content = fallbackCircle();
    } else {
      content = SizedBox.square(
        dimension: diameter,
        child: CachedNetworkImage(
          imageUrl: url,
          memCacheWidth: (diameter * 2).round(),
          imageBuilder: (_, imageProvider) => Container(
            width: diameter,
            height: diameter,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(color: tokens.outline),
              image: DecorationImage(
                image: imageProvider,
                fit: BoxFit.cover,
              ),
            ),
          ),
          placeholder: (_, __) => fallbackCircle(),
          errorWidget: (_, __, ___) => fallbackCircle(),
        ),
      );
    }

    return Semantics(
      image: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: content,
    );
  }
}
