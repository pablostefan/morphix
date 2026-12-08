import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

@Morphix(id: 'Badge Pro')
class DsBadge extends StatelessWidget {
  const DsBadge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.maybeOf(context);
    return Text('${theme?.spacing}');
  }
}
