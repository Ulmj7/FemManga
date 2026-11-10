import 'package:flutter/material.dart';

/// Color tokens for the whole app. `UI-TOKEN.md` is the source of truth.
abstract final class AppColors {
  // Core palette shared by every feature.
  static const background = Color(0xFF020617);
  static const reelBackground = Color(0xFF050508);
  static const surface = Color(0xFF0F172A);
  static const raised = Color(0xFF1E293B);
  static const commentOverlay = Color(0xCC14141E);
  static const homeHeaderSurface = Color(0xE6020617);
  static const homeCardBorder = Color(0x247C83A1);
  static const homeCardShadow = Color(0x52000000);
  static const gold = Color(0xFFC5A059);
  static const goldLight = Color(0xFFF0D9A0);
  static const goldShadow = Color(0xFF8A6A30);
  static const text = Color(0xFFF8FAFC);

  /// Secondary text and icons. 7.1:1 on [background], 6.3:1 on [surface] and
  /// 5.1:1 on [raised], so it passes AA at every size the app uses.
  static const muted = Color(0xFF8B9AB0);

  /// Borders and dividers that must stay quieter than text. This is the
  /// former `muted` (4.2:1 on [background]), which was too faint for text.
  static const outline = Color(0xFF64748B);
  static const success = Color(0xFF10B981);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);

  /// Ranking accent (top-3 badges, selected period pill).
  static const rankBadge = Color(0xFF8B7CF6);

  // Auth and catalog form tokens.
  static const formSecondary = Color(0xFF94A3B8);
  static const statusBar = Color(0xFF151925);
  static const labelGold = Color(0xFFB19460);
  static const hint = Color(0xFF66758B);
  static const fieldBorder = Color(0xFF283043);
  static const socialButton = Color(0xFF121827);
  static const heading = Color(0xFFF8F8FA);
  static const buttonText = Color(0xFF182033);
}
