import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

import '../tokens/ds_spacing.dart';
import 'ds_card.dart';

enum DsButtonVariant { primary, secondary }

/// Used by [DsCard].
@Morphix()
class DsButton extends StatelessWidget {
  const DsButton({
    this.label = '',
    this.variant = DsButtonVariant.primary,
    this.onTap,
  });

  final String label;
  final DsButtonVariant variant;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(DsSpacing.md + dsGutter + theme.spacing),
        child: Text(label),
      ),
    );
  }
}
