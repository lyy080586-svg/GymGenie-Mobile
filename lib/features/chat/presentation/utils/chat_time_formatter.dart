import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/l10n/app_localizations.dart';

/// Responsive width breakpoint separating compact (single-pane push navigation)
/// from wide (side-by-side master-detail) chat layouts.
const double kChatWideBreakpoint = 700.0;

/// Smartly formats a chat timestamp for conversation list rows:
/// - Same local calendar day -> localized time (e.g. `3:45 PM` / `٣:٤٥ م`)
/// - Previous local calendar day -> localized `Yesterday` (`أمس`)
/// - Same calendar year -> short month & day (e.g. `Nov 2`)
/// - Older year -> localized short date with year (e.g. `Nov 2, 2025`)
String formatChatListTimestamp(
  BuildContext context,
  DateTime timestamp, {
  DateTime? nowOverride,
}) {
  final local = timestamp.toLocal();
  final now = (nowOverride ?? DateTime.now()).toLocal();
  final today = DateTime(now.year, now.month, now.day);
  final dateDay = DateTime(local.year, local.month, local.day);
  final locale = Localizations.localeOf(context).languageCode;

  if (dateDay == today) {
    return DateFormat.jm(locale).format(local);
  }
  final yesterday = today.subtract(const Duration(days: 1));
  if (dateDay == yesterday) {
    return context.l10n.text('Yesterday');
  }
  if (local.year == now.year) {
    return DateFormat.MMMd(locale).format(local);
  }
  return DateFormat.yMMMd(locale).format(local);
}

/// Formats a message bubble timestamp as localized time of day.
String formatChatMessageTime(BuildContext context, DateTime timestamp) {
  final locale = Localizations.localeOf(context).languageCode;
  return DateFormat.jm(locale).format(timestamp.toLocal());
}

/// Extracts the localized first character (grapheme cluster) for an avatar
/// initial fallback, ensuring consistent single-letter avatars across Arabic
/// and English names.
String chatAvatarInitial(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '?';
  final first = trimmed.characters.first;
  return first.toUpperCase();
}
