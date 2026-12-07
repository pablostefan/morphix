// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';
import 'package:morphix_design_system/morphix_design_system.dart';

@MorphixPreview(
  id: 'ds_badge',
  title: 'DS Badge',
  description: 'Badge semantico para destacar status curto em cards e listas.',
  category: 'Feedback',
  story: 'Neutral',
  sourcePaths: ['morphix_design_system/lib/src/widgets/ds_badge.dart'],
  tags: ['badge', 'status', 'pill'],
)
Widget dsBadgeNeutral(BuildContext context) {
  return const DsBadge(
    label: 'Novo',
    tone: DsBadgeTone.neutral,
  );
}

@MorphixPreview(
  id: 'ds_badge',
  story: 'Success',
)
Widget dsBadgeSuccess(BuildContext context) {
  return const DsBadge(
    label: 'Aprovado',
    tone: DsBadgeTone.success,
  );
}

@MorphixPreview(
  id: 'ds_badge',
  story: 'Warning',
)
Widget dsBadgeWarning(BuildContext context) {
  return const DsBadge(
    label: 'Em revisao',
    tone: DsBadgeTone.warning,
  );
}

@MorphixPreview(
  id: 'ds_badge',
  story: 'Error',
)
Widget dsBadgeError(BuildContext context) {
  return const DsBadge(
    label: 'Bloqueado',
    tone: DsBadgeTone.error,
  );
}

@MorphixPreview(
  id: 'ds_badge',
  story: 'Playground',
)
Widget dsBadgePlayground(BuildContext context, MorphixKnobs knobs) {
  final label = knobs.text('label', initial: 'Beta', label: 'Texto');
  final tone = knobs.options<DsBadgeTone>(
    'tone',
    initial: DsBadgeTone.neutral,
    options: DsBadgeTone.values,
    label: 'Tom',
  );

  return DsBadge(
    label: label,
    tone: tone,
  );
}
