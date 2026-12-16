import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/gg_status_chip.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/user_avatar.dart';

/// Token-driven avatar wrapping [UserAvatar] with optional status indicator.
class GgAvatar extends StatelessWidget {
  const GgAvatar({
    required this.name,
    super.key,
    this.imageUrl,
    this.radius = 20,
    this.tone = GgStatusTone.info,
    this.showOnlineDot = false,
  });

  final String name;
  final String? imageUrl;
  final double radius;
  final GgStatusTone tone;
  final bool showOnlineDot;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final (Color bg, Color fg) = ggStatusColors(tokens, tone);

    final avatar = Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: tokens.outline),
      ),
      child: UserAvatar(
        name: name,
        imageUrl: imageUrl,
        radius: radius,
        backgroundColor: bg,
        foregroundColor: fg,
      ),
    );

    if (!showOnlineDot) return avatar;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        PositionedDirectional(
          end: 0,
          bottom: 0,
          child: Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: tokens.success,
              shape: BoxShape.circle,
              border: Border.all(color: tokens.surface, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}
