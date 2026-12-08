// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';
import '../../tokens/ds_spacing.dart';
import '../actions/ds_button.dart';

/// Card com título e uma ação principal.
@Morphix(
  args: {'title': 'Resumo do pedido', 'actionLabel': 'Continuar'},
  tags: ['card', 'surface'],
)
class DsCard extends StatelessWidget {
  const DsCard({
    required this.title,
    required this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(DsSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: DsSpacing.md),
            DsButton(label: actionLabel, onPressed: onAction),
          ],
        ),
      ),
    );
  }
}
