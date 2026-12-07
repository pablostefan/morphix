// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

/// Semantic tones for [DsBadge].
enum DsBadgeTone {
  neutral,
  success,
  warning,
  error,
}

/// Badge semântico para destacar status curto em cards e listas.
@Morphix(
  args: {'label': 'Novo'},
  tags: ['badge', 'status', 'pill'],
)
class DsBadge extends StatelessWidget {
  const DsBadge({
    required this.label,
    this.tone = DsBadgeTone.neutral,
    super.key,
  });

  final String label;
  final DsBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color bg;
    final Color fg;
    final Color border;

    switch (tone) {
      case DsBadgeTone.neutral:
        bg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
        fg = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
        border = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
      case DsBadgeTone.success:
        bg = isDark ? const Color(0xFF052E16) : const Color(0xFFDCFCE7);
        fg = isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534);
        border = isDark ? const Color(0xFF166534) : const Color(0xFF86EFAC);
      case DsBadgeTone.warning:
        bg = isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7);
        fg = isDark ? const Color(0xFFFBBF24) : const Color(0xFF92400E);
        border = isDark ? const Color(0xFF92400E) : const Color(0xFFFCD34D);
      case DsBadgeTone.error:
        bg = isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2);
        fg = isDark ? const Color(0xFFF87171) : const Color(0xFF991B1B);
        border = isDark ? const Color(0xFF991B1B) : const Color(0xFFFCA5A5);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

