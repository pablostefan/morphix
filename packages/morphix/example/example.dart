// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix/morphix.dart';

// Normally `dart run morphix generate` builds this registry from `@Morphix`
// classes. Here the component is registered by hand.
Widget exampleButtonPlayground(BuildContext context, MorphixKnobs knobs) {
  final label = knobs.text('label', initial: 'Continue', label: 'Label');
  final disabled = knobs.boolean('disabled', initial: false, label: 'Disabled');
  return ElevatedButton(
    onPressed: disabled ? null : () {},
    child: Text(label),
  );
}

void main() {
  runApp(
    MorphixApp(
      title: 'Example Morphix Catalog',
      components: <MorphixComponent>[
        MorphixComponent(
          id: 'example_button',
          title: 'Example Button',
          stories: <MorphixStory>[
            MorphixStory(
              id: 'playground',
              name: 'Playground',
              knobsBuilder: exampleButtonPlayground,
            ),
          ],
        ),
      ],
    ),
  );
}
