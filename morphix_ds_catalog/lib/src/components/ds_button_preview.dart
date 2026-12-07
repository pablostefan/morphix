// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';
import 'package:morphix_design_system/morphix_design_system.dart';

@MorphixPreview(
  id: 'ds_button',
  title: 'DS Button',
  description: 'Botão de ação principal do design system com variantes e estados.',
  category: 'Actions',
  story: 'Primary',
  sourcePaths: ['morphix_design_system/lib/src/widgets/ds_button.dart'],
  tags: ['button', 'cta', 'actions'],
)
Widget dsButtonPrimary(BuildContext context) {
  return DsButton(
    label: 'Continuar',
    variant: DsButtonVariant.primary,
    onPressed: () {},
  );
}

@MorphixPreview(
  id: 'ds_button',
  story: 'Secondary',
)
Widget dsButtonSecondary(BuildContext context) {
  return DsButton(
    label: 'Cancelar',
    variant: DsButtonVariant.secondary,
    onPressed: () {},
  );
}

@MorphixPreview(
  id: 'ds_button',
  story: 'Danger',
)
Widget dsButtonDanger(BuildContext context) {
  return DsButton(
    label: 'Excluir conta',
    variant: DsButtonVariant.danger,
    onPressed: () {},
  );
}

@MorphixPreview(
  id: 'ds_button',
  story: 'Disabled',
)
Widget dsButtonDisabled(BuildContext context) {
  return const DsButton(
    label: 'Indisponível',
    onPressed: null,
  );
}

@MorphixPreview(
  id: 'ds_button',
  story: 'Loading',
)
Widget dsButtonLoading(BuildContext context) {
  return DsButton(
    label: 'Salvando...',
    isLoading: true,
    onPressed: () {},
  );
}

@MorphixPreview(
  id: 'ds_button',
  story: 'Playground',
)
Widget dsButtonPlayground(BuildContext context, MorphixKnobs knobs) {
  final label = knobs.text('label', initial: 'Continuar', label: 'Label');
  final variant = knobs.options<DsButtonVariant>(
    'variant',
    initial: DsButtonVariant.primary,
    options: DsButtonVariant.values,
    label: 'Variante',
  );
  final loading = knobs.boolean('loading', initial: false, label: 'Loading');
  final disabled = knobs.boolean('disabled', initial: false, label: 'Disabled');

  return DsButton(
    label: label,
    variant: variant,
    isLoading: loading,
    onPressed: disabled ? null : () {},
  );
}
