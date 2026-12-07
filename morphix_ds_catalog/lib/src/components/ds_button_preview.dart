// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';
import 'package:morphix_design_system/morphix_design_system.dart';

@MorphixPreview(
  id: 'ds_button',
  title: 'DS Button',
  description: 'Botao de acao principal do design system com variantes e estados.',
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
    label: 'Indisponivel',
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
