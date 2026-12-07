// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';
import 'package:morphix_design_system/morphix_design_system.dart';

// As stories Primary, Secondary, Danger, Loading, Disabled e Playground do
// DsButton são geradas a partir do construtor (veja @Morphix em ds_button.dart).
// Aqui ficam só as stories que não dá para gerar.

@Story(DsButton, name: 'Texto longo')
Widget dsButtonLongLabel(BuildContext context) {
  return DsButton(
    label: 'Confirmar e continuar para o pagamento',
    onPressed: () {},
  );
}
