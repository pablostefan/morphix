// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/morphix.dart';

import 'package:morphix_ds_catalog/morphix_catalog.g.dart';

void main() {
  testWidgets('navega entre componentes e stories gerados via @MorphixPreview', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MorphixApp(
        title: 'Morphix DS Catalog',
        components: morphixGeneratedComponents,
        initialUri: Uri.parse('http://localhost:8080/'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('morphix-nav-ds_badge')), findsOneWidget);
    expect(find.byKey(const Key('morphix-nav-ds_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('morphix-nav-ds_button')));
    await tester.pumpAndSettle();
    expect(find.text('Continuar'), findsOneWidget);

    await tester.tap(find.byKey(const Key('morphix-story-danger')));
    await tester.pumpAndSettle();
    expect(find.text('Excluir conta'), findsOneWidget);

    await tester.tap(find.byKey(const Key('morphix-nav-ds_badge')));
    await tester.pumpAndSettle();
    expect(find.text('Novo'), findsOneWidget);

    await tester.tap(find.byKey(const Key('morphix-story-success')));
    await tester.pumpAndSettle();
    expect(find.text('Aprovado'), findsOneWidget);
  });
}
