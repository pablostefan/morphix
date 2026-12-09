// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

/// Close icon with no label and a 20 point target: VoiceOver reads only
/// "button" and the target is below the iOS 44 point minimum.
@Morphix(playground: false)
class BadCloseButton extends StatelessWidget {
  const BadCloseButton({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: GestureDetector(
      onTap: () {},
      child: const SizedBox(
        width: 20,
        height: 20,
        child: Icon(Icons.close, size: 16),
      ),
    ),
  );
}

/// A label that repeats its role, and two actions read the same way.
@Morphix(playground: false)
class BadLabels extends StatelessWidget {
  const BadLabels({super.key});

  Widget _action(String label) => Semantics(
    button: true,
    label: label,
    onTap: () {},
    child: const SizedBox(width: 120, height: 48),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [_action('Botão Pagar'), _action('Editar'), _action('Editar')],
  );
}
