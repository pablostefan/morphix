import 'package:ds/ds.dart';
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';

@Morphix()
class DsCard extends StatefulWidget {
  const DsCard();

  @override
  State<DsCard> createState() => _DsCardState();
}

class _DsCardState extends State<DsCard> {
  @override
  Widget build(BuildContext context) {
    return Column(children: [1, 2].map((i) => DsButton(label: '$i')).toList());
  }
}
