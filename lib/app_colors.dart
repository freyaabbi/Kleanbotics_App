import 'package:flutter/material.dart';

/// Brand palette shared across screens.
class AppColors {
  static const navy = Color(0xFF102027);
  static const green = Color(0xFF34A35A);
  static const darkGreen = Color(0xFF16562F);
  static const body = Color(0xFF5B6B72);
  static const background = Color(0xFFF4F5F3);
  static const pillGreenBg = Color(0xFFDDEFE2);
  static const fieldBorder = Color(0xFFE2E5E2);

  /// Deep navy-teal used to fill the large hero cards (status, summary,
  /// energy). Replaces the old solid dark-green fills so the screens read
  /// with more contrast and far less green overall.
  static const heroBg = Color(0xFF14323C);

  /// Muted light-slate for the small uppercase labels printed inside the
  /// hero cards — neutral, so the dark cards don't look green.
  static const heroAccent = Color(0xFF9FB4BC);

  /// Slightly darker navy-teal for pills/badges sitting on a [heroBg] card.
  static const heroBadge = Color(0xFF0D2029);
}