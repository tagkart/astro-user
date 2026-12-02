import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // ── Brand ────────────────────────────────────────────────────────────────
  static const Color primary        = Color(0xFF8B0D1A);
  static const Color primaryLight   = Color(0xFFF9EEF0);
  static const Color primaryMid     = Color(0xFFBF1A2F); // gradient end

  // ── Surface / Background ─────────────────────────────────────────────────
  static const Color background     = Color(0xFFF6F6F8);
  static const Color cardBg         = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF2F2F5); // subtle chip/badge bg

  // ── Text ─────────────────────────────────────────────────────────────────
  static const Color textPrimary    = Color(0xFF1A1A1A);
  static const Color textSecondary  = Color(0xFF6B6B6B);
  static const Color textHint       = Color(0xFFAAAAAA);

  // ── Border / Divider ─────────────────────────────────────────────────────
  static const Color border         = Color(0xFFE8E8EC);
  static const Color divider        = Color(0xFFF0F0F3);

  // ── Semantic ─────────────────────────────────────────────────────────────
  static const Color success        = Color(0xFF198754);
  static const Color danger         = Color(0xFFDC3545);
  static const Color warning        = Color(0xFFFFC107);
  static const Color info           = Color(0xFF0D6EFD);

  // ── Chat ─────────────────────────────────────────────────────────────────
  static const Color chatBg         = Color(0xFFEFE7DF);
  static const Color astrologerBubble = Color(0xFF8B0D1A);
  static const Color userBubble     = Color(0xFFFFFFFF);

  // ── Navigation ───────────────────────────────────────────────────────────
  static const Color navActive      = Color(0xFF8B0D1A);
  static const Color navInactive    = Color(0xFF8E8E93);

  // ── Status ───────────────────────────────────────────────────────────────
  static const Color online         = Color(0xFF198754);
  static const Color offline        = Color(0xFFDC3545);
  static const Color unreadBadge    = Color(0xFFDC3545);

  // ── Shimmer ──────────────────────────────────────────────────────────────
  static const Color shimmerBase      = Color(0xFFE8E8EC);
  static const Color shimmerHighlight = Color(0xFFF6F6F8);

  // ── Gradient helpers ─────────────────────────────────────────────────────
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, primaryMid],
  );
}
