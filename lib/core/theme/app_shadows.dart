import 'package:flutter/material.dart';

/// Soft, diffuse elevation. Light mode lifts cards with a faint green-gray
/// shadow instead of an outline; dark mode stays flat (shadows vanish on
/// dark surfaces), so cards keep a hairline border there instead.
abstract final class AppShadows {
  static const _ink = Color(0xFF1F3D2B);

  /// Resting cards and tiles.
  static List<BoxShadow> card(BuildContext context) => _isDark(context)
      ? const []
      : [
          BoxShadow(
            color: _ink.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: _ink.withValues(alpha: 0.04),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ];

  /// Colored hero surfaces: a tinted glow under the card.
  static List<BoxShadow> glow(BuildContext context, Color color) =>
      _isDark(context)
      ? const []
      : [
          BoxShadow(
            color: color.withValues(alpha: 0.28),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ];

  /// The floating navigation bar.
  static List<BoxShadow> floating(BuildContext context) => _isDark(context)
      ? const []
      : [
          BoxShadow(
            color: _ink.withValues(alpha: 0.10),
            blurRadius: 32,
            offset: const Offset(0, 10),
          ),
        ];

  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
}
