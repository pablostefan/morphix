// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';
import '../../tokens/ds_radius.dart';
import '../../tokens/ds_spacing.dart';

/// Visual variants for [DsButton].
enum DsButtonVariant {
  primary,
  secondary,
  danger,
}

/// Botão de ação principal do design system com variantes e estados.
@Morphix(
  args: {'label': 'Continuar'},
  tags: ['button', 'cta', 'actions'],
)
class DsButton extends StatelessWidget {
  const DsButton({
    required this.label,
    required this.onPressed,
    this.variant = DsButtonVariant.primary,
    this.isLoading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final DsButtonVariant variant;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveOnPressed = isLoading ? null : onPressed;

    final Color background;
    final Color foreground;
    BorderSide? borderSide;

    switch (variant) {
      case DsButtonVariant.primary:
        background = isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5);
        foreground = Colors.white;
      case DsButtonVariant.secondary:
        background = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
        foreground = isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
        borderSide = BorderSide(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
        );
      case DsButtonVariant.danger:
        background = isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
        foreground = Colors.white;
    }

    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor:
            isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
        disabledForegroundColor:
            isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
        elevation: 0,
        padding: const EdgeInsets.symmetric(
          horizontal: DsSpacing.lg,
          vertical: DsSpacing.md,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DsRadius.md),
          side: borderSide ?? BorderSide.none,
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          letterSpacing: 0.1,
        ),
      ),
      onPressed: effectiveOnPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLoading) ...[
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text(label),
        ],
      ),
    );
  }
}

